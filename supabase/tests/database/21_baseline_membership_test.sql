-- INF.1 #75: behaviour tests for the shared schema and the membership helpers
-- (migration 20261221034247_baseline_shared_schema.sql; proposal sections 2 and 10; SETUP_DECISIONS section 5).
--
-- Covers: the membership regression matrix (every caller state for require_approved_member(),
-- require_admin(), get_community_context(), list_active_gates()), current_member() and get_my_session()
-- rows, the sign-up trigger (SB-19), table constraints, the active-community pointer, the time-zone
-- trigger, normalise_request_key() (SB-20 B-prime), and RLS deny-by-default when a grant is added by
-- mistake. Fixtures use fixed UUIDs and no real data; everything rolls back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(94);

-- Helpers (pg_temp, gone at rollback) ----------------------------------------------------------------
-- Set the caller the way PostgREST does (request.jwt.claims; auth.uid() reads it).
create function pg_temp.as_user(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims',
    case when p_user is null then '' else json_build_object('sub', p_user, 'role', 'authenticated')::text end, true);
$$;
-- Run one statement as a caller; return 'OK' or the exception message (the failure code).
create function pg_temp.err_as(p_user uuid, p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user);
  execute p_sql;
  return 'OK';
exception when others then
  return sqlerrm;
end;
$$;

-- Fixtures -------------------------------------------------------------------------------------------
-- Users. Rows for pending, rejected and removed callers carry role ADMIN on purpose: a require_admin()
-- that checked the role and ignored the status would then wrongly pass (SETUP_DECISIONS section 5).
-- 00000000-0000-4000-8000-0000000000NN: 01 none, 02 pending, 03 rejected, 04 removed, 05 resident,
-- 06 admin, 07 approved without pointer, 08 multi (APPROVED in A, PENDING in B, pointer on A).
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select ('00000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       'authenticated', 'authenticated', 'user' || n || '@example.test',
       jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 8) n;

select is((select count(*)::int from public.profiles where id::text like '00000000-0000-4000-8000-0000000000%'), 8,
  'the sign-up trigger created one profile per fixture auth user (the demo seed may also be present)');

insert into public.communities (id, name, time_zone, join_code) values
  ('00000000-0000-4000-8000-00000000c0a1', 'Community A', 'Asia/Jerusalem', 'AAAAAAAAAA'),
  ('00000000-0000-4000-8000-00000000c0b1', 'Community B', 'UTC',            'BBBBBBBBBB');
insert into public.gates (id, community_id, name, is_active) values
  ('00000000-0000-4000-8000-00000000a001', '00000000-0000-4000-8000-00000000c0a1', 'Main gate', true),
  ('00000000-0000-4000-8000-00000000a002', '00000000-0000-4000-8000-00000000c0a1', 'back gate', true),
  ('00000000-0000-4000-8000-00000000a003', '00000000-0000-4000-8000-00000000c0a1', 'Old gate',  false),
  ('00000000-0000-4000-8000-00000000b001', '00000000-0000-4000-8000-00000000c0b1', 'Side gate', true);

insert into public.community_members (community_id, user_id, role, status, decided_by, decided_at) values
  ('00000000-0000-4000-8000-00000000c0a1', '00000000-0000-4000-8000-000000000002', 'ADMIN',    'PENDING',  null, null),
  ('00000000-0000-4000-8000-00000000c0a1', '00000000-0000-4000-8000-000000000003', 'ADMIN',    'REJECTED', '00000000-0000-4000-8000-000000000006', now()),
  ('00000000-0000-4000-8000-00000000c0a1', '00000000-0000-4000-8000-000000000004', 'ADMIN',    'REMOVED',  null, now()),
  ('00000000-0000-4000-8000-00000000c0a1', '00000000-0000-4000-8000-000000000005', 'RESIDENT', 'APPROVED', '00000000-0000-4000-8000-000000000006', now()),
  ('00000000-0000-4000-8000-00000000c0a1', '00000000-0000-4000-8000-000000000006', 'ADMIN',    'APPROVED', null, now()),
  ('00000000-0000-4000-8000-00000000c0a1', '00000000-0000-4000-8000-000000000007', 'ADMIN',    'APPROVED', null, now()),
  ('00000000-0000-4000-8000-00000000c0a1', '00000000-0000-4000-8000-000000000008', 'RESIDENT', 'APPROVED', '00000000-0000-4000-8000-000000000006', now()),
  ('00000000-0000-4000-8000-00000000c0b1', '00000000-0000-4000-8000-000000000008', 'RESIDENT', 'PENDING',  null, null);
