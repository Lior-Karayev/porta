-- INF #185 (P-F01.4 F014-8, AC-10.26, AC-10.32): the setup procedures, the two execution roles and the run ledger.
-- Migration 20261221130000_porta_setup_procedures.sql. The real two-session proofs (concurrent runs, concurrent
-- last-gate deactivations, rollback of a whole run) are in supabase/tests/setup/setup_concurrency.sh (the executor end to end is part 2 of #185).
--
-- What this file proves:
--   1. structure: the roles carry no dangerous attribute; the schema, its functions and the ledger have the owner, the
--      SECURITY DEFINER hygiene (search_path pinned, STABLE verify functions) and exactly the expected function list;
--   2. privileges: no client role and no PUBLIC grant executes any porta_setup function; the routine role executes the
--      routine set and nothing more; only the admin role executes make_administrator and remove_member; neither setup
--      role holds any table privilege, CREATE or a membership in the other; the ledger is append-only for its owner;
--   3. behaviour of each procedure as the routine role, as the admin role and as a client role: idempotence
--      (created / updated / unchanged), the database rules, the last-active-gate rule, the privileged calls refused to
--      the routine role, the administrator re-instatement rule;
--   4. the ledger functions and the verify functions.
begin;

create extension if not exists pgtap with schema extensions;

-- Run a statement as a role (SET LOCAL ROLE: the session user stays, which is what the roles' privilege checks use) and
-- report the first value, or 'ERR <sqlstate> <message>'. Gone at rollback.
create function pg_temp.as_role(p_role text, p_sql text) returns text language plpgsql as $$
declare
  v text;
begin
  execute pg_catalog.format('set local role %I', p_role);
  begin
    execute p_sql into v;
  exception when others then
    reset role;
    return 'ERR ' || sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return coalesce(v, '');
end;
$$;

grant porta_setup, porta_setup_admin to current_user with set true, inherit false;

select plan(129);

-- 1. Structure ------------------------------------------------------------------------------------------------
select has_role('porta_setup_owner', 'role porta_setup_owner exists');
select has_role('porta_setup', 'role porta_setup exists');
select has_role('porta_setup_admin', 'role porta_setup_admin exists');
select is(
  (select count(*)::int from pg_roles
    where rolname in ('porta_setup_owner', 'porta_setup', 'porta_setup_admin')
      and (rolsuper or rolbypassrls or rolcreaterole or rolcreatedb or rolreplication or rolinherit)),
  0, 'the three roles have no superuser, BYPASSRLS, CREATEROLE, CREATEDB, REPLICATION or INHERIT attribute');
select is(
  (select count(*)::int from pg_roles
    where rolname in ('porta_setup_owner', 'porta_setup', 'porta_setup_admin') and rolcanlogin),
  0, 'no setup role can log in: the migration sets no password (Lior sets the two passwords in the dashboard)');
select is(
  (select count(*)::int from pg_auth_members m
     join pg_roles r on r.oid = m.roleid join pg_roles mm on mm.oid = m.member
    where r.rolname in ('porta_setup', 'porta_setup_admin', 'porta_setup_owner')
      and mm.rolname in ('porta_setup', 'porta_setup_admin', 'porta_setup_owner')),
  0, 'the setup roles are not members of each other');
select schema_owner_is('porta_setup', 'porta_setup_owner', 'schema porta_setup is owned by porta_setup_owner');
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'porta_setup' and pg_get_userbyid(p.proowner) <> 'porta_setup_owner'),
  0, 'every porta_setup function is owned by porta_setup_owner, not postgres');
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'porta_setup' and p.prosecdef
      and not (coalesce(p.proconfig, '{}') @> array['search_path=""'])),
  0, 'every SECURITY DEFINER function pins search_path to the empty string');
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'porta_setup' and p.proname like 'verify\_%' and p.provolatile <> 's'),
  0, 'every verify_* function is STABLE (read-only)');
select set_eq(
  $$select p.proname::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'porta_setup'$$,
  $$values ('_caller'), ('_guard'), ('_require_run'), ('_community_id'), ('create_community'), ('add_gate'), ('rename_gate'),
           ('set_gate_active'), ('make_administrator'), ('remove_member'), ('reinstate_member'),
           ('verify_community'), ('verify_gate'), ('verify_gate_count'), ('verify_member'),
           ('run_begin'), ('run_call'), ('run_verify'), ('run_finish')$$,
  'the schema holds exactly the documented functions (a new one must be added here, reviewed and classified)');
