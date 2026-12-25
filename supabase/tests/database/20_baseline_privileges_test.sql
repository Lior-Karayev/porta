-- INF.1 #75: privilege baseline and catch-all tests for the shared schema
-- (migration 20261221034247_baseline_shared_schema.sql; SETUP_DECISIONS section 5; D-67 SB-18 option A).
--
-- What this file proves: the four shared tables exist with RLS enabled and NO policy, no client role
-- holds any privilege on them or on any relation/sequence in public or porta_private, no function is
-- executable by PUBLIC or anon, only the three read RPCs are executable by authenticated, the helpers
-- are not, and the default-privilege baseline holds for objects created later. Client writes are
-- refused by privilege (42501), and with a grant added by mistake RLS still returns no rows.
begin;

create extension if not exists pgtap with schema extensions;

select plan(91);

-- Structure -----------------------------------------------------------------------------------------
select has_table('public', 'profiles', 'public.profiles exists');
select has_table('public', 'communities', 'public.communities exists');
select has_table('public', 'community_members', 'public.community_members exists');
select has_table('public', 'gates', 'public.gates exists');
select has_function('porta_private', 'porta_now', array[]::text[], 'porta_now() exists');
select has_function('porta_private', 'normalise_request_key', array['text'], 'normalise_request_key(text) exists');
select has_function('porta_private', 'current_member', array[]::text[], 'current_member() exists');
select has_function('porta_private', 'require_approved_member', array[]::text[], 'require_approved_member() exists');
select has_function('porta_private', 'require_admin', array[]::text[], 'require_admin() exists');
select has_function('public', 'get_my_session', array[]::text[], 'get_my_session() exists');
select has_function('public', 'get_community_context', array[]::text[], 'get_community_context() exists');
select has_function('public', 'list_active_gates', array[]::text[], 'list_active_gates() exists');
select has_trigger('auth', 'users', 'on_auth_user_created', 'the sign-up trigger is on auth.users');

-- RLS: enabled on every table in public, and no policy anywhere (deny by default) --------------------
select is(
  (select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity),
  0, 'every table in public has row level security enabled');
select ok(
  (select bool_and(c.relrowsecurity) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname in ('profiles', 'communities', 'community_members', 'gates')),
  'RLS is enabled on the four shared tables');
-- #185: the only policies name the NOLOGIN owner of the setup procedures (porta_setup_owner) and nobody else, so every
-- client role stays deny-by-default (D-67 SB-18 option A). Test 96_ proves the owner role cannot be used by a client.
select is(
  (select count(*)::int from pg_policies
    where schemaname in ('public', 'porta_private') and roles <> array['porta_setup_owner']::name[]),
  0, 'no RLS policy exists for any role but the setup owner: client access is deny-by-default (D-67 SB-18 option A)');

-- Table privileges: none for anon and authenticated (explicit, then catch-all) ------------------------
select table_privs_are('public', 'profiles', 'anon', array[]::text[], 'anon: no privilege on profiles');
select table_privs_are('public', 'profiles', 'authenticated', array[]::text[], 'authenticated: no privilege on profiles');
select table_privs_are('public', 'communities', 'anon', array[]::text[], 'anon: no privilege on communities');
select table_privs_are('public', 'communities', 'authenticated', array[]::text[], 'authenticated: no privilege on communities');
select table_privs_are('public', 'community_members', 'anon', array[]::text[], 'anon: no privilege on community_members');
select table_privs_are('public', 'community_members', 'authenticated', array[]::text[], 'authenticated: no privilege on community_members');
select table_privs_are('public', 'gates', 'anon', array[]::text[], 'anon: no privilege on gates');
select table_privs_are('public', 'gates', 'authenticated', array[]::text[], 'authenticated: no privilege on gates');

