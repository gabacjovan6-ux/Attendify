-- Disposable PostgreSQL only. Supabase supplies these objects in hosted projects.
create role anon;
create role authenticated;
create schema auth;
create table auth.users(id uuid primary key,email text unique,email_confirmed_at timestamptz);
create function auth.uid() returns uuid language sql stable as $$
 select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
