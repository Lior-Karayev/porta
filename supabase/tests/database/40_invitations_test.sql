-- P-F03.2 #94: invitations, create_invitation() and link_for()
-- (migrations 20261228100000_p_f03_invitations.sql and 20261228110000_p_f03_invitations_rpc_only.sql; PRD P-F03.2
-- section 9).
--
-- Covers AC-05.5 (one after the other; two sessions at once come with the create RPC, #86), AC-05.6, AC-05.7,
-- AC-05.15 to AC-05.19, AC-05.24 and AC-05.25, and check O-8 on the local stack. Fixed UUIDs, no real
-- data, everything rolls back. No test prints a token: comparisons are done with ok(), not with is().
begin;

create extension if not exists pgtap with schema extensions;

select plan(51);

-- Helpers ----------------------------------------------------------------------------------------------
create function pg_temp.as_user(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims',
    case when p_user is null then '' else json_build_object('sub', p_user, 'role', 'authenticated')::text end, true);
$$;
-- The answer of link_for() for a caller: 'LINK', 'EMPTY' or the failure code. Never the token.
create function pg_temp.answer(p_user uuid, p_permission uuid) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user);
  return case when public.link_for(p_permission) is null then 'EMPTY' else 'LINK' end;
exception when others then
  return sqlstate || ' ' || sqlerrm;
end;
$$;
create function pg_temp.token(p_user uuid, p_permission uuid) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user);
  return public.link_for(p_permission);
end;
$$;
-- The one place that knows the columns of P-F02's table.
create function pg_temp.add_permission(p_id uuid, p_owner uuid, p_community uuid) returns void language sql as $$
  insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                  max_openings, created_notify_on_entry, create_request_id)
  values (p_id, p_owner, p_community, '00000000-0000-4000-8000-0000000040d0', 'Test Guest', 'ONE_TIME',
          '2026-12-28 10:00:00+00', '2026-12-28 12:00:00+00', 1, true, replace(p_id::text, '-', ''));
$$;

-- Fixtures ---------------------------------------------------------------------------------------------
-- 01 owner, 02 other resident, 03 admin, 04 pending, 05 rejected, 06 removed, 07 no membership row.
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select ('00000000-0000-4000-8000-0000000040' || lpad(n::text, 2, '0'))::uuid,
       'authenticated', 'authenticated', 'invitation' || n || '@example.test',
       jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 7) n;
insert into public.communities (id, name, time_zone, join_code) values
  ('00000000-0000-4000-8000-0000000040a0', 'Community A', 'Asia/Jerusalem', 'INVITETESTA'),
  ('00000000-0000-4000-8000-0000000040b0', 'Community B', 'UTC',            'INVITETESTB');
insert into public.gates (id, community_id, name) values
  ('00000000-0000-4000-8000-0000000040d0', '00000000-0000-4000-8000-0000000040a0', 'North');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select '00000000-0000-4000-8000-0000000040a0', ('00000000-0000-4000-8000-0000000040' || u)::uuid, r, s,
       case when s = 'PENDING' then null else now() end
  from (values ('01', 'RESIDENT', 'APPROVED'), ('02', 'RESIDENT', 'APPROVED'), ('03', 'ADMIN', 'APPROVED'),
               ('04', 'RESIDENT', 'PENDING'), ('05', 'RESIDENT', 'REJECTED'), ('06', 'RESIDENT', 'REMOVED')) v(u, r, s);
update public.profiles set active_community_id = '00000000-0000-4000-8000-0000000040a0'
 where id::text like '00000000-0000-4000-8000-00000000400%' and id <> '00000000-0000-4000-8000-000000004007';

-- c1 belongs to the owner; c4 to c7 to callers without an approved membership; c8 is never created.
select pg_temp.add_permission(('00000000-0000-4000-8000-0000000040c' || n)::uuid,
                              ('00000000-0000-4000-8000-00000000400' || n)::uuid,
                              '00000000-0000-4000-8000-0000000040a0')
  from (values (1), (2), (4), (5), (6), (7)) v(n);

-- Structure and privileges (AC-05.17) --------------------------------------------------------------------
select has_table('public', 'invitations', 'public.invitations exists');
select ok((select relrowsecurity from pg_class where oid = 'public.invitations'::regclass), 'RLS is on');
select table_privs_are('public', 'invitations', 'anon', array[]::text[], 'anon: no privilege on invitations');
select table_privs_are('public', 'invitations', 'authenticated', array[]::text[], 'authenticated: no privilege on invitations');
select table_privs_are('public', 'invitations', 'service_role', array[]::text[], 'service_role: no privilege on invitations');
-- table_privs_are does not know MAINTAIN and does not look at columns, so the stored grants are read too.
select is_empty(
  $$select a.privilege_type, case a.grantee when 0 then 'public' else a.grantee::regrole::text end
      from (select relacl as acl from pg_class where oid = 'public.invitations'::regclass
            union all
            select attacl from pg_attribute where attrelid = 'public.invitations'::regclass) g
      cross join lateral aclexplode(g.acl) a
     where a.grantee in (0, 'anon'::regrole, 'authenticated'::regrole, 'service_role'::regrole)$$,
  'no grant of any kind, on the table or on a column, for an API role or for everybody');
