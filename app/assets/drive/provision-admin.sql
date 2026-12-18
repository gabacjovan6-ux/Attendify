-- Run as the project owner in Supabase SQL Editor, AFTER the migrations.
-- Replace the example address with the confirmed account created in Auth.
-- Do not put a password, connection string or API key in this file.
do $bootstrap$
declare
  admin_email text := 'REPLACE-ME@example.test';
  admin_id uuid;
  new_class uuid;
begin
  select id into strict admin_id from auth.users
    where lower(email)=lower(admin_email) and email_confirmed_at is not null;
  if exists(select 1 from attendify.class_memberships where profile_id=admin_id) then
    raise exception 'This user already has a class. No new class was created.';
  end if;
  new_class:=attendify.provision(admin_id,'Class President','attendify.iq','BSIT','2','A','2026-2027','First semester');
  raise notice 'Class created %',new_class;
exception when no_data_found then
  raise exception 'Create and confirm the administrator in Supabase Auth first. Check the email in this script.';
end $bootstrap$;