-- Pointers (SB-17). User 07 stays without one; user 01 has no membership at all.
update public.profiles set active_community_id = '00000000-0000-4000-8000-00000000c0a1'
 where id in ('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003',
              '00000000-0000-4000-8000-000000000004', '00000000-0000-4000-8000-000000000005',
              '00000000-0000-4000-8000-000000000006', '00000000-0000-4000-8000-000000000008');

-- current_member(): zero rows for no membership, the row with its status otherwise, never raises ------
select pg_temp.as_user('00000000-0000-4000-8000-000000000001');
select is((select count(*)::int from porta_private.current_member()), 0, 'current_member(): no membership gives zero rows');
select pg_temp.as_user('00000000-0000-4000-8000-000000000007');
select is((select count(*)::int from porta_private.current_member()), 0, 'current_member(): an approved row without a pointer gives zero rows (the pointer decides)');
select pg_temp.as_user(null);
select is((select count(*)::int from porta_private.current_member()), 0, 'current_member(): no signed-in user gives zero rows, no error');
select pg_temp.as_user('00000000-0000-4000-8000-000000000002');
select is((select membership_status from porta_private.current_member()), 'PENDING', 'current_member(): PENDING row returned with its status');
select pg_temp.as_user('00000000-0000-4000-8000-000000000003');
select is((select membership_status from porta_private.current_member()), 'REJECTED', 'current_member(): REJECTED row returned with its status');
select pg_temp.as_user('00000000-0000-4000-8000-000000000004');
select is((select membership_status from porta_private.current_member()), 'REMOVED', 'current_member(): REMOVED row returned with its status');
select pg_temp.as_user('00000000-0000-4000-8000-000000000008');
select results_eq(
  $$select user_id, community_id, role, membership_status from porta_private.current_member()$$,
  $$values ('00000000-0000-4000-8000-000000000008'::uuid, '00000000-0000-4000-8000-00000000c0a1'::uuid, 'RESIDENT', 'APPROVED')$$,
  'current_member(): a user with two memberships gets the one the pointer names (A, not the pending B)');

-- Membership regression matrix (one row per caller state per protected family) ----------------------
-- require_approved_member() family
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000001', 'select porta_private.require_approved_member()'), 'permission-not-allowed', 'require_approved_member: no membership is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000002', 'select porta_private.require_approved_member()'), 'permission-not-allowed', 'require_approved_member: PENDING is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000003', 'select porta_private.require_approved_member()'), 'permission-not-allowed', 'require_approved_member: REJECTED is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000004', 'select porta_private.require_approved_member()'), 'permission-not-allowed', 'require_approved_member: REMOVED is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000007', 'select porta_private.require_approved_member()'), 'permission-not-allowed', 'require_approved_member: approved but no active pointer is refused');
select is(pg_temp.err_as(null, 'select porta_private.require_approved_member()'), 'permission-not-allowed', 'require_approved_member: no signed-in user is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000005', 'select porta_private.require_approved_member()'), 'OK', 'require_approved_member: approved RESIDENT passes');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000006', 'select porta_private.require_approved_member()'), 'OK', 'require_approved_member: approved ADMIN passes');
select pg_temp.as_user('00000000-0000-4000-8000-000000000005');
select results_eq(
  $$select user_id, community_id, role, membership_status from porta_private.require_approved_member()$$,
  $$values ('00000000-0000-4000-8000-000000000005'::uuid, '00000000-0000-4000-8000-00000000c0a1'::uuid, 'RESIDENT', 'APPROVED')$$,
  'require_approved_member: returns (user_id, community_id, role, membership_status) of the caller');