select is_definer('public', 'link_for', array['uuid'], 'link_for(uuid) is SECURITY DEFINER');
select function_privs_are('public', 'link_for', array['uuid'], 'authenticated', array['EXECUTE'], 'authenticated can execute link_for(uuid)');
select function_privs_are('public', 'link_for', array['uuid'], 'anon', array[]::text[], 'anon cannot execute link_for(uuid)');
select function_privs_are('public', 'link_for', array['uuid'], 'service_role', array[]::text[], 'service_role cannot execute link_for(uuid)');
select function_privs_are('porta_private', 'create_invitation', array['uuid'], 'authenticated', array[]::text[], 'authenticated cannot execute create_invitation(uuid)');
select function_privs_are('porta_private', 'create_invitation', array['uuid'], 'anon', array[]::text[], 'anon cannot execute create_invitation(uuid)');
select function_privs_are('porta_private', 'create_invitation', array['uuid'], 'service_role', array[]::text[], 'service_role cannot execute create_invitation(uuid)');
select is((select confdeltype::text from pg_constraint
            where conrelid = 'public.invitations'::regclass and contype = 'f'), 'a',
  'the foreign key to permissions has no cascade');

-- create_invitation() (AC-05.5, AC-05.6) -------------------------------------------------------------------
create temporary table before_create on commit drop as select count(*) as secrets from vault.secrets;
select lives_ok($$select porta_private.create_invitation('00000000-0000-4000-8000-0000000040c1')$$, 'an invitation is created');
create temporary table first_create on commit drop as
  select id, token_digest, secret_id from public.invitations where permission_id = '00000000-0000-4000-8000-0000000040c1';
select lives_ok($$select porta_private.create_invitation('00000000-0000-4000-8000-0000000040c1')$$, 'creating it again is not an error');
select results_eq(
  $$select id, token_digest, secret_id from public.invitations where permission_id = '00000000-0000-4000-8000-0000000040c1'$$,
  $$select id, token_digest, secret_id from first_create$$, 'creating it again changes nothing (AC-05.5)');
select is((select count(*) from vault.secrets) - (select secrets from before_create), 1::bigint,
  'two calls made exactly one Vault secret (AC-05.5)');
select is((select name from vault.secrets where id = (select secret_id from first_create)),
  (select 'invitation:' || id from first_create), 'the secret is named after the invitation');
select throws_ok($$select porta_private.create_invitation('00000000-0000-4000-8000-0000000040c8')$$, '23503', null,
  'a permission that does not exist gets no invitation');

select ok(pg_temp.token('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1') ~ '^[A-Za-z0-9_-]{43}$',
  'the owner reads a token in the D-64 format');
select ok(
  porta_private.invitation_token_digest(
    pg_temp.token('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1'))
  = (select token_digest from first_create), 'the stored digest is the digest of that token (D-64)');
select ok(
  (select position(pg_temp.token('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1') in i::text) = 0
     from public.invitations i where permission_id = '00000000-0000-4000-8000-0000000040c1'),
  'the row does not contain the token (AC-05.6)');
select ok(
  (select position(pg_temp.token('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1') in s::text) = 0
     from vault.secrets s where id = (select secret_id from first_create)),
  'Vault stores the token encrypted (D-65, O-8)');
select is((select count(distinct t) from (select porta_private.invitation_token_generate() t from generate_series(1, 10000)) g
            where t ~ '^[A-Za-z0-9_-]{43}$'), 10000::bigint, '10,000 tokens are unique and well formed (AC-05.6)');

-- link_for(): every caller (AC-05.7, AC-05.15, AC-05.16) -----------------------------------------------------
select porta_private.create_invitation(('00000000-0000-4000-8000-0000000040c' || n)::uuid) from (values (2), (4), (5), (6), (7)) v(n);
select is(pg_temp.answer('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1'), 'LINK', 'the owner gets the link');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004002', '00000000-0000-4000-8000-0000000040c1'), 'P0001 invitation-not-owner', 'another resident is refused');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004003', '00000000-0000-4000-8000-0000000040c1'), 'P0001 invitation-not-owner', 'an administrator who does not own it is refused');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004002', '00000000-0000-4000-8000-0000000040c8'), 'P0001 invitation-not-owner', 'an unknown permission gives the same answer (AC-05.15)');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004001', null), 'P0001 invitation-not-owner', 'null gives the same answer');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004004', '00000000-0000-4000-8000-0000000040c4'), 'P0001 permission-not-allowed', 'a pending owner is refused');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004005', '00000000-0000-4000-8000-0000000040c5'), 'P0001 permission-not-allowed', 'a rejected owner is refused');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004006', '00000000-0000-4000-8000-0000000040c6'), 'P0001 permission-not-allowed', 'a removed owner is refused');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004007', '00000000-0000-4000-8000-0000000040c7'), 'P0001 permission-not-allowed', 'an owner with no membership row is refused (CONTRACTS 14.8)');
select is(pg_temp.answer(null, '00000000-0000-4000-8000-0000000040c1'), 'P0001 permission-not-allowed', 'no signed-in user is refused');