select has_table('porta_private', 'setup_runs', 'the ledger exists');
select is((select relrowsecurity from pg_class where oid = 'porta_private.setup_runs'::regclass), true,
  'the ledger has row level security enabled');

-- 2. Privileges -----------------------------------------------------------------------------------------------
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'porta_setup'
      and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
        or has_function_privilege('service_role', p.oid, 'execute'))),
  0, 'AC-10.26: anon, authenticated and service_role execute no porta_setup function');
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'porta_setup'
      and (p.proacl is null or exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0))),
  0, 'no porta_setup function has a PUBLIC grant (EXECUTE revoked from PUBLIC)');
select set_eq(
  $$select p.proname::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'porta_setup' and has_function_privilege('porta_setup', p.oid, 'execute')
       and p.proname not in ('_caller')$$,
  $$values ('create_community'), ('add_gate'), ('rename_gate'), ('set_gate_active'), ('reinstate_member'),
           ('verify_community'), ('verify_gate'), ('verify_gate_count'), ('verify_member'),
           ('run_begin'), ('run_call'), ('run_verify'), ('run_finish')$$,
  'the routine role executes exactly the routine procedures, the verify functions and the run functions');
select is(has_function_privilege('porta_setup', 'porta_setup.make_administrator(text, text)', 'execute'), false,
  'the routine role cannot execute make_administrator');
select is(has_function_privilege('porta_setup', 'porta_setup.remove_member(text, text)', 'execute'), false,
  'the routine role cannot execute remove_member');
select set_eq(
  $$select p.proname::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'porta_setup' and has_function_privilege('porta_setup_admin', p.oid, 'execute')
       and p.proname not in ('_caller')$$,
  $$values ('create_community'), ('add_gate'), ('rename_gate'), ('set_gate_active'), ('reinstate_member'),
           ('verify_community'), ('verify_gate'), ('verify_gate_count'), ('verify_member'),
           ('run_begin'), ('run_call'), ('run_verify'), ('run_finish'), ('make_administrator'), ('remove_member')$$,
  'the admin role executes the routine set plus make_administrator and remove_member');
select is(has_function_privilege('porta_setup_admin', 'porta_setup._guard(boolean)', 'execute'), false,
  'the internal guard is executable by no setup role');
select is(
  (select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'porta_private', 'porta_setup') and c.relkind in ('r', 'p', 'v', 'm', 'S')
      and (has_table_privilege('porta_setup', c.oid, 'select,insert,update,delete,truncate,references,trigger')
        or has_table_privilege('porta_setup_admin', c.oid, 'select,insert,update,delete,truncate,references,trigger'))),
  0, 'neither setup role holds any table privilege');
select is_empty(
  $$select n.nspname from pg_namespace n
     where n.nspname !~ '^pg_(toast_)?temp_'
       and (has_schema_privilege('porta_setup', n.oid, 'create') or has_schema_privilege('porta_setup_admin', n.oid, 'create'))$$,
  'neither setup role can CREATE in any schema');
select is(has_schema_privilege('porta_setup', 'porta_private', 'usage'), false, 'porta_setup has no USAGE on porta_private');
select is(has_schema_privilege('porta_setup_admin', 'porta_private', 'usage'), false,
  'porta_setup_admin has no USAGE on porta_private');
select is(has_table_privilege('porta_setup_owner', 'porta_private.setup_runs', 'select'), true, 'the owner can read the ledger');
select is(has_table_privilege('porta_setup_owner', 'porta_private.setup_runs', 'insert'), true, 'the owner can append to the ledger');
select is(has_table_privilege('porta_setup_owner', 'porta_private.setup_runs', 'update'), false,
  'the owner cannot update the ledger (append-only)');
select is(has_table_privilege('porta_setup_owner', 'porta_private.setup_runs', 'delete'), false,
  'the owner cannot delete from the ledger');
select is(has_table_privilege('authenticated', 'porta_private.setup_runs', 'insert'), false, 'authenticated cannot write the ledger');
select is(has_table_privilege('service_role', 'porta_private.setup_runs', 'insert'), false, 'service_role cannot write the ledger');
select is(has_function_privilege('service_role', 'porta_private.setup_user_id(text)', 'execute'), false,
  'service_role cannot call the e-mail lookup (no e-mail to id oracle)');
