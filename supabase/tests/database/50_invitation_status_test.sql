-- P-F04.2 #59: get_invitation_status() and the decision behind it
-- (migration 20270105090000_p_f04_invitation_status.sql; PRD P-F04.2 section 9, epic PRD section 8.2).
--
-- Covers AC-08.31, AC-08.32, AC-08.33, the server part of AC-08.3, AC-08.8, AC-08.9, AC-08.13, AC-08.14, AC-08.18 and
-- AC-08.20, and the rows of the precedence matrix that need no gate request (AC-08.22). Fixed UUIDs, no real data,
-- everything rolls back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(52);

-- Fixtures ---------------------------------------------------------------------------------------------------
-- porta_now() is the real clock, a little later than now(). The exact borders are therefore tested on the helper,
-- which takes the instant.
-- 01 owns the invitation. 02 is a neighbour, and 01 is also approved in community T: neither may count for 01 in S.
insert into auth.users (id, aud, role, email, raw_user_meta_data)
values ('00000000-0000-4000-8000-000000005001', 'authenticated', 'authenticated', 'status1@example.test',
        '{"full_name": "Olive Owner"}'),
       ('00000000-0000-4000-8000-000000005002', 'authenticated', 'authenticated', 'status2@example.test',
        '{"full_name": "Nora Neighbour"}');
insert into public.communities (id, name, time_zone, join_code)
values ('00000000-0000-4000-8000-0000000050a0', 'Community S', 'Asia/Jerusalem', 'STATUSTESTA'),
       ('00000000-0000-4000-8000-0000000050b0', 'Community T', 'UTC', 'STATUSTESTB');
insert into public.gates (id, community_id, name)
values ('00000000-0000-4000-8000-0000000050d0', '00000000-0000-4000-8000-0000000050a0', 'North');
insert into public.community_members (community_id, user_id, role, status, decided_at)
values ('00000000-0000-4000-8000-0000000050a0', '00000000-0000-4000-8000-000000005001', 'RESIDENT', 'APPROVED', now()),
       ('00000000-0000-4000-8000-0000000050a0', '00000000-0000-4000-8000-000000005002', 'RESIDENT', 'APPROVED', now()),
       ('00000000-0000-4000-8000-0000000050b0', '00000000-0000-4000-8000-000000005001', 'RESIDENT', 'APPROVED', now());
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                max_openings, created_notify_on_entry, create_request_id)
values ('00000000-0000-4000-8000-0000000050c1', '00000000-0000-4000-8000-000000005001',
        '00000000-0000-4000-8000-0000000050a0', '00000000-0000-4000-8000-0000000050d0', 'Noa', 'ONE_TIME',
        now() - interval '1 hour', now() + interval '1 hour', 2, true, repeat('5', 32));
insert into public.invitations (id, permission_id, token_digest)
values ('00000000-0000-4000-8000-0000000050e1', '00000000-0000-4000-8000-0000000050c1', repeat('ab', 32));

create function pg_temp.answer() returns jsonb language sql as
  $$ select public.get_invitation_status(repeat('ab', 32)) $$;
create function pg_temp.keys(p jsonb) returns text language sql as
  $$ select string_agg(k, ',' order by k) from jsonb_object_keys(p) k $$;

-- 1. Who may call (AC-08.33) -----------------------------------------------------------------------------------
select function_privs_are('public', 'get_invitation_status', array['text'], 'anon', array[]::text[],
  'AC-08.33 anon cannot execute it');
select function_privs_are('public', 'get_invitation_status', array['text'], 'authenticated', array[]::text[],
  'AC-08.33 authenticated cannot execute it');
select function_privs_are('public', 'get_invitation_status', array['text'], 'service_role', array['EXECUTE'],
  'the Edge Function can execute it');
select ok(not has_function_privilege(r, 'porta_private.guest_access_state(public.permissions,boolean,boolean,timestamptz)', 'EXECUTE'),
  r || ' cannot execute the helper')
  from unnest(array['anon', 'authenticated', 'service_role']) r;
select volatility_is('public', 'get_invitation_status', array['text'], 'stable',
  'AC-08.32 the function is STABLE, so it cannot write by itself');

set local role authenticated;
select throws_ok($$ select public.get_invitation_status(repeat('ab', 32)) $$, '42501', null,
  'AC-08.33 a direct call by a signed-in user is refused');
set local role anon;
select throws_ok($$ select public.get_invitation_status(repeat('ab', 32)) $$, '42501', null,
  'AC-08.33 a direct call without signing in is refused');
reset role;

-- 2. A valid invitation (AC-08.31, AC-08.13) ---------------------------------------------------------------------
set local role service_role;
select is(public.get_invitation_status(repeat('ab', 32)) ->> 'state', 'READY', 'AC-08.31 a valid invitation inside its period is READY');
reset role;
select is(pg_temp.answer() - array['serverTime', 'validFrom', 'validUntil'],
  '{"state": "READY", "communityName": "Community S", "timeZone": "Asia/Jerusalem", "guestName": "Noa",
    "gate": {"id": "00000000-0000-4000-8000-0000000050d0", "name": "North", "active": true},
    "remainingOpenings": 2}'::jsonb,
  'AC-08.31 the community, the gate, the guest and the openings left');
