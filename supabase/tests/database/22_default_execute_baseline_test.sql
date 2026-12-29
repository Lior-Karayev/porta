-- INF #123: PUBLIC holds no EXECUTE on any application function, in any schema.
--
-- Context (issue #123, follow-up of the PR #122 review: PR122-F6, R122-2A-5, R122-2B-8): PostgreSQL grants
-- EXECUTE on every new function to PUBLIC, so a login role with no grants of its own, such as the read-only
-- deployment role porta_plan, could run any function whose EXECUTE was not revoked explicitly. The baseline
-- migration (20261221034247_baseline_shared_schema.sql, section 0b) already carries the fix: a GLOBAL default
-- privilege for role postgres (no "in schema", which is what removes the PUBLIC default for every schema,
-- present and future) and explicit revokes on every function. This file adds the proof the issue asks for:
--   1. the default-privilege rows exist in pg_default_acl;
--   2. a fresh login role with no grants (the porta_plan situation) can execute no application function;
--   3. the same holds for every schema, not only public and porta_private (a probe schema, then a catch-all
--      over every function owned by the migration owner outside the system schemas);
--   4. anon and authenticated keep exactly the contract's three read RPCs (the allow-list lives in
--      20_baseline_privileges_test.sql; here the fresh role must NOT inherit them through PUBLIC).
begin;

create extension if not exists pgtap with schema extensions;

select plan(13);

-- 1. Default privileges ------------------------------------------------------------------------------
-- defaclobjtype 'f' = functions, defaclnamespace 0 = not schema-scoped. A row whose ACL no longer lists
-- PUBLIC (grantee 0) is the form PostgreSQL stores for "revoke execute on functions from public".
select is(
  (select count(*)::int from pg_default_acl d
    where d.defaclrole = 'postgres'::regrole and d.defaclobjtype = 'f' and d.defaclnamespace = 0),
  1, 'a global default ACL for functions created by postgres exists');
select is(
  (select count(*)::int from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclrole = 'postgres'::regrole and d.defaclobjtype = 'f' and d.defaclnamespace = 0
      and a.grantee = 0),
  0, 'that default ACL grants no function privilege to PUBLIC');

-- 2. A fresh login role with no grants ---------------------------------------------------------------
create role zz_fresh_login login;
create temporary table app_functions on commit drop as
select p.oid, p.oid::regprocedure::text as signature, n.nspname as schema_name
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname in ('public', 'porta_private')
   and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e');

select cmp_ok((select count(*)::int from app_functions), '>', 0, 'the application schemas contain functions to check');
select is(
  (select count(*)::int from app_functions f where has_function_privilege('zz_fresh_login', f.oid, 'EXECUTE')),
  0, 'a fresh login role with no grants can execute no function in public or porta_private');
select is(
  (select count(*)::int from app_functions f
    where f.schema_name = 'public' and has_schema_privilege('zz_fresh_login', 'public', 'USAGE')
      and has_function_privilege('zz_fresh_login', f.oid, 'EXECUTE')),
  0, 'even with USAGE on public (which PUBLIC holds by default), the fresh role can execute no function there');
select is(
  (select count(*)::int from app_functions f where f.schema_name = 'porta_private'
      and has_schema_privilege('zz_fresh_login', 'porta_private', 'USAGE')),
  0, 'the fresh role has no USAGE on porta_private');

-- The fresh role does not inherit the authenticated-only read RPCs through PUBLIC.
select ok(not has_function_privilege('zz_fresh_login', 'public.get_my_session()', 'EXECUTE'),
  'a fresh login role cannot execute get_my_session()');
select ok(not has_function_privilege('zz_fresh_login', 'public.get_community_context()', 'EXECUTE'),
  'a fresh login role cannot execute get_community_context()');
select ok(not has_function_privilege('zz_fresh_login', 'public.list_active_gates()', 'EXECUTE'),
  'a fresh login role cannot execute list_active_gates()');

-- 3. Other schemas ----------------------------------------------------------------------------------
-- A function created now, in a schema that did not exist when the baseline ran, is private by default.
create schema zz_probe_schema;
create function zz_probe_schema.zz_probe_fn() returns int language sql set search_path = '' as 'select 1';
grant usage on schema zz_probe_schema to zz_fresh_login;
select ok(not has_function_privilege('zz_fresh_login', 'zz_probe_schema.zz_probe_fn()', 'EXECUTE'),
  'a new function in a new schema is not executable by a fresh role, even with USAGE on the schema');
select is(
  (select count(*)::int from pg_proc p
    cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    where p.oid = 'zz_probe_schema.zz_probe_fn()'::regprocedure and a.grantee = 0),
  0, 'a new function in a new schema carries no ACL entry for PUBLIC');

-- Catch-all over every function the migration owner owns outside the system schemas and extensions:
-- whatever schema a future migration adds, PUBLIC must hold no EXECUTE on its functions (the probe above
-- is included, which proves the query sees new schemas).
select is(
  (select count(*)::int from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    where p.proowner = 'postgres'::regrole
      and n.nspname not in ('pg_catalog', 'information_schema')
      and n.nspname !~ '^pg_'
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
      and a.grantee = 0 and a.privilege_type = 'EXECUTE'),
  0, 'catch-all: PUBLIC has EXECUTE on no function owned by postgres in any schema outside extensions');

-- 4. Client roles keep exactly the contract ---------------------------------------------------------
select is(
  (select array_agg(f.signature order by f.signature) from app_functions f
    where has_function_privilege('authenticated', f.oid, 'EXECUTE')
      and f.schema_name in ('public', 'porta_private')),
  array['ai_draft_authorize()', 'create_one_time_permission(text,text,uuid,timestamp with time zone,timestamp with time zone,integer,boolean,text,boolean)',
    'get_community_context()', 'get_my_session()', 'get_permission(uuid)', 'link_for(uuid)', 'list_active_gates()', 'list_my_permissions()']::text[],
  'authenticated can execute exactly the shared, permission and invitation RPCs, and no function in porta_private');

select * from finish();

rollback;