-- The permission is suspended or cancelled (AC-05.19, Q-F032-2) -------------------------------------------------
update public.permissions set stored_status = 'SUSPENDED' where id = '00000000-0000-4000-8000-0000000040c1';
select is(pg_temp.answer('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1'), 'LINK', 'the owner of a suspended permission still reads its link');
update public.permissions set stored_status = 'CANCELLED' where id = '00000000-0000-4000-8000-0000000040c1';
select results_eq(
  $$select id, token_digest, secret_id from public.invitations where permission_id = '00000000-0000-4000-8000-0000000040c1'$$,
  $$select id, token_digest, secret_id from first_create$$, 'a cancel leaves the invitation and its digest unchanged (AC-05.19)');
select is(pg_temp.answer('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1'), 'LINK', 'link_for() does not look at the status (Q-F032-2)');
update public.permissions set stored_status = 'ACTIVE' where id = '00000000-0000-4000-8000-0000000040c1';

-- The owner moves to another community (AC-05.24) -------------------------------------------------------------
insert into public.community_members (community_id, user_id, role, status, decided_at)
values ('00000000-0000-4000-8000-0000000040b0', '00000000-0000-4000-8000-000000004001', 'RESIDENT', 'APPROVED', now());
update public.profiles set active_community_id = '00000000-0000-4000-8000-0000000040b0' where id = '00000000-0000-4000-8000-000000004001';
select is(pg_temp.answer('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1'), 'P0001 invitation-not-owner',
  'a permission of the earlier community is refused (AC-05.24)');
update public.profiles set active_community_id = '00000000-0000-4000-8000-0000000040a0' where id = '00000000-0000-4000-8000-000000004001';

-- As the real client roles (AC-05.16, AC-05.17) ------------------------------------------------------------------
select pg_temp.as_user('00000000-0000-4000-8000-000000004001');
set local role authenticated;
select ok(public.link_for('00000000-0000-4000-8000-0000000040c1') is not null, 'authenticated: the owner calls link_for() (O-8)');
select throws_ok('select * from public.invitations', '42501', null, 'authenticated cannot read invitations');
select throws_ok($$insert into public.invitations (permission_id, token_digest) values ('00000000-0000-4000-8000-0000000040c1', repeat('a', 64))$$,
  '42501', null, 'authenticated cannot insert an invitation');
select throws_ok($$select porta_private.create_invitation('00000000-0000-4000-8000-0000000040c1')$$, '42501', null,
  'authenticated cannot call create_invitation()');
select throws_ok('select * from vault.decrypted_secrets', '42501', null, 'authenticated cannot read Vault (O-8)');
set local role anon;
select throws_ok($$select public.link_for('00000000-0000-4000-8000-0000000040c1')$$, '42501', null, 'anon cannot call link_for()');
select throws_ok('select * from vault.decrypted_secrets', '42501', null, 'anon cannot read Vault (O-8)');
set local role service_role;
select throws_ok('select * from public.invitations', '42501', null, 'service_role cannot read invitations');
reset role;

-- The secret was removed by an account deletion (AC-05.25, Q-F032-3) ------------------------------------------------
delete from vault.secrets where id = (select secret_id from first_create);
select is(pg_temp.answer('00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040c1'), 'EMPTY', 'a removed secret gives an empty answer');
select is((select count(*) from public.invitations where permission_id = '00000000-0000-4000-8000-0000000040c1'), 1::bigint, 'the invitation row stays');

-- Creating fails: nothing remains (AC-05.18) --------------------------------------------------------------------------
-- The Vault error is a real one: secret names are unique, so a trigger that gives the next invitation an id
-- whose secret name is taken makes vault.create_secret() fail after the row was inserted.
select vault.create_secret('not a token', 'invitation:' || id) from first_create;
create temporary table before_fault on commit drop as select count(*) as secrets from vault.secrets;
delete from public.invitations where permission_id = '00000000-0000-4000-8000-0000000040c1';
create function pg_temp.fixed_id() returns trigger language plpgsql as $$
begin
  new.id := (select id from first_create);
  return new;
end;
$$;
create trigger fixed_id before insert on public.invitations for each row execute function pg_temp.fixed_id();
select throws_ok($$
  do $do$ begin
    perform pg_temp.add_permission('00000000-0000-4000-8000-0000000040c9', '00000000-0000-4000-8000-000000004001', '00000000-0000-4000-8000-0000000040a0');
    perform porta_private.create_invitation('00000000-0000-4000-8000-0000000040c9');
  end $do$ $$, '23505', null, 'a Vault error stops the create');
select ok(
  not exists (select 1 from public.permissions where id = '00000000-0000-4000-8000-0000000040c9')
  and not exists (select 1 from public.invitations where permission_id = '00000000-0000-4000-8000-0000000040c9')
  and (select count(*) from vault.secrets) = (select secrets from before_fault),
  'no permission, no invitation and no secret remain (AC-05.18)');

select * from finish();
rollback;