select is(has_column_privilege('porta_setup_owner', 'public.communities', 'time_zone', 'update'), true, 'PR201-03: the owner can update a time zone');
select is(has_column_privilege('porta_setup_owner', 'public.communities', 'join_code', 'update'), false, 'PR201-03: but not a join code');
select is(has_column_privilege('porta_setup_owner', 'public.gates', 'community_id', 'update'), false, 'PR201-03: nor move a gate to another community');
select is(has_column_privilege('porta_setup_owner', 'public.community_members', 'user_id', 'update'), false, 'PR201-03: nor change whose membership it is');
select is(has_table_privilege('authenticated', 'porta_private.setup_runs', 'select'), false, 'authenticated cannot read the ledger');
select is(has_table_privilege('anon', 'porta_private.setup_runs', 'select'), false, 'anon cannot read the ledger');
select is(
  (select count(*)::int from pg_policies where schemaname in ('public', 'porta_private') and roles = array['porta_setup_owner']::name[]),
  5, 'exactly the five owner policies exist (communities, gates, community_members, profiles, setup_runs)');
select is(
  (select count(*)::int from pg_policies where schemaname in ('public', 'porta_private') and not ('porta_setup_owner' = any (roles))),
  0, 'no policy applies to any other role');

-- Clients: refused at the schema (no USAGE) -----------------------------------------------------------------------
select matches(pg_temp.as_role('authenticated', $$select porta_setup.create_community('Hacked', 'UTC')$$), '^ERR 42501 ',
  'authenticated cannot call create_community');
select matches(pg_temp.as_role('anon', $$select porta_setup.set_gate_active('x', 'y', false)$$), '^ERR 42501 ',
  'anon cannot call set_gate_active');
select matches(pg_temp.as_role('service_role', $$select porta_setup.make_administrator('x', 'y@z.test')$$), '^ERR 42501 ',
  'service_role cannot call make_administrator');
select matches(pg_temp.as_role('service_role', $$select porta_setup.run_begin('a', 'b', 'c', 'd')$$), '^ERR 42501 ',
  'service_role cannot call run_begin');

-- 3. Behaviour: the routine role ---------------------------------------------------------------------------------------
select is(pg_temp.as_role('porta_setup', $$select porta_setup.add_gate('Setup Test Community', 'Gate Z')$$),
  'ERR P0001 setup-run-not-started', 'PR201-02: a mutating procedure refuses outside a run');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('Setup Test Community', 'none@demo.porta.test')$$),
  'ERR P0001 setup-run-not-started', 'PR201-02: and the privileged ones too');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_begin('supabase/setup/runs/20261222-pgtap.sql', repeat('9', 64), repeat('8', 40), '1')$$),
  'run', 'a run is started: the procedures below run inside it (one transaction, like the executor)');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.create_community('Setup Test Community', 'Asia/Jerusalem')$$),
  'created', 'create_community: created');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.create_community('Setup Test Community', 'Asia/Jerusalem')$$),
  'unchanged', 'create_community: a second run is unchanged');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.create_community('setup test community', 'Asia/Jerusalem')$$),
  'unchanged', 'create_community: the natural key is the name, case-insensitive');
select is((select count(*)::int from public.communities where lower(name) = 'setup test community'), 1, 'one community row');
select matches((select join_code from public.communities where name = 'Setup Test Community'), '^[A-Z2-9]{12}$',
  'the join code is 12 characters from the unambiguous alphabet (never printed by the procedure)');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.create_community('Setup Test Community', 'Europe/London')$$),
  'updated', 'create_community: a changed time zone is updated');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.create_community('Setup Test Community', 'Asia/Jerusalem')$$),
  'updated', 'create_community: and back');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.create_community('Other Community', 'Not/AZone')$$),
  'ERR P0001 invalid-time-zone', 'create_community: an unknown time zone is refused by the database trigger');
select matches(pg_temp.as_role('porta_setup', $$select porta_setup.create_community('X', 'UTC')$$), '^ERR 23514 ',
  'create_community: a one-character name is refused by the table constraint');
select matches(pg_temp.as_role('porta_setup', $$select porta_setup.create_community(' padded ', 'UTC')$$), '^ERR 23514 ',
  'create_community: an untrimmed name is refused by the table constraint');

