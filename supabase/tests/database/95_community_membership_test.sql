-- P-F01.3 #56: community membership (migration 20270111090000_community_membership.sql; CONTRACTS.md section 14;
-- proposal sections 3 and 10).
--
-- Covers the four client RPCs per caller state, idempotence, the pointer rule (also in the two setup procedures) and
-- the script path of the state machine. `supabase test db` logs in as postgres, so session_user is never
-- 'authenticator' here: the API-path cells of the trigger and every two-session case are in
-- supabase/tests/concurrency/community_membership_check.sh. Fixtures use fixed UUIDs; everything rolls back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(104);

-- Helpers (pg_temp, gone at rollback) ----------------------------------------------------------------
create function pg_temp.uid(p_n integer) returns uuid language sql immutable as $$
  select ('95000000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid;
$$;
create function pg_temp.as_user(p_n integer) returns void language sql as $$
  select set_config('request.jwt.claims',
    case when p_n is null then '' else json_build_object('sub', pg_temp.uid(p_n), 'role', 'authenticated')::text end, true);
$$;
-- Run one statement as a caller; return 'OK' or the exception message (the failure code).
create function pg_temp.err_as(p_n integer, p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_n);
  execute p_sql;
  return 'OK';
exception when others then
  return sqlerrm;
end;
$$;
-- Run a statement as a role (SET LOCAL ROLE) and report the first value, or 'ERR <sqlstate> <message>'.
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
-- 'ROLE/STATUS' of one membership (null when there is none), and the active community as A, B or none.
create function pg_temp.member(p_n integer, p_c text) returns text language sql stable as $$
  select m.role || '/' || m.status from public.community_members m
   where m.user_id = pg_temp.uid(p_n) and m.community_id = ('95000000-0000-4000-8000-00000000c0' || p_c || '1')::uuid;
$$;
create function pg_temp.pointer(p_n integer) returns text language sql stable as $$
  select case p.active_community_id
           when '95000000-0000-4000-8000-00000000c0a1'::uuid then 'A'
           when '95000000-0000-4000-8000-00000000c0b1'::uuid then 'B'
           else 'none' end
    from public.profiles p where p.id = pg_temp.uid(p_n);
$$;

grant porta_setup, porta_setup_admin to current_user with set true, inherit false;

-- Fixtures -------------------------------------------------------------------------------------------
-- Community A: 02 pending, 03 rejected, 04 removed (these three with role ADMIN: a check of the role alone would
-- wrongly pass), 05 approved resident, 06 approved administrator, 07 and 08 pending, 11 rejected, 15 pending without
-- a pointer. Community B: 09 approved administrator, 10 pending, 14 rejected. 01, 12, 13 have no membership.
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.uid(n), 'authenticated', 'authenticated', 'm' || n || '@p95.example.test',
       jsonb_build_object('full_name', 'Member ' || n)
  from generate_series(1, 18) n;

insert into public.communities (id, name, time_zone, join_code) values
  ('95000000-0000-4000-8000-00000000c0a1', 'P95 Community A', 'Asia/Jerusalem', 'PPPPPPPP95'),
  ('95000000-0000-4000-8000-00000000c0b1', 'P95 Community B', 'UTC',            'QQQQQQQQ95');

insert into public.community_members (community_id, user_id, role, status, requested_at, decided_by, decided_at)
select ('95000000-0000-4000-8000-00000000c0' || c || '1')::uuid, pg_temp.uid(n), r, s,
       timestamptz '2026-01-01 00:00:00+00' + make_interval(days => d),
       case when s in ('APPROVED', 'REJECTED') and r = 'RESIDENT' then pg_temp.uid(case c when 'a' then 6 else 9 end) end,
       case when s <> 'PENDING' then timestamptz '2026-02-01 00:00:00+00' end
  from (values ('a',  6, 'ADMIN',    'APPROVED', 0),
               ('b',  9, 'ADMIN',    'APPROVED', 0),
               ('a',  7, 'RESIDENT', 'PENDING',  1),
               ('a',  8, 'RESIDENT', 'PENDING',  2),
               ('a',  2, 'ADMIN',    'PENDING',  3),
               ('a', 15, 'RESIDENT', 'PENDING',  4),
               ('a',  3, 'ADMIN',    'REJECTED', 0),
               ('a',  4, 'ADMIN',    'REMOVED',  0),
               ('a',  5, 'RESIDENT', 'APPROVED', 0),
               ('a', 11, 'RESIDENT', 'REJECTED', 0),
               ('b', 10, 'RESIDENT', 'PENDING',  1),
               ('b', 14, 'RESIDENT', 'REJECTED', 0)) as f(c, n, r, s, d);
update public.profiles p set active_community_id = m.community_id
  from public.community_members m
 where m.user_id = p.id and p.id::text like '95000000-%' and p.id <> pg_temp.uid(15);

-- join_community --------------------------------------------------------------------------------------
select is(pg_temp.err_as(null, $$select public.join_community('PPPPPPPP95')$$), 'permission-not-allowed',
  'join_community: no signed-in user is refused');
select is(pg_temp.err_as(99, $$select public.join_community('PPPPPPPP95')$$), 'permission-not-allowed',
  'join_community: a token without a profile is refused');

-- The block always ends in an exception, so the read-only setting is undone with its subtransaction.
create function pg_temp.read_only_join(p_user int, p_code text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user);
  begin
    set local transaction_read_only = on;
    perform public.join_community(p_code);
    raise exception 'answered';
  exception when others then
    return sqlerrm;
  end;
end;
$$;
select is(pg_temp.read_only_join(12, 'PPPPPPPP95'), 'permission-not-allowed',
  'join_community: a read-only transaction learns nothing about a right code');
select is(pg_temp.read_only_join(12, 'NOSUCHCODE'), 'permission-not-allowed',
  'join_community: nor about a wrong one');
select is((select count(*)::int from porta_private.rate_limit_buckets
            where scope = 'join_code' and subject = pg_temp.uid(12)::text), 0,
  'join_community: nothing was counted for those calls');

select pg_temp.as_user(13);
select results_eq($$select * from public.join_community('NOSUCHCODE')$$, $$values ('CODE_NOT_FOUND', null::text)$$,
  'join_community: an unknown code is returned, not raised');
select results_eq($$select * from public.join_community('not a code!')$$, $$values ('CODE_NOT_FOUND', null::text)$$,
  'join_community: a malformed code is the same answer');
select results_eq($$select * from public.join_community(null)$$, $$values ('CODE_NOT_FOUND', null::text)$$,
  'join_community: a missing code is the same answer');
select results_eq($$select * from public.join_community('')$$, $$values ('CODE_NOT_FOUND', null::text)$$,
  'join_community: an empty code is the same answer');
select results_eq($$select * from public.join_community('NOSUCHCODE')$$, $$values ('CODE_NOT_FOUND', null::text)$$,
  'join_community: the fifth failure still answers');
select is(pg_temp.err_as(13, $$select public.join_community('PPPPPPPP95')$$), 'rate-limited',
  'join_community: after five failures even the right code is refused');
select is((select sum(hits)::int from porta_private.rate_limit_buckets
            where scope = 'join_code' and subject = pg_temp.uid(13)::text), 5,
  'join_community: the five failures were counted and the refused call counted nothing');
select is(pg_temp.member(13, 'a'), null, 'join_community: the blocked caller has no membership');

select pg_temp.as_user(1);
select results_eq($$select * from public.join_community(E' \tpppppppp95\n ')$$, $$values ('JOINED', 'PENDING')$$,
  'join_community: the code is trimmed and upper-cased; a new request is PENDING');
select is(pg_temp.member(1, 'a'), 'RESIDENT/PENDING', 'join_community: the request is a resident''s');
select is(pg_temp.pointer(1), 'A', 'join_community: an empty pointer moves to the joined community');
select results_eq($$select * from public.join_community('PPPPPPPP95')$$, $$values ('JOINED', 'PENDING')$$,
  'join_community: a repeat is the same answer');
select is((select count(*)::int from public.community_members where user_id = pg_temp.uid(1)), 1,
  'join_community: a repeat adds no row');

select pg_temp.as_user(5);
select results_eq($$select * from public.join_community('PPPPPPPP95')$$, $$values ('JOINED', 'APPROVED')$$,
  'join_community: an approved member gets their own status back');
select results_eq($$select * from public.join_community('QQQQQQQQ95')$$, $$values ('ALREADY_MEMBER', 'APPROVED')$$,
  'join_community: an approved member of another community is not joined');
select pg_temp.as_user(2);
select results_eq($$select * from public.join_community('QQQQQQQQ95')$$, $$values ('ALREADY_MEMBER', 'PENDING')$$,
  'join_community: a pending request elsewhere counts as membership');
select is(pg_temp.member(2, 'b'), null, 'join_community: ALREADY_MEMBER writes no row');
select is(pg_temp.pointer(5) || pg_temp.pointer(2), 'AA', 'join_community: ALREADY_MEMBER leaves the pointer');
select is((select count(*)::int from porta_private.rate_limit_buckets
            where scope = 'join_code' and subject in (pg_temp.uid(5)::text, pg_temp.uid(2)::text)), 0,
  'join_community: ALREADY_MEMBER is not counted');

select pg_temp.as_user(11);
select results_eq($$select * from public.join_community('PPPPPPPP95')$$, $$values ('JOINED', 'PENDING')$$,
  'join_community: a rejected user may ask again');
select is((select (decided_by is null and decided_at is null and requested_at > timestamptz '2026-03-01')
             from public.community_members where user_id = pg_temp.uid(11)), true,
  'join_community: the new request has no decision and a new request time');

select is(pg_temp.err_as(4, $$select public.join_community('PPPPPPPP95')$$), 'community-membership-removed',
  'join_community: a removed member is not re-admitted');
select is(pg_temp.member(4, 'a') || ' ' || pg_temp.pointer(4), 'ADMIN/REMOVED A',
  'join_community: the refusal leaves the row and the pointer');
select is(pg_temp.err_as(3, $$select public.join_community('PPPPPPPP95')$$), 'permission-not-allowed',
  'join_community: a REJECTED administrator row is not reopened by a re-join');
select pg_temp.as_user(4);
select results_eq($$select * from public.join_community('QQQQQQQQ95')$$, $$values ('JOINED', 'PENDING')$$,
  'join_community: a removal in one community does not block another');
select is(pg_temp.pointer(4), 'B', 'join_community: a pointer on a REMOVED membership moves');

select pg_temp.as_user(14);
select results_eq($$select * from public.join_community('PPPPPPPP95')$$, $$values ('JOINED', 'PENDING')$$,
  'join_community: after a rejection in B the user joins A');
select is(pg_temp.pointer(14), 'A', 'join_community: a pointer on a REJECTED membership moves');

-- cancel_join -------------------------------------------------------------------------------------------
select is(pg_temp.err_as(null, 'select public.cancel_join()'), 'permission-not-allowed', 'cancel_join: no signed-in user is refused');
select is(pg_temp.err_as(12, 'select public.cancel_join()'), 'community-not-pending', 'cancel_join: no membership');
select is(pg_temp.err_as(5, 'select public.cancel_join()'), 'community-not-pending', 'cancel_join: an approved member keeps their row');
select is(pg_temp.err_as(3, 'select public.cancel_join()'), 'community-not-pending', 'cancel_join: a rejected row is not deleted');
select is(pg_temp.err_as(1, 'select public.cancel_join()'), 'OK', 'cancel_join: a pending request is withdrawn');
select is(pg_temp.member(1, 'a'), null, 'cancel_join: the request row is gone');
select is(pg_temp.pointer(1), 'none', 'cancel_join: the pointer is empty again');
select is(pg_temp.err_as(1, 'select public.cancel_join()'), 'community-not-pending', 'cancel_join: a repeat finds nothing');

-- list_pending_members ------------------------------------------------------------------------------------
select is(pg_temp.err_as(n, 'select * from public.list_pending_members()'), 'permission-not-allowed',
          'list_pending_members: refused for ' || label)
  from (values (null::int, 'no signed-in user'), (12, 'no membership'), (2, 'a PENDING administrator row'),
               (3, 'a REJECTED administrator row'), (4, 'a REMOVED administrator row'),
               (5, 'an approved resident')) as c(n, label);

select pg_temp.as_user(6);
select results_eq(
  $$select user_id, full_name, email from public.list_pending_members() limit 4$$,
  $$values (pg_temp.uid(7),  'Member 7',  'm7@p95.example.test'),
           (pg_temp.uid(8),  'Member 8',  'm8@p95.example.test'),
           (pg_temp.uid(2),  'Member 2',  'm2@p95.example.test'),
           (pg_temp.uid(15), 'Member 15', 'm15@p95.example.test')$$,
  'list_pending_members: name and e-mail of the own community''s requests, oldest first');
select is((select count(*)::int from public.list_pending_members()), 6,
  'list_pending_members: the four old requests and the two new ones, nothing decided');
select pg_temp.as_user(9);
select set_eq($$select user_id from public.list_pending_members()$$,
  $$values (pg_temp.uid(10)), (pg_temp.uid(4))$$,
  'list_pending_members: another community''s administrator sees only their own requests');

-- decide_member ----------------------------------------------------------------------------------------------
select is(pg_temp.err_as(n, $$select * from public.decide_member(pg_temp.uid(7), 'APPROVED')$$), 'permission-not-allowed',
          'decide_member: refused for ' || label)
  from (values (null::int, 'no signed-in user'), (12, 'no membership'), (2, 'a PENDING administrator row'),
               (3, 'a REJECTED administrator row'), (4, 'a REMOVED administrator row'),
               (5, 'an approved resident')) as c(n, label);
select is(pg_temp.err_as(6, $$select * from public.decide_member(pg_temp.uid(7), 'REMOVED')$$), 'community-invalid-decision',
  'decide_member: REMOVED is no decision');
select is(pg_temp.err_as(6, $$select * from public.decide_member(pg_temp.uid(7), null)$$), 'community-invalid-decision',
  'decide_member: a missing decision is refused');
select is(pg_temp.err_as(9, $$select * from public.decide_member(pg_temp.uid(7), 'APPROVED')$$), 'community-not-pending',
  'decide_member: another community''s administrator finds no request');
select is(pg_temp.member(7, 'a'), 'RESIDENT/PENDING', 'decide_member: and nothing was written');
select is(pg_temp.err_as(6, $$select * from public.decide_member(pg_temp.uid(12), 'APPROVED')$$), 'community-not-pending',
  'decide_member: a user with no membership');
select is(pg_temp.err_as(6, $$select * from public.decide_member(pg_temp.uid(4), 'APPROVED')$$), 'community-not-pending',
  'decide_member: a removed member cannot be approved');

select pg_temp.as_user(6);
select results_eq(
  $$select user_id, membership_status, decided_by, decided_at is not null from public.decide_member(pg_temp.uid(7), 'APPROVED')$$,
  $$values (pg_temp.uid(7), 'APPROVED', pg_temp.uid(6), true)$$,
  'decide_member: approval returns the decided row');
select results_eq(
  $$select membership_status, decided_by from public.decide_member(pg_temp.uid(7), 'APPROVED')$$,
  $$values ('APPROVED', pg_temp.uid(6))$$,
  'decide_member: a repeat of the same decision is the same answer');
select is(pg_temp.err_as(6, $$select * from public.decide_member(pg_temp.uid(7), 'REJECTED')$$), 'community-not-pending',
  'decide_member: an approval is not turned into a rejection');
select is(pg_temp.err_as(6, $$select * from public.decide_member(pg_temp.uid(8), 'REJECTED')$$), 'OK', 'decide_member: rejection');
select is(pg_temp.member(8, 'a'), 'RESIDENT/REJECTED', 'decide_member: the row is REJECTED');
select is(pg_temp.err_as(6, $$select * from public.decide_member(pg_temp.uid(8), 'APPROVED')$$), 'community-not-pending',
  'decide_member: a rejection is not turned into an approval');
select is(pg_temp.err_as(6, $$select * from public.decide_member(pg_temp.uid(15), 'APPROVED')$$), 'OK',
  'decide_member: approval of a user without a pointer');
select is(pg_temp.pointer(15), 'A', 'decide_member: approval sets an empty pointer');

-- Client roles -------------------------------------------------------------------------------------------------
select pg_temp.as_user(16);
select is(pg_temp.as_role('authenticated', $$select result || '/' || membership_status from public.join_community('PPPPPPPP95')$$),
  'JOINED/PENDING', 'authenticated can call join_community');
select is(pg_temp.as_role('authenticated', 'select public.cancel_join()'), '', 'authenticated can call cancel_join');
select matches(pg_temp.as_role('anon', $$select result from public.join_community('PPPPPPPP95')$$), '^ERR 42501 ',
  'anon cannot call join_community');

-- State machine, script path -----------------------------------------------------------------------------------
select is(pg_temp.err_as(null, $$update public.community_members set status = 'PENDING' where user_id = pg_temp.uid(5)$$),
  'permission-not-allowed', 'trigger: APPROVED does not go back to PENDING');
select is(pg_temp.err_as(null, $$update public.community_members set status = 'APPROVED', decided_by = pg_temp.uid(6) where user_id = pg_temp.uid(3)$$),
  'permission-not-allowed', 'trigger: REJECTED does not become APPROVED');
select is(pg_temp.err_as(null, $$update public.community_members set status = 'REJECTED' where user_id = pg_temp.uid(5)$$),
  'permission-not-allowed', 'trigger: APPROVED does not become REJECTED');
select is(pg_temp.err_as(null, $$update public.community_members set community_id = '95000000-0000-4000-8000-00000000c0b1' where user_id = pg_temp.uid(5)$$),
  'permission-not-allowed', 'trigger: a row does not move to another community');
select is(pg_temp.err_as(null, $$update public.community_members set user_id = pg_temp.uid(12) where user_id = pg_temp.uid(5)$$),
  'permission-not-allowed', 'trigger: a row does not move to another user');
select is(pg_temp.err_as(null, $$update public.community_members set status = 'APPROVED', decided_at = now() where user_id = pg_temp.uid(2)$$),
  'permission-not-allowed', 'trigger: an approval names who decided');
select is(pg_temp.err_as(null, $$update public.community_members set status = 'APPROVED', decided_at = now(), decided_by = pg_temp.uid(6) where user_id = pg_temp.uid(2)$$),
  'OK', 'trigger: a script may approve with a deciding account');
select is(pg_temp.err_as(null, $$update public.community_members set role = 'ADMIN' where user_id = pg_temp.uid(5)$$),
  'OK', 'trigger: a script may change a role');
select is(pg_temp.err_as(null, $$update public.community_members set status = 'APPROVED', decided_by = pg_temp.uid(6) where user_id = pg_temp.uid(4) and community_id = '95000000-0000-4000-8000-00000000c0a1'$$),
  'permission-not-allowed', 'trigger: REMOVED does not become APPROVED');
select is(pg_temp.err_as(null, $$update public.community_members set status = 'REJECTED', decided_by = pg_temp.uid(6) where user_id = pg_temp.uid(4) and community_id = '95000000-0000-4000-8000-00000000c0a1'$$),
  'permission-not-allowed', 'trigger: REMOVED does not become REJECTED');
select is(pg_temp.err_as(null, $$update public.community_members set status = 'PENDING', decided_at = null, decided_by = null where user_id = pg_temp.uid(4) and community_id = '95000000-0000-4000-8000-00000000c0a1'$$),
  'permission-not-allowed', 'trigger: a removed administrator row is not reopened as an administrator''s');
select is(pg_temp.err_as(null, $$update public.community_members set status = 'PENDING', role = 'RESIDENT', decided_at = null, decided_by = null where user_id = pg_temp.uid(4) and community_id = '95000000-0000-4000-8000-00000000c0a1'$$),
  'OK', 'trigger: a script may reopen a removed membership as a resident''s');
select lives_ok($$insert into public.community_members (community_id, user_id, role, status, decided_at)
                  values ('95000000-0000-4000-8000-00000000c0b1', pg_temp.uid(17), 'ADMIN', 'APPROVED', now())$$,
  'trigger: a script may seed an administrator');
select throws_ok($$insert into public.community_members (community_id, user_id, role, status)
                   values ('95000000-0000-4000-8000-00000000c0b1', pg_temp.uid(18), 'ADMIN', 'APPROVED')$$,
  '23514', null, 'the decision check still refuses a decided row without a decision time');

-- Pointer rule in the setup procedures (CONTRACTS 14.7) --------------------------------------------------------
select is(pg_temp.as_role('porta_setup', $$select porta_setup.run_begin('supabase/setup/runs/20261224-pgtap95.sql', repeat('5', 64), repeat('6', 40), '1')$$),
  'run', 'a setup run is started');
update public.profiles set active_community_id = null where id = pg_temp.uid(9);
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('P95 Community B', 'm9@p95.example.test')$$),
  'unchanged', 'make_administrator: an existing administrator is unchanged');
