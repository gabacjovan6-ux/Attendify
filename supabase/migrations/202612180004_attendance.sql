-- Existing meetings retain their original manual close and no email policy.
begin;
alter table attendify.attendance_sessions
 add column timed boolean not null default false,
 add column late_at timestamptz,
 add column email_absent boolean not null default false,
 add column auto_closed boolean not null default false,
 add constraint cutoff_in_window check(late_at is null or (late_at>=start_at and late_at<end_at)),
 add constraint mail_requires_timer check(not email_absent or timed);
create index attendify_close_due on attendify.attendance_sessions(end_at) where status='Open' and timed and generation=1;
alter table attendify.attendance_records
 drop constraint attendance_records_status_check,
 drop constraint valid_source_status,
 add constraint attendance_records_status_check check(status in ('Present','Late','Absent','Excused')),
 add constraint valid_source_status check((source='manual' or (source='closure' and status='Absent') or
 (source='scan' and status in ('Present','Late') and original_time is not null)) and version>0);

alter table attendify.classes
 add column mail_sender uuid references attendify.profiles,
 add column mail_since timestamptz,
 add column mail_checked_at timestamptz;

-- A receipt survives reopening. Never retry an ambiguous delivery, including a lost acknowledgment.
create table attendify.absence_notices(
 id uuid primary key default gen_random_uuid(), session_id uuid not null, student_id uuid not null,
 sender uuid not null references attendify.profiles, claimed_at timestamptz not null default now(),
 state text not null default 'pending' check(state in ('pending','sent','uncertain')),
 unique(session_id,student_id),
 foreign key(session_id,student_id) references attendify.session_roster(session_id,student_id)
);
alter table attendify.absence_notices enable row level security;
revoke all on attendify.absence_notices from public,anon,authenticated;

create function attendify.close_due() returns integer language plpgsql
 set search_path=attendify,pg_catalog,pg_temp as $$
declare a attendance_sessions; cmd uuid; n integer:=0;
begin
 for a in select * from attendance_sessions where timed and generation=1 and status='Open' and end_at<=now()
          order by end_at limit 100 for update skip locked loop
   cmd:=gen_random_uuid();
   with added as (
     insert into attendance_records(session_id,student_id,status,source,recorded_at,actor_id)
     select a.id,r.student_id,'Absent','closure',a.end_at,a.created_by from session_roster r where r.session_id=a.id
     on conflict(session_id,student_id) do nothing returning student_id
   ) insert into attendance_events(session_id,student_id,command_id,actor_id,next_status,reason,occurred_at)
     select a.id,student_id,cmd,a.created_by,'Absent','Attendance timer ended',a.end_at from added;
   update attendance_sessions set status='Closed',auto_closed=true,closed_at=a.end_at,updated_at=now() where id=a.id;
   insert into audit_logs(class_id,actor_id,action,entity_id,reason,occurred_at)
     values(a.class_id,a.created_by,'auto_close',a.id,'Attendance timer ended',a.end_at);
   n:=n+1;
 end loop;
 return n;
end $$;
revoke all on function attendify.close_due() from public,anon,authenticated;

-- The admin's private Apps Script asks for one current absence at a time.
-- The API accepts neither a recipient nor message text from a browser.
create function public.attendify_mail(c uuid,op text,receipt uuid default null)
 returns jsonb language plpgsql security definer set search_path=attendify,pg_catalog,pg_temp as $$