select is(pg_temp.as_role('porta_setup', $$select porta_setup.add_gate('Setup Test Community', 'Gate A')$$), 'created', 'add_gate: created');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.add_gate('Setup Test Community', 'Gate A')$$), 'unchanged', 'add_gate: second run unchanged');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.add_gate('Setup Test Community', 'GATE a')$$), 'unchanged',
  'add_gate: unique per community, case-insensitive');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.add_gate('Setup Test Community', 'Gate B')$$), 'created', 'add_gate: second gate');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.add_gate('No Such Community', 'Gate A')$$),
  'ERR P0001 setup-community-not-found', 'add_gate: an unknown community is refused');
select matches(pg_temp.as_role('porta_setup', $$select porta_setup.add_gate('Setup Test Community', 'G')$$), '^ERR 23514 ',
  'add_gate: a one-character name is refused by the table constraint');
select matches(pg_temp.as_role('porta_setup', $$select porta_setup.add_gate('Setup Test Community', repeat('x', 41))$$), '^ERR 23514 ',
  'add_gate: a 41-character name is refused by the table constraint');

select is(pg_temp.as_role('porta_setup', $$select porta_setup.rename_gate('Setup Test Community', 'Gate A', 'Gate Alpha')$$),
  'updated', 'rename_gate: updated');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.rename_gate('Setup Test Community', 'Gate A', 'Gate Alpha')$$),
  'unchanged', 'rename_gate: a second run is unchanged (already renamed)');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.rename_gate('Setup Test Community', 'Gate Alpha', 'Gate B')$$),
  'ERR P0001 setup-gate-name-taken', 'rename_gate: a taken name is refused');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.rename_gate('Setup Test Community', 'No Such Gate', 'Whatever')$$),
  'ERR P0001 setup-gate-not-found', 'rename_gate: an unknown gate is refused');

select is(pg_temp.as_role('porta_setup', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate B', false)$$), 'updated',
  'set_gate_active: an ordinary deactivation (another gate stays active) is routine');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate B', false)$$), 'unchanged',
  'set_gate_active: a second run is unchanged');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate Alpha', false)$$),
  'ERR 42501 setup-privileged-required', 'set_gate_active: the LAST active gate cannot be switched off by the routine role');
select is((select is_active from public.gates g join public.communities c on c.id = g.community_id
            where c.name = 'Setup Test Community' and g.name = 'Gate Alpha'), true,
  'the refused deactivation changed nothing');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate B', true)$$), 'updated',
  'set_gate_active: switched on again');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate Alpha', false)$$), 'updated',
  'set_gate_active: with another gate active, Gate Alpha can go off');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate Alpha', true)$$), 'updated',
  'set_gate_active: and on');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate Alpha', null)$$),
  'ERR P0001 setup-argument-invalid', 'set_gate_active: a null flag is refused');

-- Privileged calls are refused to the routine role by the database (classification bypass) -----------------------------
select matches(pg_temp.as_role('porta_setup', $$select porta_setup.make_administrator('Setup Test Community', 'none@demo.porta.test')$$),
  '^ERR 42501 ', 'the routine role cannot make an administrator');
select matches(pg_temp.as_role('porta_setup', $$select porta_setup.remove_member('Setup Test Community', 'resident@demo.porta.test')$$),
  '^ERR 42501 ', 'the routine role cannot remove a member');
select is((select count(*)::int from public.community_members m join public.communities c on c.id = m.community_id
            where c.name = 'Setup Test Community'), 0, 'the refused calls changed nothing');

-- 3b. Behaviour: the privileged role ---------------------------------------------------------------------------------------
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate B', false)$$), 'updated',
  'admin: Gate B off');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate Alpha', false)$$), 'updated',
  'admin: the LAST active gate can be switched off by the privileged role');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate Alpha', true)$$), 'updated',
  'admin: and on');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.set_gate_active('Setup Test Community', 'Gate B', true)$$), 'updated',
  'admin: Gate B on');

select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('Setup Test Community', 'none@demo.porta.test')$$),
  'created', 'make_administrator: created');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('Setup Test Community', 'none@demo.porta.test')$$),
  'unchanged', 'make_administrator: a second run is unchanged');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('Setup Test Community', 'NONE@demo.porta.test')$$),
  'unchanged', 'make_administrator: the e-mail is matched case-insensitively');