-- require_admin() family (callers pending, rejected and removed have role ADMIN)
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000001', 'select porta_private.require_admin()'), 'permission-not-allowed', 'require_admin: no membership is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000002', 'select porta_private.require_admin()'), 'permission-not-allowed', 'require_admin: PENDING admin row is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000003', 'select porta_private.require_admin()'), 'permission-not-allowed', 'require_admin: REJECTED admin row is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000004', 'select porta_private.require_admin()'), 'permission-not-allowed', 'require_admin: REMOVED admin row is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000007', 'select porta_private.require_admin()'), 'permission-not-allowed', 'require_admin: approved admin without a pointer is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000005', 'select porta_private.require_admin()'), 'permission-not-allowed', 'require_admin: approved RESIDENT is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000006', 'select porta_private.require_admin()'), 'OK', 'require_admin: approved ADMIN passes');

-- get_community_context() family
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000001', 'select * from public.get_community_context()'), 'permission-not-allowed', 'get_community_context: no membership is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000002', 'select * from public.get_community_context()'), 'permission-not-allowed', 'get_community_context: PENDING is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000003', 'select * from public.get_community_context()'), 'permission-not-allowed', 'get_community_context: REJECTED is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000004', 'select * from public.get_community_context()'), 'permission-not-allowed', 'get_community_context: REMOVED is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000005', 'select * from public.get_community_context()'), 'OK', 'get_community_context: approved RESIDENT passes');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000006', 'select * from public.get_community_context()'), 'OK', 'get_community_context: approved ADMIN passes');

-- list_active_gates() family
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000001', 'select * from public.list_active_gates()'), 'permission-not-allowed', 'list_active_gates: no membership is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000002', 'select * from public.list_active_gates()'), 'permission-not-allowed', 'list_active_gates: PENDING is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000003', 'select * from public.list_active_gates()'), 'permission-not-allowed', 'list_active_gates: REJECTED is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000004', 'select * from public.list_active_gates()'), 'permission-not-allowed', 'list_active_gates: REMOVED is refused');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000005', 'select * from public.list_active_gates()'), 'OK', 'list_active_gates: approved RESIDENT passes');
select is(pg_temp.err_as('00000000-0000-4000-8000-000000000006', 'select * from public.list_active_gates()'), 'OK', 'list_active_gates: approved ADMIN passes');

-- Shared RPC results --------------------------------------------------------------------------------
select pg_temp.as_user('00000000-0000-4000-8000-000000000005');
select results_eq(
  $$select id, name, time_zone from public.get_community_context()$$,
  $$values ('00000000-0000-4000-8000-00000000c0a1'::uuid, 'Community A', 'Asia/Jerusalem')$$,
  'get_community_context: the caller''s own community (id, name, time_zone)');
select ok(not (select to_jsonb(c) ? 'join_code' from public.get_community_context() c), 'get_community_context never returns join_code');
select results_eq(
  $$select name from public.list_active_gates()$$,
  $$values ('back gate'), ('Main gate')$$,
  'list_active_gates: only active gates of the caller''s community, sorted by name (case-insensitive), none of B and not the inactive one');
select results_eq(
  $$select community_id from public.list_active_gates() group by community_id$$,
  $$values ('00000000-0000-4000-8000-00000000c0a1'::uuid)$$,
  'list_active_gates: every row carries the caller''s community id');

-- get_my_session(): never raises for membership state ------------------------------------------------
select pg_temp.as_user('00000000-0000-4000-8000-000000000001');
select results_eq(
  $$select user_id, full_name, community_id, role, membership_status from public.get_my_session()$$,
  $$values ('00000000-0000-4000-8000-000000000001'::uuid, 'Test User 1', null::uuid, null::text, 'NONE')$$,
  'get_my_session: no membership gives NONE with null community and role');
select pg_temp.as_user('00000000-0000-4000-8000-000000000002');
select results_eq(
  $$select community_id, role, membership_status from public.get_my_session()$$,
  $$values ('00000000-0000-4000-8000-00000000c0a1'::uuid, 'ADMIN', 'PENDING')$$,
  'get_my_session: PENDING is returned with its status, not raised');
select pg_temp.as_user('00000000-0000-4000-8000-000000000003');
select is((select membership_status from public.get_my_session()), 'REJECTED', 'get_my_session: REJECTED is returned, not raised');
select pg_temp.as_user('00000000-0000-4000-8000-000000000004');
select is((select membership_status from public.get_my_session()), 'REMOVED', 'get_my_session: REMOVED is returned, not raised');
select pg_temp.as_user('00000000-0000-4000-8000-000000000006');
select results_eq(
  $$select community_id, role, membership_status from public.get_my_session()$$,
  $$values ('00000000-0000-4000-8000-00000000c0a1'::uuid, 'ADMIN', 'APPROVED')$$,
  'get_my_session: approved ADMIN');
