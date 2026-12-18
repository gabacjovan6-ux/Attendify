-- Apply as the project database owner. The API exposes functions only.
begin;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create schema attendify;
revoke all on schema attendify from public, anon, authenticated;
set local search_path = attendify, pg_catalog;
alter default privileges in schema attendify revoke execute on functions from public;
create table institutions (
 id uuid primary key default gen_random_uuid(), name text not null check(trim(name)<>''),
 timezone text not null default 'Asia/Manila', logo text default '' check(length(logo)<=400000),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table profiles (
 id uuid primary key references auth.users, name text not null check(trim(name)<>''),
 disabled_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table classes (
 id uuid primary key default gen_random_uuid(), institution_id uuid not null references institutions,
 program text not null, year_level text not null, section text not null, academic_year text not null, semester text not null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(), archived_at timestamptz,
 unique(id,institution_id), unique(institution_id,program,year_level,section,academic_year,semester));
create table class_memberships (
 id uuid primary key default gen_random_uuid(), class_id uuid not null references classes, profile_id uuid not null references profiles,
 role text not null check(role in ('admin','teacher')), revoked_at timestamptz, created_at timestamptz not null default now(),
 unique(class_id,profile_id));
create index by_member on class_memberships(profile_id,class_id) where revoked_at is null;
create table devices (
 id uuid primary key, profile_id uuid not null references profiles, created_at timestamptz not null default now(),
 last_sync timestamptz, revoked_at timestamptz);
create table students (
 id uuid primary key, institution_id uuid not null references institutions,
 name text not null check(length(trim(name)) between 1 and 150),
 number text not null check(length(trim(number)) between 1 and 60),
 email text not null check(email ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'),
 personal text not null default '' check(personal='' or personal ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique(id,institution_id));
create unique index registry_number on students(institution_id,upper(trim(number)));
create table class_students (
 id uuid primary key default gen_random_uuid(), class_id uuid not null, institution_id uuid not null, student_id uuid not null,
 program text not null, year_level text not null, section text not null, archived_at timestamptz, created_at timestamptz not null default now(),
 foreign key(class_id,institution_id) references classes(id,institution_id),
 foreign key(student_id,institution_id) references students(id,institution_id), unique(class_id,student_id));
create table subjects (
 id uuid primary key, class_id uuid not null references classes, code text not null check(trim(code)<>''),
 name text not null check(trim(name)<>''), instructor text not null default '', schedule text not null check(trim(schedule)<>''),
 academic_year text not null, semester text not null, archived_at timestamptz, created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(), unique(id,class_id));
create unique index subject_codes on subjects(class_id,upper(trim(code)),academic_year,semester);
create table enrollments (
 id uuid primary key default gen_random_uuid(), class_id uuid not null, subject_id uuid not null, student_id uuid not null,
 created_at timestamptz not null default now(), ended_at timestamptz,
 foreign key(subject_id,class_id) references subjects(id,class_id),
 foreign key(class_id,student_id) references class_students(class_id,student_id),
 unique(id,class_id,subject_id,student_id));
create unique index current_enrollment on enrollments(subject_id,student_id) where ended_at is null;
create table qr_tokens (
 id uuid primary key, student_id uuid not null references students, digest text not null unique check(length(digest)=64),
 created_at timestamptz not null default now(), expires_at timestamptz not null, revoked_at timestamptz,
 issued_by uuid not null references profiles, check(expires_at>created_at));
create unique index active_qr on qr_tokens(student_id) where revoked_at is null;
create table issuer (singleton boolean primary key default true check(singleton), secret bytea not null);
insert into issuer(secret) values(extensions.gen_random_bytes(32));
create table attendance_sessions (
 id uuid primary key, class_id uuid not null, subject_id uuid not null, day date not null, start_at timestamptz not null,
 end_at timestamptz not null check(end_at>start_at), opened_at timestamptz, closed_at timestamptz,
 status text not null check(status in ('Scheduled','Open','Closed')), generation int not null default 1,
 created_by uuid not null references profiles, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 foreign key(subject_id,class_id) references subjects(id,class_id),unique(id,subject_id,class_id),
 unique(subject_id,start_at),check((status='Closed')=(closed_at is not null)));
create index history_by_subject on attendance_sessions(subject_id,day);
create table session_roster (
 id uuid primary key default gen_random_uuid(), session_id uuid not null, class_id uuid not null, subject_id uuid not null,
 enrollment_id uuid not null, student_id uuid not null, created_at timestamptz not null default now(),
 foreign key(session_id,subject_id,class_id) references attendance_sessions(id,subject_id,class_id),
 foreign key(enrollment_id,class_id,subject_id,student_id) references enrollments(id,class_id,subject_id,student_id),
 unique(session_id,student_id));
create table attendance_records (
 id uuid primary key default gen_random_uuid(), session_id uuid not null, student_id uuid not null,
 status text not null check(status in ('Present','Absent','Excused')), source text not null check(source in ('scan','manual','closure')),
 original_time timestamptz, recorded_at timestamptz not null, actor_id uuid not null references profiles,
 version integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 foreign key(session_id,student_id) references session_roster(session_id,student_id),unique(session_id,student_id));
create index records_by_student on attendance_records(student_id,session_id);
create table attendance_events (
 id uuid primary key default gen_random_uuid(), session_id uuid not null, student_id uuid not null,
 command_id uuid not null,actor_id uuid not null references profiles, prior text, next_status text, reason text not null,
 occurred_at timestamptz not null, created_at timestamptz not null default now(),
 foreign key(session_id,student_id) references session_roster(session_id,student_id),unique(command_id,session_id,student_id));
create table audit_logs (
 id uuid primary key default gen_random_uuid(),class_id uuid not null references classes,actor_id uuid not null references profiles,
 action text not null, entity_id uuid, reason text not null default '', details jsonb not null default '{}',
 occurred_at timestamptz not null, created_at timestamptz not null default now());
create index audit_class on audit_logs(class_id,created_at desc);
create table synchronization_logs (
 event_id uuid primary key,class_id uuid not null references classes,actor_id uuid not null references profiles,
 device_id uuid not null references devices,fingerprint text not null,result jsonb not null,created_at timestamptz not null default now());
create index receipts_device on synchronization_logs(device_id,created_at);
do $$
declare n text;
begin
 for n in select tablename from pg_tables where schemaname='attendify' loop
   execute format('alter table attendify.%I enable row level security',n);
 end loop;
end $$;
revoke all on all tables in schema attendify from public,anon,authenticated;
-- No direct policies. Only owner-run functions below are allowed through RLS.
create function attendify.allowed(c uuid) returns uuid language plpgsql set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if u is null or not exists(select 1 from attendify.class_memberships m join attendify.profiles p on p.id=m.profile_id
 join attendify.classes a on a.id=m.class_id where m.class_id=c and m.profile_id=u and role='admin'
 and p.disabled_at is null and m.revoked_at is null and a.archived_at is null) then
 raise exception 'Administrator access required' using errcode='42501'; end if;
 return u;
end $$;
create function attendify.proof(t uuid) returns text language sql set search_path='' as $$
 select 'AT1.'||encode(extensions.hmac(convert_to('attendify:v1:'||t::text,'UTF8'),secret,'sha256'),'hex') from attendify.issuer
$$;
create function attendify.issue(s uuid,actor uuid) returns void language plpgsql set search_path='' as $$
declare token uuid:=gen_random_uuid();
begin
 update attendify.qr_tokens set revoked_at=now() where student_id=s and revoked_at is null;
 insert into attendify.qr_tokens(id,student_id,digest,expires_at,issued_by)
 values(token,s,encode(sha256(convert_to(attendify.proof(token),'UTF8')),'hex'),now()+interval '1 year',actor);
end $$;
-- Run only as an institution operator, after creating the user in Supabase Authentication.
create function attendify.provision(u uuid, admin_name text, school text, program text, level_name text, section_name text, yr text, term text)
returns uuid language plpgsql set search_path='' as $$
declare inst uuid; c uuid;
begin
 insert into attendify.profiles(id,name) values(u,admin_name) on conflict(id) do nothing;
 insert into attendify.institutions(name) values(school) returning id into inst;
 insert into attendify.classes(institution_id,program,year_level,section,academic_year,semester)
 values(inst,program,level_name,section_name,yr,term) returning id into c;
 insert into attendify.class_memberships(class_id,profile_id,role) values(c,u,'admin');
 return c;
end $$;
create function public.attendify_classes() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'title',concat_ws(' ',c.program,c.year_level,c.section,c.academic_year,c.semester)) order by c.created_at),'[]')
 from attendify.classes c join attendify.class_memberships m on m.class_id=c.id join attendify.profiles p on p.id=m.profile_id
 where m.profile_id=auth.uid() and m.role='admin' and m.revoked_at is null and c.archived_at is null and p.disabled_at is null
$$;
create function public.attendify_snapshot(c uuid,device uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=attendify.allowed(c);
begin
 insert into attendify.devices(id,profile_id,last_sync) values(device,u,now())
 on conflict(id) do update set last_sync=now() where attendify.devices.profile_id=u and attendify.devices.revoked_at is null;
 if not found then raise exception 'Device access denied' using errcode='42501'; end if;
 return jsonb_build_object(
 'settings',(select jsonb_build_object('institution',i.name,'logo',i.logo,'profile',p.name,'section',a.section,'program',a.program,
 'year_level',a.year_level,'academic_year',a.academic_year,'semester',a.semester,'timezone',i.timezone)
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
 'marks',coalesce((select jsonb_object_agg(m.student_id,to_jsonb(m)) from attendify.attendance_records m where m.session_id=a.id),'{}'))
 order by a.start_at desc) from attendify.attendance_sessions a where a.class_id=c),'[]'),
 'audit',coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from
 (select a.*,p.name actor from attendify.audit_logs a join attendify.profiles p on p.id=a.actor_id where a.class_id=c order by a.created_at desc limit 500)x),'[]'),
 'server_time',now());
end $$;
create function public.attendify_cards(c uuid,ids uuid[]) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=attendify.allowed(c); result jsonb;
begin
 select coalesce(jsonb_object_agg(l.student_id,attendify.proof(t.id)),'{}') into result
 from attendify.class_students l join attendify.qr_tokens t on t.student_id=l.student_id
 where l.class_id=c and l.archived_at is null and l.student_id=any(ids) and t.revoked_at is null and t.expires_at>now();
 insert into attendify.audit_logs(class_id,actor_id,action,occurred_at,details) values(c,u,'cards',now(),jsonb_build_object('students',ids));
 return result;
end $$;
revoke all on all functions in schema attendify from public,anon,authenticated;
revoke all on function public.attendify_classes(),public.attendify_snapshot(uuid,uuid),public.attendify_cards(uuid,uuid[]) from public,anon;
grant execute on function public.attendify_classes(),public.attendify_snapshot(uuid,uuid),public.attendify_cards(uuid,uuid[]) to authenticated;
commit;
