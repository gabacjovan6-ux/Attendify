-- Existing projects can apply this after 001 and 002. Fail safely if an
-- existing record needs administrator review instead of silently rewriting it.
begin;
alter table attendify.attendance_sessions
 add constraint day_in_manila check (day=(start_at at time zone 'Asia/Manila')::date),
 add constraint valid_generation check (generation>0),
 add constraint opening_required check (status='Scheduled' or opened_at is not null);
alter table attendify.students
 add constraint student_email_lengths check(length(email)<=254 and length(personal)<=254);
alter table attendify.classes add constraint class_required_fields check(
 length(trim(program))>0 and length(trim(year_level))>0 and length(trim(section))>0
 and length(trim(academic_year))>0 and length(trim(semester))>0);
alter table attendify.attendance_records add constraint valid_source_status check(
 (source='manual' or (source='closure' and status='Absent') or
 (source='scan' and status='Present' and original_time is not null)) and version>0);
alter table attendify.qr_tokens add constraint valid_card_digest check (digest ~ '^[0-9a-f]{64}$');
create index class_history_by_time on attendify.attendance_sessions(class_id,start_at desc);
create index active_roster_by_class on attendify.class_students(class_id,student_id) where archived_at is null;
create index event_history_by_meeting on attendify.attendance_events(session_id,student_id,occurred_at);
create index current_subjects_by_class on attendify.subjects(class_id,code) where archived_at is null;
create index receipts_by_class on attendify.synchronization_logs(class_id,created_at desc);

-- Never put a client-supplied arbitrary ID list or card contents in audit data.
-- Log only IDs actually issued in this class. One query serves previews,
-- individual files and selected batch exports.
create or replace function public.attendify_cards(c uuid,ids uuid[]) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=attendify.allowed(c); result jsonb; issued uuid[];
begin
 if ids is null or cardinality(ids) not between 1 and 1000 then
   raise exception 'Choose between 1 and 1000 students per request';
 end if;
 select coalesce(jsonb_object_agg(l.student_id,attendify.proof(t.id)),'{}'),
   coalesce(array_agg(l.student_id order by l.student_id),'{}'::uuid[]) into result,issued
 from attendify.class_students l join attendify.qr_tokens t on t.student_id=l.student_id
 where l.class_id=c and l.archived_at is null and l.student_id=any(ids)
 and t.revoked_at is null and t.expires_at>now();
 insert into attendify.audit_logs(class_id,actor_id,action,occurred_at,details)
 values(c,u,'cards',now(),jsonb_build_object('students',issued,'count',cardinality(issued)));
 return result;
end $$;
revoke all on function public.attendify_cards(uuid,uuid[]) from public,anon;
grant execute on function public.attendify_cards(uuid,uuid[]) to authenticated;
revoke all on all tables in schema attendify from public,anon,authenticated;
revoke all on all functions in schema attendify from public,anon,authenticated;
notify pgrst,'reload schema';
commit;
