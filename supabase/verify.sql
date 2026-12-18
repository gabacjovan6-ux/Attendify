-- Read-only checks for Supabase SQL Editor. No student identities or tokens returned.
select count(*) as protected_tables, bool_and(c.relrowsecurity) as all_rls_enabled,
       bool_and(not has_table_privilege('anon',c.oid,'SELECT')) as no_anonymous_reads,
       bool_and(not has_table_privilege('authenticated',c.oid,'INSERT,UPDATE,DELETE')) as no_direct_writes
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='attendify' and c.relkind='r';

select p.proname as function_name,p.prosecdef as owner_checked,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as signed_in_execute,
       has_function_privilege('anon',p.oid,'EXECUTE') as anonymous_execute
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname like 'attendify_%' order by p.proname;

select count(*) as active_admin_assignments from attendify.class_memberships
where role='admin' and revoked_at is null;