select pg_temp.as_user('00000000-0000-4000-8000-000000000007');
select is((select membership_status from public.get_my_session()), 'NONE', 'get_my_session: approved row without a pointer reads as NONE');
select pg_temp.as_user(null);
select is((select count(*)::int from public.get_my_session()), 0, 'get_my_session: no signed-in user gives zero rows, no error');
select pg_temp.as_user('00000000-0000-4000-8000-000000000008');
select is((select membership_status from public.get_my_session()), 'APPROVED', 'get_my_session: two memberships, the pointer picks the approved A');

-- Sign-up trigger (SB-19) ---------------------------------------------------------------------------
insert into auth.users (id, aud, role, email, raw_user_meta_data)
values ('00000000-0000-4000-8000-0000000000f1', 'authenticated', 'authenticated', 'crafted@example.test',
        jsonb_build_object('full_name', '  Crafted Name  ', 'role', 'ADMIN',
                           'community_id', '00000000-0000-4000-8000-00000000c0a1',
                           'active_community_id', '00000000-0000-4000-8000-00000000c0a1',
                           'membership_status', 'APPROVED'));
select results_eq(
  $$select full_name, active_community_id from public.profiles where id = '00000000-0000-4000-8000-0000000000f1'$$,
  $$values ('Crafted Name', null::uuid)$$,
  'sign-up trigger: trims the name and ignores every other metadata value (SB-19)');
select is((select count(*)::int from public.community_members where user_id = '00000000-0000-4000-8000-0000000000f1'),
  0, 'sign-up trigger: crafted metadata creates no membership');
select throws_ok(
  $$insert into auth.users (id, aud, role, email, raw_user_meta_data)
    values ('00000000-0000-4000-8000-0000000000f2', 'authenticated', 'authenticated', 'noname@example.test', '{}'::jsonb)$$,
  '23502', null, 'sign-up trigger: a missing full_name makes sign-up fail (backstop)');
select throws_ok(
  $$insert into auth.users (id, aud, role, email, raw_user_meta_data)
    values ('00000000-0000-4000-8000-0000000000f3', 'authenticated', 'authenticated', 'blank@example.test', '{"full_name":"   "}'::jsonb)$$,
  '23514', null, 'sign-up trigger: a whitespace-only name makes sign-up fail (backstop)');
select throws_ok(
  $$insert into auth.users (id, aud, role, email, raw_user_meta_data)
    values ('00000000-0000-4000-8000-0000000000f5', 'authenticated', 'authenticated', 'long@example.test',
            jsonb_build_object('full_name', repeat('x', 81)))$$,
  '23514', null, 'sign-up trigger: an 81-character name makes sign-up fail (backstop)');
select lives_ok(
  $$insert into auth.users (id, aud, role, email, raw_user_meta_data)
    values ('00000000-0000-4000-8000-0000000000f6', 'authenticated', 'authenticated', 'one@example.test', '{"full_name":"A"}'::jsonb),
           ('00000000-0000-4000-8000-0000000000f7', 'authenticated', 'authenticated', 'eighty@example.test',
            jsonb_build_object('full_name', repeat('x', 80)))$$,
  'sign-up trigger: 1 and 80 characters are accepted, the same bounds as the app form (C7)');
select throws_ok(
  $$insert into public.profiles (id, full_name) values ('00000000-0000-4000-8000-0000000000f4', 'Orphan')$$,
  '23503', null, 'profiles: a row without an auth user is refused (foreign key)');

-- Table constraints ---------------------------------------------------------------------------------
select throws_ok(
  $$insert into public.communities (name, time_zone, join_code) values ('Bad Zone', 'Mars/Olympus', 'CCCCCCCCCC')$$,
  'P0001', 'invalid-time-zone', 'communities: an unknown IANA time zone raises invalid-time-zone');
select throws_ok(
  $$update public.communities set time_zone = 'Not/AZone' where id = '00000000-0000-4000-8000-00000000c0a1'$$,
  'P0001', 'invalid-time-zone', 'communities: updating to an unknown time zone raises invalid-time-zone');