declare u uuid:=attendify.allowed(c); cls classes; candidate record; claim uuid;
begin
 select * into cls from classes where id=c for update;
 if op='install' then
   if cls.mail_sender is not null and cls.mail_sender<>u and cls.mail_checked_at>now()-interval '30 minutes' then
     raise exception 'Another sender is active';
   end if;
   update classes set mail_sender=u,mail_checked_at=now(),
     mail_since=case when mail_sender=u then mail_since else now() end where id=c;
   return '{"ok":true}'::jsonb;
 end if;
 if cls.mail_sender is distinct from u then raise exception 'Sender not enabled for this account'; end if;
 if op='stop' then
   update classes set mail_sender=null,mail_checked_at=null,mail_since=null where id=c;
 elsif op in ('sent','uncertain') then
   update absence_notices n set state=op from attendance_sessions a where n.id=receipt and n.sender=u
    and a.id=n.session_id and a.class_id=c and n.state='pending';
   if not found then raise exception 'Unknown or completed notice'; end if;
 elsif op in ('claim','check') then
   update classes set mail_checked_at=now() where id=c and mail_checked_at<now()-interval '1 minute';
   if op='check' then return '{"ok":true}'::jsonb; end if;
   select a.id,m.student_id,s.code,s.name,a.day,a.start_at,a.end_at,
      coalesce(nullif(trim(p.personal),''),trim(p.email)) as recipient
     into candidate
     from attendance_sessions a join attendance_records m on m.session_id=a.id
     join subjects s on s.id=a.subject_id join students p on p.id=m.student_id
     join class_students cs on cs.student_id=p.id and cs.class_id=c
     where a.class_id=c and a.timed and a.email_absent and a.status='Closed' and m.status='Absent'
       and cs.archived_at is null and a.end_at>=cls.mail_since and a.end_at>now()-interval '24 hours'
       and greatest(a.end_at,a.created_at,a.closed_at)<=now()-interval '5 minutes'
       and not exists(select from absence_notices n where n.session_id=a.id and n.student_id=m.student_id)
     order by a.end_at,a.id,m.student_id limit 1 for update of a,m;
   if not found then return '{}'::jsonb; end if;
   insert into absence_notices(session_id,student_id,sender) values(candidate.id,candidate.student_id,u) returning id into claim;
   return jsonb_build_object('receipt',claim,'to',candidate.recipient,'code',candidate.code,'subject',candidate.name,
     'day',candidate.day,'start',to_char(candidate.start_at at time zone 'Asia/Manila','HH12:MI AM'),
     'end',to_char(candidate.end_at at time zone 'Asia/Manila','HH12:MI AM'));
 else raise exception 'Unknown notice operation';
 end if;
 return '{"ok":true}'::jsonb;
end $$;
revoke all on function public.attendify_mail(uuid,text,uuid) from public,anon;
grant execute on function public.attendify_mail(uuid,text,uuid) to authenticated;

create or replace function public.attendify_apply(c uuid,e jsonb) returns jsonb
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
     insert into attendance_sessions(id,class_id,subject_id,day,start_at,end_at,created_by,status,timed,late_at,email_absent)
     values(obj,c,subject,(d->>'day')::date,(d->>'start_at')::timestamptz,(d->>'end_at')::timestamptz,u,'Scheduled',
       coalesce((d->>'timed')::boolean,false),(d->>'late_at')::timestamptz,coalesce((d->>'email_absent')::boolean,false));
   end if;
   select * into a from attendance_sessions where id=obj and class_id=c for update;
   if not found then raise exception 'Session unavailable'; end if;
   if k<>'session' and a.generation is distinct from (d->>'generation')::int then raise exception 'Session changed. Review the remote version.'; end if;
   if k='open' or (k='session' and d->>'status'='Open') then
     if a.timed and atime>=a.end_at then raise exception 'Attendance window has ended'; end if;
     if a.status<>'Scheduled' then raise exception 'Session already started'; end if;
     insert into session_roster(session_id,class_id,subject_id,enrollment_id,student_id)
     select obj,c,a.subject_id,z.id,z.student_id from enrollments z join class_students l on l.student_id=z.student_id and l.class_id=c
     where z.subject_id=a.subject_id and z.ended_at is null and l.archived_at is null;
     select coalesce(jsonb_agg(student_id),'[]') into current_ids from session_roster where session_id=obj;
     if jsonb_array_length(current_ids)=0 or d->'roster' is null or not (current_ids @> (d->'roster') and current_ids <@ (d->'roster')) then raise exception 'Roster changed or empty. Refresh and review.'; end if;
     update attendance_sessions set status='Open',opened_at=atime,updated_at=now() where id=obj;
   elsif k in ('scan','manual') then
     if a.status='Scheduled' or (k='scan' and a.status<>'Open' and not a.auto_closed) then raise exception 'Session is not open. Review attendance.'; end if;
     if not exists(select 1 from session_roster where session_id=obj and student_id=sid) then raise exception 'Student not enrolled for this meeting'; end if;
     select * into m from attendance_records where session_id=obj and student_id=sid;
     before_mark:=m.status;
     if k='scan' then
       if not exists(select 1 from qr_tokens t join class_students l on l.student_id=t.student_id and l.class_id=c
        where t.student_id=sid and t.revoked_at is null and t.expires_at>now() and t.created_at<=atime+interval '10 minutes'
        and l.archived_at is null and t.digest=encode(sha256(convert_to(d->>'proof','UTF8')),'hex')) then raise exception 'Invalid, expired or revoked QR card'; end if;
       if a.timed and atime>=a.end_at then raise exception 'Attendance has ended. Correct manually with a reason.'; end if;
       if a.auto_closed and m.source='closure' and not exists(
          select 1 from absence_notices n where n.session_id=obj and n.student_id=sid) then
         -- Accept a genuine in-window scan that was queued offline before the timer closed.
         m.status:=null;
       end if;
       if m.status in ('Present','Late') then answer:=jsonb_build_object('ok',true,'duplicate',true,'status',m.status,'time',coalesce(m.original_time,m.recorded_at));
       elsif m.status is not null then raise exception 'Prior decision requires a manual correction'; end if;
       val:=case when atime>=a.late_at then 'Late' else 'Present' end;
     else
       val:=d->>'status';
       if why='' or val is null or val not in ('Present','Late','Excused','Absent') or (a.status='Open' and val='Absent') then raise exception 'Incorrect status or missing reason'; end if;
       if coalesce(m.version,0) is distinct from (d->>'version')::int or a.status is distinct from d->>'session_status' then raise exception 'Attendance changed. Review the current decision.'; end if;
     end if;
     if not (answer ? 'duplicate') then
       insert into attendance_records(session_id,student_id,status,source,original_time,recorded_at,actor_id)
       values(obj,sid,val,k,case when k='scan' then atime end,atime,u)
       on conflict(session_id,student_id) do update set status=excluded.status,source=excluded.source,recorded_at=atime,
         original_time=coalesce(attendance_records.original_time,excluded.original_time),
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
     update attendance_sessions set status='Open',auto_closed=false,closed_at=null,generation=generation+1,updated_at=now() where id=obj;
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

