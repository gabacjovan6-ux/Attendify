begin;
-- All writes and idempotency receipts commit together. Per-class serialization
-- also makes the roster revision check atomic with enrollment and closure.
create function public.attendify_apply(c uuid,e jsonb) returns jsonb
language plpgsql security definer set search_path=attendify,pg_catalog,pg_temp as $$
declare
 u uuid:=attendify.allowed(c); device uuid:=(e->>'device')::uuid; cmd uuid:=(e->>'event')::uuid;
 k text:=e->>'kind'; d jsonb:=e->'data'; atime timestamptz:=(e->>'at')::timestamptz;
 obj uuid:=(d->>'id')::uuid; sid uuid:=(d->>'student_id')::uuid; inst uuid;
 why text:=coalesce(trim(d->>'reason'),''); val text; item jsonb; sid2 uuid; subject uuid;
 a attendance_sessions; m attendance_records; receipt synchronization_logs; current_ids jsonb;
 fp text:=encode(sha256(convert_to(e::text,'UTF8')),'hex'); answer jsonb:='{"ok":true}'; before_mark text;
begin
 if cmd is null or k is null or atime is null or atime>now()+interval '10 minutes' then raise exception 'Invalid command or device clock'; end if;
 select institution_id into inst from classes where id=c for update;
 if not exists(select 1 from devices z where z.id=device and z.profile_id=u and z.revoked_at is null) then raise exception 'Reauthorize device' using errcode='42501'; end if;
 select * into receipt from synchronization_logs where event_id=cmd;
 if found then
  if receipt.actor_id<>u or receipt.class_id<>c or receipt.device_id<>device or receipt.fingerprint<>fp then raise exception 'Event identity mismatch'; end if;
  return receipt.result;
 end if;
 if k in ('student','import') then
   if k='import' and (jsonb_typeof(d->'rows') is distinct from 'array' or jsonb_array_length(d->'rows') not between 1 and 1000) then raise exception 'Import 1 to 1000 valid rows'; end if;
   for item in select value from jsonb_array_elements(case when k='import' then d->'rows' else jsonb_build_array(d) end) loop
     sid2:=(item->>'id')::uuid;
     if nullif(trim(item->>'program'),'') is null or nullif(trim(item->>'year_level'),'') is null or nullif(trim(item->>'section'),'') is null then raise exception 'Program, year and section required'; end if;
     if k='student' and (item->>'edit')::boolean then
       if not exists(select 1 from class_students where class_id=c and student_id=sid2) or exists(select 1 from class_students where student_id=sid2 and class_id<>c) then raise exception 'Registry operator required'; end if;
       update students set number=trim(item->>'number'),name=trim(item->>'name'),email=trim(item->>'email'),personal=coalesce(trim(item->>'personal'),''),updated_at=now() where id=sid2;
       update class_students set program=item->>'program',year_level=item->>'year_level',section=item->>'section' where class_id=c and student_id=sid2;
     else
       insert into students(id,institution_id,number,name,email,personal) values(sid2,inst,trim(item->>'number'),trim(item->>'name'),trim(item->>'email'),coalesce(trim(item->>'personal'),''));
       insert into class_students(class_id,institution_id,student_id,program,year_level,section) values(c,inst,sid2,item->>'program',item->>'year_level',item->>'section');
       perform attendify.issue(sid2,u);
     end if;
   end loop;
 elsif k in ('archiveStudent','revoke','rotate') then
   if not exists(select 1 from class_students where class_id=c and student_id=obj) then raise exception 'Unknown student'; end if;
   if k='archiveStudent' then
    update class_students set archived_at=case when (d->>'archived')::boolean then now() end where student_id=obj and class_id=c;
   else
    if exists(select 1 from class_students where student_id=obj and class_id<>c and archived_at is null) then raise exception 'Registry operator required'; end if;
    if k='revoke' then update qr_tokens set revoked_at=now() where student_id=obj and revoked_at is null;
    else perform attendify.issue(obj,u); end if;
   end if;
 elsif k='subject' then
   if nullif(trim(d->>'academic_year'),'') is null or nullif(trim(d->>'semester'),'') is null then raise exception 'Term required'; end if;
   insert into subjects(id,class_id,name,code,instructor,schedule,academic_year,semester)
   values(obj,c,d->>'name',d->>'code',coalesce(d->>'instructor',''),d->>'schedule',d->>'academic_year',d->>'semester')
   on conflict(id) do update set name=excluded.name,code=excluded.code,instructor=excluded.instructor,schedule=excluded.schedule,
   academic_year=excluded.academic_year,semester=excluded.semester,updated_at=now() where subjects.class_id=c;
   if not found then raise exception 'Unknown subject'; end if;
 elsif k='archiveSubject' then
   if exists(select 1 from attendance_sessions where subject_id=obj and status<>'Closed') then raise exception 'Close pending sessions before archiving'; end if;
   update subjects set archived_at=case when (d->>'archived')::boolean then now() end,updated_at=now() where id=obj and class_id=c;
   if not found then raise exception 'Unknown subject'; end if;
 elsif k='enroll' then
   if not exists(select 1 from subjects where id=obj and class_id=c and archived_at is null) or jsonb_typeof(d->'roster') is distinct from 'array' then raise exception 'Invalid subject or roster'; end if;
   update enrollments z set ended_at=now() where subject_id=obj and ended_at is null and not ((d->'roster') ? z.student_id::text);
   for sid2 in select value::uuid from jsonb_array_elements_text(d->'roster') loop
     if not exists(select 1 from class_students where class_id=c and student_id=sid2 and archived_at is null) then raise exception 'Invalid enrollment'; end if;
     insert into enrollments(class_id,subject_id,student_id) values(c,obj,sid2) on conflict do nothing;
   end loop;
 elsif k in ('session','open','scan','manual','close','reopen') then
   if k='session' then
     subject:=(d->>'subject_id')::uuid;
     if not exists(select 1 from subjects where class_id=c and id=subject and archived_at is null) then raise exception 'Subject unavailable'; end if;
     insert into attendance_sessions(id,class_id,subject_id,day,start_at,end_at,created_by,status)
     values(obj,c,subject,(d->>'day')::date,(d->>'start_at')::timestamptz,(d->>'end_at')::timestamptz,u,'Scheduled');
   end if;
   select * into a from attendance_sessions where id=obj and class_id=c for update;
   if not found then raise exception 'Session unavailable'; end if;
   if k<>'session' and a.generation is distinct from (d->>'generation')::int then raise exception 'Session changed. Review the remote version.'; end if;
   if k='open' or (k='session' and d->>'status'='Open') then
     if a.status<>'Scheduled' then raise exception 'Session already started'; end if;
     insert into session_roster(session_id,class_id,subject_id,enrollment_id,student_id)
     select obj,c,a.subject_id,z.id,z.student_id from enrollments z join class_students l on l.student_id=z.student_id and l.class_id=c
     where z.subject_id=a.subject_id and z.ended_at is null and l.archived_at is null;
     select coalesce(jsonb_agg(student_id),'[]') into current_ids from session_roster where session_id=obj;
     if jsonb_array_length(current_ids)=0 or d->'roster' is null or not (current_ids @> (d->'roster') and current_ids <@ (d->'roster')) then raise exception 'Roster changed or empty. Refresh and review.'; end if;
     update attendance_sessions set status='Open',opened_at=atime,updated_at=now() where id=obj;
   elsif k in ('scan','manual') then
     if a.status='Scheduled' or (k='scan' and a.status<>'Open') then raise exception 'Session is not open. Review attendance.'; end if;
     if not exists(select 1 from session_roster where session_id=obj and student_id=sid) then raise exception 'Student not enrolled for this meeting'; end if;
     select * into m from attendance_records where session_id=obj and student_id=sid;
     before_mark:=m.status;
     if k='scan' then
       if not exists(select 1 from qr_tokens t join class_students l on l.student_id=t.student_id and l.class_id=c
        where t.student_id=sid and t.revoked_at is null and t.expires_at>now() and t.created_at<=atime+interval '10 minutes'
        and l.archived_at is null and t.digest=encode(sha256(convert_to(d->>'proof','UTF8')),'hex')) then raise exception 'Invalid, expired or revoked QR card'; end if;
       if m.status='Present' then answer:=jsonb_build_object('ok',true,'duplicate',true,'time',coalesce(m.original_time,m.recorded_at));
       elsif m.status is not null then raise exception 'Prior decision requires a manual correction'; end if;
       val:='Present';
     else
       val:=d->>'status';
       if why='' or val is null or val not in ('Present','Excused','Absent') or (a.status='Open' and val='Absent') then raise exception 'Incorrect status or missing reason'; end if;
       if coalesce(m.version,0) is distinct from (d->>'version')::int or a.status is distinct from d->>'session_status' then raise exception 'Attendance changed. Review the current decision.'; end if;
     end if;
     if not (answer ? 'duplicate') then
       insert into attendance_records(session_id,student_id,status,source,original_time,recorded_at,actor_id)
       values(obj,sid,val,k,case when k='scan' then atime end,atime,u)
       on conflict(session_id,student_id) do update set status=excluded.status,source=excluded.source,recorded_at=atime,
         actor_id=u,version=attendance_records.version+1,updated_at=now();
       insert into attendance_events(session_id,student_id,command_id,actor_id,prior,next_status,reason,occurred_at)
       values(obj,sid,cmd,u,before_mark,val,why,atime);
     end if;
   elsif k='close' then
     if a.status<>'Open' then raise exception 'Meeting already closed or not started'; end if;
     with added as (
       insert into attendance_records(session_id,student_id,status,source,recorded_at,actor_id)
       select obj,r.student_id,'Absent','closure',atime,u from session_roster r where r.session_id=obj
       on conflict(session_id,student_id) do nothing returning student_id
     ) insert into attendance_events(session_id,student_id,command_id,actor_id,next_status,reason,occurred_at)
       select obj,student_id,cmd,u,'Absent','Automatic closure',atime from added;
     update attendance_sessions set status='Closed',closed_at=atime,updated_at=now() where id=obj;
   elsif k='reopen' then
     if a.status<>'Closed' or why='' then raise exception 'Reopening a closed session requires a reason'; end if;
     with withdrawn as (
       delete from attendance_records where session_id=obj and source='closure' returning student_id
     ) insert into attendance_events(session_id,student_id,command_id,actor_id,prior,reason,occurred_at)
       select obj,student_id,cmd,u,'Absent',why,atime from withdrawn;
     update attendance_sessions set status='Open',closed_at=null,generation=generation+1,updated_at=now() where id=obj;
   end if;
 elsif k='settings' then
   if exists(select 1 from classes where institution_id=inst and id<>c) and exists(select 1 from institutions where id=inst and (name<>d->>'institution' or logo is distinct from d->>'logo')) then raise exception 'Shared institution settings require operator access'; end if;
   update profiles set name=d->>'profile',updated_at=now() where id=u;
   update institutions set name=d->>'institution',logo=coalesce(d->>'logo',''),updated_at=now() where id=inst;
   update classes set program=d->>'program',year_level=d->>'year_level',section=d->>'section',academic_year=d->>'academic_year',semester=d->>'semester',updated_at=now() where id=c;
 elsif k not in ('export','resolve','backup') then raise exception 'Unknown operation';
 end if;
 insert into audit_logs(class_id,actor_id,action,entity_id,reason,details,occurred_at)
 values(c,u,k,obj,why,jsonb_strip_nulls(jsonb_build_object('student_id',sid,'prior',before_mark,'status',val,'duplicate',answer->'duplicate','type',d->>'type')),atime);
 insert into synchronization_logs(event_id,class_id,actor_id,device_id,fingerprint,result) values(cmd,c,u,device,fp,answer);
 return answer;
end $$;
revoke all on function public.attendify_apply(uuid,jsonb) from public,anon;
grant execute on function public.attendify_apply(uuid,jsonb) to authenticated;
commit;