select throws_ok(
  $$insert into public.communities (name, time_zone, join_code) values (' Padded ', 'UTC', 'DDDDDDDDDD')$$,
  '23514', null, 'communities: a name with surrounding spaces is refused');
select throws_ok(
  $$insert into public.communities (name, time_zone, join_code) values ('Short Code', 'UTC', 'ABC123')$$,
  '23514', null, 'communities: a 6-character join code is refused (10 to 12 characters)');
select throws_ok(
  $$insert into public.communities (name, time_zone, join_code) values ('Lower Code', 'UTC', 'abcdefghij')$$,
  '23514', null, 'communities: a lowercase join code is refused');
select throws_ok(
  $$insert into public.communities (name, time_zone, join_code) values ('Dup', 'UTC', 'AAAAAAAAAA')$$,
  '23505', null, 'communities: join codes are unique');
select throws_ok(
  $$insert into public.gates (community_id, name) values ('00000000-0000-4000-8000-00000000c0a1', 'MAIN GATE')$$,
  '23505', null, 'gates: names are unique per community, case-insensitive');
select lives_ok(
  $$insert into public.gates (community_id, name) values ('00000000-0000-4000-8000-00000000c0b1', 'Main gate')$$,
  'gates: the same name is allowed in another community');
select throws_ok(
  $$insert into public.gates (community_id, name) values ('00000000-0000-4000-8000-00000000c0a1', ' padded ')$$,
  '23514', null, 'gates: a name with surrounding spaces is refused');
select throws_ok(
  $$insert into public.community_members (community_id, user_id, status) values ('00000000-0000-4000-8000-00000000c0b1', '00000000-0000-4000-8000-000000000001', 'APPROVED')$$,
  '23514', null, 'community_members: a non-PENDING row without decided_at is refused');
select throws_ok(
  $$insert into public.community_members (community_id, user_id, decided_by) values ('00000000-0000-4000-8000-00000000c0b1', '00000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000006')$$,
  '23514', null, 'community_members: a PENDING row with decided_by is refused');
select throws_ok(
  $$insert into public.community_members (community_id, user_id, role) values ('00000000-0000-4000-8000-00000000c0b1', '00000000-0000-4000-8000-000000000001', 'OWNER')$$,
  '23514', null, 'community_members: an unknown role is refused');
select throws_ok(
  $$insert into public.community_members (community_id, user_id, status) values ('00000000-0000-4000-8000-00000000c0a1', '00000000-0000-4000-8000-000000000005', 'PENDING')$$,
  '23505', null, 'community_members: one row per (community, user)');

-- Active-community pointer (SB-17) -------------------------------------------------------------------
select throws_ok(
  $$update public.profiles set active_community_id = '00000000-0000-4000-8000-00000000c0b1' where id = '00000000-0000-4000-8000-000000000005'$$,
  '23503', null, 'profiles: the pointer must be one of the user''s own memberships (composite foreign key)');
select lives_ok(
  $$update public.profiles set active_community_id = '00000000-0000-4000-8000-00000000c0b1' where id = '00000000-0000-4000-8000-000000000008'$$,
  'profiles: the pointer may move to another membership of the same user');
delete from public.community_members
 where community_id = '00000000-0000-4000-8000-00000000c0b1' and user_id = '00000000-0000-4000-8000-000000000008';
select is((select active_community_id from public.profiles where id = '00000000-0000-4000-8000-000000000008'), null::uuid,
  'deleting the membership the pointer names sets only the pointer to null (on delete set null column list)');
select is((select count(*)::int from public.profiles where id = '00000000-0000-4000-8000-000000000008'), 1,
  'deleting a membership keeps the profile');
delete from public.profiles where id = '00000000-0000-4000-8000-000000000006';
select is((select decided_by from public.community_members where user_id = '00000000-0000-4000-8000-000000000005'), null::uuid,
  'deleting an administrator''s profile clears decided_by on the members they approved');
select is((select count(*)::int from public.community_members where user_id = '00000000-0000-4000-8000-000000000005'), 1,
  'deleting an administrator''s profile keeps the approved members');
select throws_ok(
  $$delete from public.communities where id = '00000000-0000-4000-8000-00000000c0a1'$$,
  '23503', null, 'communities: deleting a community with members or gates is restricted');