create or replace function public.attendify_snapshot(c uuid,device uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=attendify.allowed(c);
begin
 insert into attendify.devices(id,profile_id,last_sync) values(device,u,now())
 on conflict(id) do update set last_sync=now() where attendify.devices.profile_id=u and attendify.devices.revoked_at is null;
 if not found then raise exception 'Device access denied' using errcode='42501'; end if;
 return jsonb_build_object(
 'settings',(select jsonb_build_object('institution',i.name,'logo',i.logo,'profile',p.name,'section',a.section,'program',a.program,
 'year_level',a.year_level,'academic_year',a.academic_year,'semester',a.semester,'timezone',i.timezone,
 'mail_checked_at',a.mail_checked_at,'mail_ready',coalesce(a.mail_sender is not null and a.mail_checked_at>now()-interval '30 minutes',false))
 from attendify.classes a join attendify.institutions i on i.id=a.institution_id join attendify.profiles p on p.id=u where a.id=c),
 'students',coalesce((select jsonb_agg((to_jsonb(s)-'institution_id')||jsonb_build_object('program',l.program,'year_level',l.year_level,
 'section',l.section,'archived',l.archived_at is not null,'digest',t.digest,'expires',t.expires_at) order by s.name)
 from attendify.class_students l join attendify.students s on s.id=l.student_id left join attendify.qr_tokens t on t.student_id=s.id
 and t.revoked_at is null where l.class_id=c),'[]'),
 'subjects',coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('archived',s.archived_at is not null,
 'roster',coalesce((select jsonb_agg(e.student_id order by e.student_id) from attendify.enrollments e join attendify.class_students l
 on l.class_id=e.class_id and l.student_id=e.student_id where e.subject_id=s.id and e.ended_at is null and l.archived_at is null),'[]')) order by s.code)
 from attendify.subjects s where s.class_id=c),'[]'),
 'sessions',coalesce((select jsonb_agg(to_jsonb(a)||jsonb_build_object(
 'roster',coalesce((select jsonb_agg(r.student_id order by r.student_id) from attendify.session_roster r where r.session_id=a.id),'[]'),
 'notices',coalesce((select jsonb_object_agg(n.student_id,case when state='pending' and claimed_at<now()-interval '10 minutes'
   then 'uncertain' else state end) from attendify.absence_notices n where n.session_id=a.id),'{}'),
 'marks',coalesce((select jsonb_object_agg(m.student_id,to_jsonb(m)) from attendify.attendance_records m where m.session_id=a.id),'{}'))
 order by a.start_at desc) from attendify.attendance_sessions a where a.class_id=c),'[]'),
 'audit',coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from
 (select a.*,p.name actor from attendify.audit_logs a join attendify.profiles p on p.id=a.actor_id where a.class_id=c order by a.created_at desc limit 500)x),'[]'),
 'server_time',now());
end $$;

-- Supabase provides pg_cron. Local PostgreSQL tests call close_due directly.
do $schedule$
begin
 if exists(select 1 from pg_available_extensions where name='pg_cron') then
   create extension if not exists pg_cron;
   perform cron.schedule('attendify-close-due','* * * * *','select attendify.close_due()');
 end if;
end $schedule$;
notify pgrst,'reload schema';
commit;