select is((select m.role || '/' || m.status from public.community_members m join public.communities c on c.id = m.community_id
            where c.name = 'Setup Test Community' and m.user_id = '5eed0003-0000-4000-8000-000000000004'), 'ADMIN/APPROVED',
  'the member is an approved administrator');
select is((select p.active_community_id = c.id from public.profiles p, public.communities c
            where p.id = '5eed0003-0000-4000-8000-000000000004' and c.name = 'Setup Test Community'), true,
  'the administrator''s active community is set (it was empty)');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('Setup Test Community', 'nobody@demo.porta.test')$$),
  'ERR P0001 setup-user-not-found', 'make_administrator: an unknown user is refused');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('No Such Community', 'none@demo.porta.test')$$),
  'ERR P0001 setup-community-not-found', 'make_administrator: an unknown community is refused');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('Setup Test Community', 'resident@demo.porta.test')$$),
  'ERR P0001 setup-member-elsewhere', 'PR201-08: a user who is APPROVED in another community is refused (one active membership, AC-10.7a)');

select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.remove_member('Setup Test Community', 'none@demo.porta.test')$$),
  'updated', 'remove_member: updated');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.remove_member('Setup Test Community', 'none@demo.porta.test')$$),
  'unchanged', 'remove_member: a second run is unchanged');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.remove_member('Setup Test Community', 'resident@demo.porta.test')$$),
  'ERR P0001 setup-member-not-found', 'remove_member: a user who is no member is refused');

select is(pg_temp.as_role('porta_setup', $$select porta_setup.reinstate_member('Setup Test Community', 'none@demo.porta.test')$$),
  'updated', 'PR201-01: reinstate_member is routine: a former ADMINISTRATOR is reinstated by the routine role');
select is((select m.role || '/' || m.status || '/' || (m.decided_at is null)::text || '/' || (m.decided_by is null)::text
             from public.community_members m join public.communities c on c.id = m.community_id
            where c.name = 'Setup Test Community' and m.user_id = '5eed0003-0000-4000-8000-000000000004'), 'RESIDENT/PENDING/true/true',
  'the former administrator is a RESIDENT again and PENDING with no decision: administrator rights return only through make_administrator');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.reinstate_member('Setup Test Community', 'none@demo.porta.test')$$),
  'unchanged', 'reinstate_member: a second run is unchanged (PENDING)');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('Setup Test Community', 'none@demo.porta.test')$$),
  'updated', 'make_administrator: promotes an existing PENDING resident (privileged run only)');
select is((select m.role || '/' || m.status from public.community_members m join public.communities c on c.id = m.community_id
            where c.name = 'Setup Test Community' and m.user_id = '5eed0003-0000-4000-8000-000000000004'), 'ADMIN/APPROVED',
  'and the member is an approved administrator again');

insert into public.community_members (community_id, user_id, role, status, decided_at)
select c.id, '5eed0003-0000-4000-8000-000000000001', 'RESIDENT', 'REMOVED', now()
  from public.communities c where c.name = 'Setup Test Community';
select is(pg_temp.as_role('porta_setup', $$select porta_setup.reinstate_member('Setup Test Community', 'resident@demo.porta.test')$$),
  'ERR P0001 setup-member-elsewhere', 'PR201-V2-01: a removed member who is APPROVED in another community is not reinstated (AC-10.7a)');
select is((select m.status from public.community_members m join public.communities c on c.id = m.community_id
            where c.name = 'Setup Test Community' and m.user_id = '5eed0003-0000-4000-8000-000000000001'), 'REMOVED',
  'the refused reinstatement left the row REMOVED');
update public.community_members set status = 'REMOVED', decided_at = now()
 where user_id = '5eed0003-0000-4000-8000-000000000001' and community_id = '5eed0001-0000-4000-8000-000000000001';
select is(pg_temp.as_role('porta_setup', $$select porta_setup.reinstate_member('Setup Test Community', 'resident@demo.porta.test')$$),
  'updated', 'reinstate_member: once the member has no other active membership, a removed RESIDENT is reinstated by the routine role');
select is((select m.status || '/' || (m.decided_at is null)::text from public.community_members m join public.communities c on c.id = m.community_id
            where c.name = 'Setup Test Community' and m.user_id = '5eed0003-0000-4000-8000-000000000001'), 'PENDING/true',
  'the reinstated resident is PENDING with no decision: gate access is not restored without an administrator''s approval');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.reinstate_member('Setup Test Community', 'resident@demo.porta.test')$$),
  'unchanged', 'reinstate_member: a member who is already PENDING is unchanged');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select c.id, '5eed0003-0000-4000-8000-000000000003', 'RESIDENT', 'REJECTED', now()
  from public.communities c where c.name = 'Setup Test Community';