-- normalise_request_key (SB-20 B-prime) -------------------------------------------------------------
select is(porta_private.normalise_request_key('0123456789abcdef0123456789abcdef'), '0123456789abcdef0123456789abcdef', 'normalise_request_key: 32 lowercase hex is unchanged');
select is(porta_private.normalise_request_key('0123456789ABCDEF0123456789ABCDEF'), '0123456789abcdef0123456789abcdef', 'normalise_request_key: uppercase hex is lowercased');
select is(porta_private.normalise_request_key('01234567-89AB-4DEF-8123-456789abcdef'), '0123456789ab4def8123456789abcdef', 'normalise_request_key: a hyphenated UUID loses its hyphens and is lowercased');
select is(pg_temp.err_as(null, $$select porta_private.normalise_request_key('0123456789abcdef0123456789abcde')$$), 'invalid-request-key', 'normalise_request_key: 31 characters are rejected');
select is(pg_temp.err_as(null, $$select porta_private.normalise_request_key('0123456789abcdef0123456789abcdeg')$$), 'invalid-request-key', 'normalise_request_key: a non-hex character is rejected');
select is(pg_temp.err_as(null, $$select porta_private.normalise_request_key('0123-456789abcdef0123456789abcdef')$$), 'invalid-request-key', 'normalise_request_key: hyphens in any other position are rejected');
select is(pg_temp.err_as(null, $$select porta_private.normalise_request_key(null)$$), 'invalid-request-key', 'normalise_request_key: NULL raises invalid-request-key, never a NOT NULL violation');
select throws_ok($$select porta_private.normalise_request_key('x')$$, 'P0001', 'invalid-request-key', 'normalise_request_key: the error code is P0001');

-- The real client path: the RPCs called as the `authenticated` role (EXECUTE grant, then the definer chain
-- into porta_private). Claims are set directly because pg_temp helpers are not callable by this role.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000005","role":"authenticated"}', true);
select results_eq(
  $$select membership_status, role, community_id from public.get_my_session()$$,
  $$values ('APPROVED', 'RESIDENT', '00000000-0000-4000-8000-00000000c0a1'::uuid)$$,
  'as authenticated: get_my_session() works for an approved resident');
select results_eq(
  $$select id, name, time_zone from public.get_community_context()$$,
  $$values ('00000000-0000-4000-8000-00000000c0a1'::uuid, 'Community A', 'Asia/Jerusalem')$$,
  'as authenticated: get_community_context() works for an approved resident');
select results_eq(
  $$select name from public.list_active_gates()$$,
  $$values ('back gate'), ('Main gate')$$,
  'as authenticated: list_active_gates() works for an approved resident');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
select throws_ok($$select * from public.get_community_context()$$, 'P0001', 'permission-not-allowed',
  'as authenticated: get_community_context() refuses a PENDING caller');
select throws_ok($$select * from public.list_active_gates()$$, 'P0001', 'permission-not-allowed',
  'as authenticated: list_active_gates() refuses a PENDING caller');
select is((select membership_status from public.get_my_session()), 'PENDING',
  'as authenticated: get_my_session() returns a PENDING caller''s status without raising');
reset role;

-- RLS is deny-by-default even if a table privilege is granted by mistake -----------------------------
-- A grant inside this rolled-back transaction stands in for a future mistake. With RLS enabled and no
-- policy, the client sees no rows and cannot write any.
grant select, insert, update, delete on public.profiles, public.communities, public.community_members, public.gates to authenticated;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000005","role":"authenticated"}', true);
select is((select count(*)::int from public.profiles), 0, 'RLS: authenticated reads no profile row even with a select grant');
select is((select count(*)::int from public.communities), 0, 'RLS: authenticated reads no community row even with a select grant (join_code stays hidden)');
select is((select count(*)::int from public.community_members), 0, 'RLS: authenticated reads no membership row even with a select grant');
select is((select count(*)::int from public.gates), 0, 'RLS: authenticated reads no gate row even with a select grant');
select throws_ok(
  $$insert into public.community_members (community_id, user_id, role, status, decided_at)
    values ('00000000-0000-4000-8000-00000000c0b1', '00000000-0000-4000-8000-000000000005', 'ADMIN', 'APPROVED', now())$$,
  '42501', null, 'RLS: an insert is refused by the missing policy even with an insert grant');
reset role;

select * from finish();

rollback;