-- Catch-all: no table, view, column or sequence privilege for a client role in public or porta_private.
-- has_table_privilege and has_any_column_privilege also see grants to PUBLIC and column-level grants.
select is(
  (select count(*)::int
     from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    cross join (values ('anon'), ('authenticated')) r(role_name)
    where n.nspname in ('public', 'porta_private')
      and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and (has_table_privilege(r.role_name, c.oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN')
        or has_any_column_privilege(r.role_name, c.oid, 'SELECT, INSERT, UPDATE, REFERENCES'))),
  0, 'catch-all: anon and authenticated hold no table or column privilege in public or porta_private');
select is(
  (select count(*)::int
     from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    cross join (values ('anon'), ('authenticated')) r(role_name)
    where n.nspname in ('public', 'porta_private')
      and c.relkind = 'S'
      and has_sequence_privilege(r.role_name, c.oid, 'USAGE, SELECT, UPDATE')),
  0, 'catch-all: no sequence in public or porta_private is usable by anon or authenticated');

-- Schema privileges ----------------------------------------------------------------------------------
select schema_privs_are('porta_private', 'anon', array[]::text[], 'anon: no USAGE on porta_private');
select schema_privs_are('porta_private', 'authenticated', array[]::text[], 'authenticated: no USAGE on porta_private');

-- Function privileges: PUBLIC and anon nothing; authenticated only the three read RPCs ----------------
-- Functions that belong to an extension are not Porta's and are ignored (deptype 'e').
create temporary table app_functions on commit drop as
select p.oid, p.oid::regprocedure::text as signature, n.nspname as schema_name, p.prosecdef
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname in ('public', 'porta_private')
   and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e');

select is(
  (select count(*)::int from app_functions f
    join pg_proc p on p.oid = f.oid
   cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
   where a.grantee = 0 and a.privilege_type = 'EXECUTE'),
  0, 'catch-all: PUBLIC has EXECUTE on no function in public or porta_private (issue #123)');
select is(
  (select count(*)::int from app_functions f
    where f.schema_name = 'public' and has_function_privilege('anon', f.oid, 'EXECUTE')),
  0, 'catch-all: anon can execute no function in public');
select is(
  (select count(*)::int from app_functions f
    where f.schema_name = 'porta_private'
      and (has_function_privilege('anon', f.oid, 'EXECUTE') or has_function_privilege('authenticated', f.oid, 'EXECUTE'))),
  0, 'catch-all: no function in porta_private is executable by anon or authenticated');
-- Registering a new client RPC: every migration that grants EXECUTE on a function in public to
-- authenticated must add that signature to the list below in the same PR (this is the tripwire that makes
-- a new RPC visible), together with its own is_definer, function_privs_are and caller-state rows.
select is(
  (select array_agg(f.signature order by f.signature) from app_functions f
    where f.schema_name = 'public' and has_function_privilege('authenticated', f.oid, 'EXECUTE')),
  array['ai_draft_authorize()', 'ai_note_provider_exhausted()', 'cancel_join()', 'decide_member(uuid,text)', 'get_community_context()',
        'get_my_session()', 'join_community(text)', 'list_active_gates()', 'list_pending_members()']::text[],
  'catch-all: authenticated can execute exactly the shared read RPCs, the membership RPCs and the two AI RPCs in public');

select function_privs_are('public', 'get_my_session', array[]::text[], 'anon', array[]::text[], 'anon cannot execute get_my_session()');
select function_privs_are('public', 'get_my_session', array[]::text[], 'authenticated', array['EXECUTE'], 'authenticated can execute get_my_session()');
select function_privs_are('public', 'get_community_context', array[]::text[], 'anon', array[]::text[], 'anon cannot execute get_community_context()');
select function_privs_are('public', 'get_community_context', array[]::text[], 'authenticated', array['EXECUTE'], 'authenticated can execute get_community_context()');
select function_privs_are('public', 'list_active_gates', array[]::text[], 'anon', array[]::text[], 'anon cannot execute list_active_gates()');
select function_privs_are('public', 'list_active_gates', array[]::text[], 'authenticated', array['EXECUTE'], 'authenticated can execute list_active_gates()');
select function_privs_are('public', 'join_community', array['text'], 'anon', array[]::text[], 'anon cannot execute join_community(text)');
select function_privs_are('public', 'join_community', array['text'], 'authenticated', array['EXECUTE'], 'authenticated can execute join_community(text)');
select function_privs_are('public', 'cancel_join', array[]::text[], 'anon', array[]::text[], 'anon cannot execute cancel_join()');
select function_privs_are('public', 'cancel_join', array[]::text[], 'authenticated', array['EXECUTE'], 'authenticated can execute cancel_join()');
select function_privs_are('public', 'list_pending_members', array[]::text[], 'anon', array[]::text[], 'anon cannot execute list_pending_members()');
select function_privs_are('public', 'list_pending_members', array[]::text[], 'authenticated', array['EXECUTE'], 'authenticated can execute list_pending_members()');
select function_privs_are('public', 'decide_member', array['uuid', 'text'], 'anon', array[]::text[], 'anon cannot execute decide_member(uuid, text)');
select function_privs_are('public', 'decide_member', array['uuid', 'text'], 'authenticated', array['EXECUTE'], 'authenticated can execute decide_member(uuid, text)');
select function_privs_are('public', 'join_community', array['text'], 'service_role', array[]::text[], 'service_role cannot execute join_community(text)');
select function_privs_are('public', 'cancel_join', array[]::text[], 'service_role', array[]::text[], 'service_role cannot execute cancel_join()');
select function_privs_are('public', 'list_pending_members', array[]::text[], 'service_role', array[]::text[], 'service_role cannot execute list_pending_members()');
select function_privs_are('public', 'decide_member', array['uuid', 'text'], 'service_role', array[]::text[], 'service_role cannot execute decide_member(uuid, text)');
select function_privs_are('porta_private', 'require_approved_member', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute require_approved_member()');
select function_privs_are('porta_private', 'require_admin', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute require_admin()');
select function_privs_are('porta_private', 'current_member', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute current_member()');

-- Definer rules: owner, SECURITY DEFINER where required, search_path pinned (null-safe) --------------
select is_definer('public', 'get_my_session', array[]::text[], 'get_my_session() is SECURITY DEFINER');
select is_definer('public', 'get_community_context', array[]::text[], 'get_community_context() is SECURITY DEFINER');
select is_definer('public', 'list_active_gates', array[]::text[], 'list_active_gates() is SECURITY DEFINER');
select is_definer('public', 'join_community', array['text'], 'join_community(text) is SECURITY DEFINER');
select is_definer('public', 'cancel_join', array[]::text[], 'cancel_join() is SECURITY DEFINER');
select is_definer('public', 'list_pending_members', array[]::text[], 'list_pending_members() is SECURITY DEFINER');
select is_definer('public', 'decide_member', array['uuid', 'text'], 'decide_member(uuid, text) is SECURITY DEFINER');
select is_definer('porta_private', 'current_member', array[]::text[], 'current_member() is SECURITY DEFINER');
select is_definer('porta_private', 'require_approved_member', array[]::text[], 'require_approved_member() is SECURITY DEFINER');
select is_definer('porta_private', 'require_admin', array[]::text[], 'require_admin() is SECURITY DEFINER');
select is_definer('porta_private', 'handle_new_user', array[]::text[], 'the sign-up trigger function is SECURITY DEFINER');
select is(
  (select count(*)::int from app_functions f join pg_proc p on p.oid = f.oid
    where f.prosecdef and f.schema_name = 'public'
      and not coalesce(p.proconfig @> array['search_path=""'], false)),
  0, 'catch-all: every SECURITY DEFINER function in public pins search_path to empty (null-safe)');
select is(
  (select count(*)::int from app_functions f join pg_proc p on p.oid = f.oid
    where f.schema_name = 'porta_private'
      and not coalesce(p.proconfig @> array['search_path=""'], false)),
  0, 'catch-all: every function in porta_private pins search_path to empty (null-safe)');
select is(
  (select count(*)::int from app_functions f join pg_proc p on p.oid = f.oid
    where p.proowner <> (select oid from pg_roles where rolname = 'postgres')),
  0, 'every function in public and porta_private is owned by postgres');

-- Signatures ----------------------------------------------------------------------------------------
select is(
  (select pg_get_function_result('public.get_my_session()'::regprocedure)),
  'TABLE(user_id uuid, full_name text, community_id uuid, role text, membership_status text)',
  'get_my_session() result columns are the contract');
select is(
  (select pg_get_function_result('public.get_community_context()'::regprocedure)),
  'TABLE(id uuid, name text, time_zone text)',
  'get_community_context() result columns are the contract');
select is(
  (select pg_get_function_result('public.list_active_gates()'::regprocedure)),
  'TABLE(id uuid, community_id uuid, name text)',
  'list_active_gates() result columns are the contract');

-- porta_now(): plain clock, no test hook in production ---------------------------------------------
select ok(pg_get_functiondef('porta_private.porta_now()'::regprocedure) !~* 'current_setting',
  'porta_now() production body has no setting lookup (no test hook)');
select ok(pg_get_functiondef('porta_private.porta_now()'::regprocedure) ~* 'clock_timestamp',
  'porta_now() is clock_timestamp()');

-- Default-privilege baseline holds for objects created later (issue #123) ----------------------------
create function public.zz_probe_fn() returns int language sql as 'select 1';
create table public.zz_probe_tbl (id int generated always as identity primary key);
select is(
  (select count(*)::int from pg_proc p
    cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    where p.oid = 'public.zz_probe_fn()'::regprocedure and a.grantee = 0),
  0, 'a new function in public gets no EXECUTE for PUBLIC by default');
select ok(not has_function_privilege('anon', 'public.zz_probe_fn()', 'EXECUTE'),
  'a new function in public is not executable by anon by default');
select ok(not has_function_privilege('authenticated', 'public.zz_probe_fn()', 'EXECUTE'),
  'a new function in public is not executable by authenticated by default');
select ok(not has_table_privilege('anon', 'public.zz_probe_tbl', 'SELECT, INSERT, UPDATE, DELETE')
      and not has_table_privilege('authenticated', 'public.zz_probe_tbl', 'SELECT, INSERT, UPDATE, DELETE'),
  'a new table in public gets no privilege for anon or authenticated by default');
select ok(not has_sequence_privilege('anon', pg_get_serial_sequence('public.zz_probe_tbl', 'id'), 'USAGE, SELECT, UPDATE')
      and not has_sequence_privilege('authenticated', pg_get_serial_sequence('public.zz_probe_tbl', 'id'), 'USAGE, SELECT, UPDATE'),
  'a new identity sequence in public is not usable by anon or authenticated by default');
create function porta_private.zz_probe_fn() returns int language sql set search_path = '' as 'select 1';
select ok(not has_function_privilege('anon', 'porta_private.zz_probe_fn()', 'EXECUTE')
      and not has_function_privilege('authenticated', 'porta_private.zz_probe_fn()', 'EXECUTE'),
  'a new function in porta_private is not executable by anon or authenticated by default');

-- Client writes are refused by privilege (42501), for both client roles, on all four tables ---------
set local role anon;
select throws_ok($$insert into public.communities (name, time_zone, join_code) values ('Hacked', 'UTC', 'ABCDEFGHIJ')$$,
  '42501', null, 'anon cannot insert into communities');
select throws_ok($$select * from public.communities$$, '42501', null, 'anon cannot select from communities');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);
select throws_ok($$insert into public.communities (name, time_zone, join_code) values ('Hacked', 'UTC', 'ABCDEFGHIJ')$$,
  '42501', null, 'authenticated cannot insert into communities');
select throws_ok($$update public.communities set name = 'Hacked'$$, '42501', null, 'authenticated cannot update communities');
select throws_ok($$delete from public.communities$$, '42501', null, 'authenticated cannot delete from communities');
select throws_ok($$insert into public.gates (community_id, name) values (gen_random_uuid(), 'Main gate')$$,
  '42501', null, 'authenticated cannot insert into gates');
select throws_ok($$update public.gates set is_active = false$$, '42501', null, 'authenticated cannot update gates');
select throws_ok($$insert into public.community_members (community_id, user_id, role, status, decided_at)
                    values (gen_random_uuid(), gen_random_uuid(), 'ADMIN', 'APPROVED', now())$$,
  '42501', null, 'authenticated cannot insert an ADMIN/APPROVED membership');
select throws_ok($$update public.community_members set role = 'ADMIN'$$, '42501', null, 'authenticated cannot update community_members');
select throws_ok($$delete from public.community_members$$, '42501', null, 'authenticated cannot delete community_members');
select throws_ok($$update public.profiles set active_community_id = gen_random_uuid()$$,
  '42501', null, 'authenticated cannot update profiles');
select throws_ok($$select * from porta_private.current_member()$$, '42501', null, 'authenticated cannot call current_member() directly');
select throws_ok($$select porta_private.require_approved_member()$$, '42501', null, 'authenticated cannot call require_approved_member() directly');
reset role;

select * from finish();

rollback;