select is(pg_temp.as_role('porta_setup', $$select porta_setup.reinstate_member('Setup Test Community', 'pending@demo.porta.test')$$),
  'ERR P0001 setup-member-not-removed', 'reinstate_member: only a REMOVED member can be reinstated (a REJECTED one cannot)');

-- 4. Verify functions ---------------------------------------------------------------------------------------------------------
select is(pg_temp.as_role('porta_setup', $$select porta_setup.verify_community('Setup Test Community', 'Asia/Jerusalem')$$), 'true',
  'verify_community: true for the stated state');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.verify_community('Setup Test Community', 'UTC')$$), 'false',
  'verify_community: false for another time zone');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.verify_gate('Setup Test Community', 'Gate Alpha', true)$$), 'true', 'verify_gate: active');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.verify_gate('Setup Test Community', 'Gate Alpha', false)$$), 'false', 'verify_gate: not inactive');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.verify_gate_count('Setup Test Community', true, 2)$$), 'true', 'verify_gate_count: two active gates');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.verify_member('Setup Test Community', 'none@demo.porta.test', 'ADMIN', 'APPROVED')$$), 'true',
  'verify_member: the administrator');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.verify_member('Setup Test Community', 'none@demo.porta.test', 'RESIDENT', 'APPROVED')$$), 'false',
  'verify_member: not a resident');

-- 5. The ledger functions -------------------------------------------------------------------------------------------------------
select matches(pg_temp.as_role('porta_setup', $$select porta_setup.run_finish()::text$$), '"sha256": "9{64}"', 'the behaviour run is finished and recorded');
select is((select count(*)::int from porta_private.setup_runs where sha256 = repeat('9', 64)), 1, 'one ledger row for it');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_call(1, 'create_community', 'created')$$),
  'ERR P0001 setup-run-not-started', 'run_call before run_begin is refused');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_begin('supabase/setup/runs/a.sql', repeat('a', 64), repeat('b', 40), '1')$$),
  'run', 'run_begin: a new file starts a run');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_call(1, 'create_community', 'bogus')$$),
  'ERR P0001 setup-result-invalid', 'run_call: only created, updated or unchanged is recorded');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_call(1, 'add_gate', 'created')$$), 'created', 'run_call: recorded');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_verify(2, 'verify_gate', true)$$), '', 'run_verify: true passes');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_verify(3, 'verify_gate', false)$$),
  'ERR P0001 setup-verify-failed', 'run_verify: false raises, so the run rolls back');
select matches(pg_temp.as_role('porta_setup', $$select porta_setup.run_finish()::text$$), '"sha256": "a{64}"', 'run_finish: returns the summary');
select is((select count(*)::int from porta_private.setup_runs where sha256 = repeat('a', 64)), 1, 'the ledger has one row for the file');
select is((select executed_by || '/' || privileged::text from porta_private.setup_runs where sha256 = repeat('a', 64)), 'porta_setup/false',
  'the ledger names the routine role and not privileged');
select is((select jsonb_array_length(results) from porta_private.setup_runs where sha256 = repeat('a', 64)), 2,
  'the ledger holds the recorded call and verify, with no argument value');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_begin('supabase/setup/runs/a.sql', repeat('a', 64), repeat('b', 40), '2')$$),
  'applied', 'run_begin: a file whose checksum is already applied is a reported no-op');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_begin('x', 'not-a-hash', repeat('b', 40), '3')$$),
  'ERR P0001 setup-argument-invalid', 'run_begin: a malformed checksum is refused');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.run_begin('supabase/setup/runs/b.sql', repeat('c', 64), repeat('b', 40), '4')$$),
  'run', 'the admin role can start a run');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.run_finish()::text$$) ~ 'sha256', true, 'and finish it');
select is((select privileged from porta_private.setup_runs where sha256 = repeat('c', 64)), true,
  'the ledger marks a run by the admin role as privileged');
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_finish()::text$$), 'ERR P0001 setup-run-not-started',
  'run_finish without a started run is refused');

select * from finish();

rollback;