select is(pg_temp.pointer(9), 'B', 'make_administrator: an empty pointer is set also when nothing else changed');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('P95 Community B', 'm14@p95.example.test')$$),
  'ERR P0001 setup-member-elsewhere', 'make_administrator: a member of A is not made administrator of B');
update public.profiles set active_community_id = null where id = pg_temp.uid(6);
select is(pg_temp.as_role('porta_setup', $$select porta_setup.reinstate_member('P95 Community A', 'm6@p95.example.test')$$),
  'unchanged', 'reinstate_member: an approved member is unchanged');
select is(pg_temp.pointer(6), 'A', 'reinstate_member: an empty pointer is set also when nothing else changed');

-- The exemption from REJECTED and REMOVED (section 14.6), and a pointer left on another community's closed row (14.7)
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('P95 Community A', 'm8@p95.example.test')$$),
  'updated', 'make_administrator: from a REJECTED row');
select is(pg_temp.member(8, 'a'), 'ADMIN/APPROVED', 'make_administrator: the REJECTED row is an approved administrator''s');
insert into public.community_members (community_id, user_id, role, status, decided_at)
values ('95000000-0000-4000-8000-00000000c0a1', pg_temp.uid(18), 'RESIDENT', 'REMOVED', now());
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('P95 Community A', 'm18@p95.example.test')$$),
  'updated', 'make_administrator: from a REMOVED row');