select is(array[(pg_temp.answer() ->> 'validFrom')::timestamptz, (pg_temp.answer() ->> 'validUntil')::timestamptz],
  array[now() - interval '1 hour', now() + interval '1 hour'], 'AC-08.31 the period');
select ok((pg_temp.answer() ->> 'serverTime')::timestamptz between now() and clock_timestamp(),
  'AC-08.31 serverTime is the clock of the server');
select is(pg_temp.keys(pg_temp.answer()),
  'communityName,gate,guestName,remainingOpenings,serverTime,state,timeZone,validFrom,validUntil',
  'AC-08.13 the answer has these keys and no others');
select ok(pg_temp.answer()::text !~* '(Olive|status1@|5001|50c1|50e1|abab)',
  'AC-08.13 no resident, permission ID, invitation ID or digest');

-- 3. Wrong links (AC-08.3) ---------------------------------------------------------------------------------------
select is(public.get_invitation_status(d) - 'serverTime', '{"state": "INVALID_LINK"}'::jsonb,
  'AC-08.3 ' || label || ' gives INVALID_LINK and nothing else')
  from (values (repeat('cd', 32), 'an unknown digest'), ('', 'an empty digest'), (null, 'a null digest'),
               (repeat('AB', 32), 'an upper-case digest'), (repeat('ab', 5000), 'a very long digest')) v(d, label);

-- Looking changes nothing (AC-08.32): every row of the tables it reads, and the counters, before and after.
create function pg_temp.snapshot() returns text language sql as $$
  select md5(concat_ws('|',
    (select string_agg(t::text, ',' order by t::text) from public.permissions t),
    (select string_agg(t::text, ',' order by t::text) from public.invitations t),
    (select string_agg(t::text, ',' order by t::text) from public.gates t),
    (select string_agg(t::text, ',' order by t::text) from public.communities t),
    (select string_agg(t::text, ',' order by t::text) from public.community_members t),
    (select string_agg(t::text, ',' order by t::text) from public.access_events t),
    (select string_agg(t::text, ',' order by t::text) from porta_private.rate_limit_buckets t)))
$$;
create temporary table before_lookups as select pg_temp.snapshot() as value;
select public.get_invitation_status(repeat('ab', 32)) is not null as valid_link,
       public.get_invitation_status(repeat('cd', 32)) is not null as unknown_link \gset
update public.permissions set stored_status = 'CANCELLED' where id = '00000000-0000-4000-8000-0000000050c1';
create temporary table before_cancelled as select pg_temp.snapshot() as value;
select public.get_invitation_status(repeat('ab', 32)) is not null as cancelled_link \gset
select is(pg_temp.snapshot(), (select value from before_cancelled), 'AC-08.32 a cancelled link: no row changed');
update public.permissions set stored_status = 'ACTIVE' where id = '00000000-0000-4000-8000-0000000050c1';
select is(pg_temp.snapshot(), (select value from before_lookups), 'AC-08.32 a valid and an unknown link: no row changed');

-- 4. Each state, one change at a time ------------------------------------------------------------------------------
create function pg_temp.state_after(p_sql text) returns text language plpgsql as $$
declare v text;
begin
  execute p_sql;
  v := pg_temp.answer() ->> 'state';
  raise exception using errcode = 'ZZ001', message = v;
exception when sqlstate 'ZZ001' then
  return sqlerrm;  -- the change is undone
end;
$$;
select is(pg_temp.state_after(change), expected, label) from (values
  ($$update public.permissions set stored_status = 'CANCELLED'$$, 'CANCELLED', 'AC-08.8 cancelled'),
  ($$update public.permissions set stored_status = 'SUSPENDED'$$, 'SUSPENDED', 'AC-08.18 suspended'),
  ($$update public.community_members set status = 'REMOVED' where user_id::text like '%5001' and community_id::text like '%50a0'$$, 'SUSPENDED', 'AC-08.9 the owner was removed'),
  ($$update public.gates set is_active = false where name = 'North'$$, 'GATE_INACTIVE', 'the gate is off'),
  ($$update public.permissions set used_openings = 2$$, 'EXHAUSTED', 'no openings left'),
  ($$update public.permissions set valid_from = now() + interval '1 minute'$$, 'NOT_STARTED', 'AC-08.1 before the start'),
  ($$update public.permissions set valid_until = now() - interval '1 microsecond'$$, 'EXPIRED', 'AC-08.20 after the end')
) v(change, expected, label);

-- Only APPROVED counts, and a missing row does not (AC-08.9).
select is(pg_temp.state_after($$delete from public.community_members where user_id::text like '%5001' and community_id::text like '%50a0'$$),
  'SUSPENDED', 'AC-08.9 the owner has no membership any more');
