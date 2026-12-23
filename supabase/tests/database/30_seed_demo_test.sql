-- INF.1 #76: the local demo seed (supabase/seed.sql; CONTRACTS.md K9/C1).
--
-- Needs the seed to have run: `supabase db reset` and `supabase db start` on a fresh volume (the CI job)
-- both run it after the migrations. Checks the fixed ids, the four demo accounts through the same RPCs
-- the app calls, and that the seed left no duplicate. Idempotency (a second run changes nothing) cannot be
-- run from here: `supabase test db` mounts only supabase/tests, so `\ir ../../seed.sql` does not resolve.
-- It is checked by the manual re-run in supabase/README.md ("Seed"); this file checks the consequence
-- that matters to tests, one row per fixed id.
begin;

create extension if not exists pgtap with schema extensions;

select plan(19);

create function pg_temp.as_user(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims',
    case when p_user is null then '' else json_build_object('sub', p_user, 'role', 'authenticated')::text end, true);
$$;

-- 1. Shape ---------------------------------------------------------------------------------------------
select is((select count(*)::int from public.communities where id = '5eed0001-0000-4000-8000-000000000001'
             and name = 'Porta Demo Community' and time_zone = 'Asia/Jerusalem'), 1,
  'the demo community has its fixed id');
select is((select array_agg(id::text order by id) from public.gates where community_id = '5eed0001-0000-4000-8000-000000000001'),
  array['5eed0002-0000-4000-8000-000000000001', '5eed0002-0000-4000-8000-000000000002', '5eed0002-0000-4000-8000-000000000003'],
  'the three demo gates have their fixed ids');
select is((select count(*)::int from auth.users where id::text like '5eed0003-0000-4000-8000-00000000000%'), 4,
  'four demo accounts exist in auth.users');
select is((select count(*)::int from auth.identities
            where user_id::text like '5eed0003-0000-4000-8000-00000000000%' and provider = 'email'), 4,
  'each demo account has an email identity');
select is((select count(*)::int from public.profiles where id::text like '5eed0003-0000-4000-8000-00000000000%'), 4,
  'the sign-up trigger wrote one profile per demo account');
select is((select count(*)::int from auth.users where id::text like '5eed0003-0000-4000-8000-00000000000%'
             and email_confirmed_at is not null and encrypted_password like '$2%'), 4,
  'demo accounts are confirmed and carry a bcrypt password hash');
select is((select count(*)::int from auth.users where id::text like '5eed0003-0000-4000-8000-00000000000%'
             and encrypted_password = extensions.crypt('Porta-Demo-2026!', encrypted_password)), 4,
  'the documented test-only password matches every demo account');
select is((select count(*)::int from public.community_members where community_id = '5eed0001-0000-4000-8000-000000000001'), 3,
  'three memberships: the newcomer has none');

-- 2. The four accounts through the app RPCs --------------------------------------------------------
select pg_temp.as_user('5eed0003-0000-4000-8000-000000000001');
select results_eq($$select full_name, community_id::text, role, membership_status from public.get_my_session()$$,
  $$values ('Demo Resident'::text, '5eed0001-0000-4000-8000-000000000001'::text, 'RESIDENT'::text, 'APPROVED'::text)$$,
  'resident: get_my_session is RESIDENT / APPROVED');
select is((select count(*)::int from public.list_active_gates()), 2, 'resident: two active gates (the closed one is hidden)');
select is((select name from public.get_community_context()), 'Porta Demo Community', 'resident: community context is readable');

select pg_temp.as_user('5eed0003-0000-4000-8000-000000000002');
select results_eq($$select full_name, community_id::text, role, membership_status from public.get_my_session()$$,
  $$values ('Demo Admin'::text, '5eed0001-0000-4000-8000-000000000001'::text, 'ADMIN'::text, 'APPROVED'::text)$$,
  'administrator: get_my_session is ADMIN / APPROVED');
select lives_ok($$select porta_private.require_admin()$$, 'administrator: require_admin passes');

select pg_temp.as_user('5eed0003-0000-4000-8000-000000000003');
select results_eq($$select full_name, community_id::text, role, membership_status from public.get_my_session()$$,
  $$values ('Demo Pending'::text, '5eed0001-0000-4000-8000-000000000001'::text, 'RESIDENT'::text, 'PENDING'::text)$$,
  'pending member: get_my_session is RESIDENT / PENDING');
select throws_ok($$select * from public.list_active_gates()$$, 'P0001', 'permission-not-allowed',
  'pending member: gates are refused');

select pg_temp.as_user('5eed0003-0000-4000-8000-000000000004');
select results_eq($$select full_name, community_id::text, role, membership_status from public.get_my_session()$$,
  $$values ('Demo Newcomer'::text, null::text, null::text, 'NONE'::text)$$,
  'newcomer: get_my_session is NONE with no community or role');
select throws_ok($$select * from public.get_community_context()$$, 'P0001', 'permission-not-allowed',
  'newcomer: community context is refused');
select pg_temp.as_user(null);

-- 3. Decision columns ---------------------------------------------------------------------------------
select is((select count(*)::int from public.community_members
            where community_id = '5eed0001-0000-4000-8000-000000000001' and status = 'APPROVED' and decided_at is not null), 2,
  'both approved rows carry decided_at');
select is((select decided_by::text from public.community_members where user_id = '5eed0003-0000-4000-8000-000000000001'),
  '5eed0003-0000-4000-8000-000000000002', 'the resident was decided by the administrator');

select * from finish();
rollback;