select is(pg_temp.member(18, 'a'), 'ADMIN/APPROVED', 'make_administrator: the REMOVED row is an approved administrator''s');
select is(pg_temp.as_role('porta_setup_admin', $$select porta_setup.make_administrator('P95 Community B', 'm3@p95.example.test')$$),
  'created', 'make_administrator: a user whose only other row is REJECTED');
select is(pg_temp.pointer(3), 'B', 'make_administrator: a pointer on another community''s REJECTED row moves');
insert into public.community_members (community_id, user_id, role, status, decided_at)
values ('95000000-0000-4000-8000-00000000c0a1', pg_temp.uid(12), 'RESIDENT', 'REJECTED', now()),
       ('95000000-0000-4000-8000-00000000c0b1', pg_temp.uid(12), 'RESIDENT', 'REMOVED', now());
update public.profiles set active_community_id = '95000000-0000-4000-8000-00000000c0a1' where id = pg_temp.uid(12);
select is(pg_temp.as_role('porta_setup', $$select porta_setup.reinstate_member('P95 Community B', 'm12@p95.example.test')$$),
  'updated', 'reinstate_member: a REMOVED member gets an open request');
select is(pg_temp.pointer(12), 'B', 'reinstate_member: a pointer on another community''s REJECTED row moves');

-- Deleting the deciding account ---------------------------------------------------------------------------------
select lives_ok($$delete from auth.users where id = pg_temp.uid(6)$$, 'deleting an administrator''s account succeeds');
select is((select status || '/' || (decided_by is null)::text from public.community_members where user_id = pg_temp.uid(7)),
  'APPROVED/true', 'the member they approved stays approved, with no deciding account');

-- After the hour (AC-10.9). The clock is the one thing replaced, inside this rolled-back transaction.
create or replace function porta_private.porta_now() returns timestamptz language sql volatile set search_path = '' as
  $$ select pg_catalog.clock_timestamp() + interval '1 hour' $$;
select pg_temp.as_user(13);
select results_eq($$select * from public.join_community('PPPPPPPP95')$$, $$values ('JOINED', 'PENDING')$$,
  'join_community: after the hour the blocked account can join');

select * from finish();
rollback;