select is(pg_temp.state_after($$delete from public.community_members where user_id::text like '%5001' and community_id::text like '%50a0';
  insert into public.community_members (community_id, user_id) values ('00000000-0000-4000-8000-0000000050a0', '00000000-0000-4000-8000-000000005001')$$),
  'SUSPENDED', 'AC-08.9 the owner is waiting for approval again');

-- The same keys in every state (AC-08.13).
create function pg_temp.keys_after(p_sql text) returns text language plpgsql as $$
declare v text;
begin
  execute p_sql;
  v := pg_temp.keys(pg_temp.answer());
  raise exception using errcode = 'ZZ001', message = v;
exception when sqlstate 'ZZ001' then
  return sqlerrm;
end;
$$;
select is(pg_temp.keys_after(change),
  'communityName,gate,guestName,' || extra || 'remainingOpenings,serverTime,state,timeZone,validFrom,validUntil',
  'AC-08.13 the keys of ' || label) from (values
  ($$update public.permissions set stored_status = 'CANCELLED'$$, '', 'CANCELLED'),
  ($$update public.community_members set status = 'REMOVED' where user_id::text like '%5001' and community_id::text like '%50a0'$$, '', 'SUSPENDED, the owner removed'),
  ($$update public.permissions set valid_from = now() + interval '1 minute'$$, 'nextWindowEnd,nextWindowStart,', 'NOT_STARTED'),
  ($$update public.permissions set valid_until = now() - interval '1 minute'$$, '', 'EXPIRED'),
  ($$update public.permissions set used_openings = 2$$, '', 'EXHAUSTED'),
  ($$update public.gates set is_active = false where name = 'North'$$, '', 'GATE_INACTIVE')
) v(change, extra, label);

select is(porta_private.guest_access_state(p, true, true, t), expected, label)
  from public.permissions p,
       lateral (values
         (p.valid_from - interval '1 microsecond', 'NOT_STARTED', 'AC-08.14 one microsecond before the start'),
         (p.valid_from, 'READY', 'AC-08.14 exactly at the start'),
         (p.valid_until, 'READY', 'AC-08.20 exactly at the end'),
         (p.valid_until + interval '1 microsecond', 'EXPIRED', 'AC-08.20 one microsecond after the end')) v(t, expected, label)
 where p.id = '00000000-0000-4000-8000-0000000050c1';

-- 5. Several failing checks (AC-08.22) --------------------------------------------------------------------------------
select is(pg_temp.state_after(change), expected, 'AC-08.22 ' || label) from (values
  ($$update public.permissions set stored_status = 'CANCELLED', valid_until = now() - interval '1 minute'$$,
   'CANCELLED', 'cancelled and expired'),
  ($$update public.permissions set stored_status = 'CANCELLED'; update public.community_members set status = 'REMOVED' where user_id::text like '%5001' and community_id::text like '%50a0'$$,
   'CANCELLED', 'cancelled and the owner removed'),
  ($$update public.permissions set stored_status = 'SUSPENDED', used_openings = 2, valid_until = now() - interval '1 minute'$$,
   'SUSPENDED', 'suspended, expired and exhausted'),
  ($$update public.community_members set status = 'REMOVED' where user_id::text like '%5001' and community_id::text like '%50a0'; update public.gates set is_active = false where name = 'North'$$,
   'SUSPENDED', 'owner removed and gate inactive'),
  ($$update public.community_members set status = 'REMOVED' where user_id::text like '%5001' and community_id::text like '%50a0'; update public.permissions set valid_until = now() - interval '1 minute'$$,
   'SUSPENDED', 'owner removed and expired'),
  ($$update public.permissions set valid_from = now() + interval '1 minute'; update public.gates set is_active = false where name = 'North'$$,
   'NOT_STARTED', 'not started and gate inactive'),
  ($$update public.permissions set valid_from = now() + interval '1 minute', used_openings = 2$$,
   'NOT_STARTED', 'not started and exhausted'),
  ($$update public.permissions set valid_until = now() - interval '1 minute'; update public.gates set is_active = false where name = 'North'$$,
   'EXPIRED', 'expired and gate inactive'),
  ($$update public.gates set is_active = false where name = 'North'; update public.permissions set used_openings = 2$$,
   'GATE_INACTIVE', 'gate inactive and exhausted')
) v(change, expected, label);

-- 6. The next window, and what has no answer yet -----------------------------------------------------------------------
update public.permissions set valid_from = now() + interval '30 minutes';
select is(array[(pg_temp.answer() ->> 'nextWindowStart')::timestamptz, (pg_temp.answer() ->> 'nextWindowEnd')::timestamptz],
  array[now() + interval '30 minutes', now() + interval '1 hour'], 'NOT_STARTED says when the access starts and ends');
update public.permissions set type = 'RECURRING', valid_from = null, valid_until = null,
  start_date = current_date, end_date = current_date;
select is(pg_temp.answer(), null,
  'Q-F042-1 a recurring permission has no answer yet, instead of a wrong one');

select * from finish();
rollback;
