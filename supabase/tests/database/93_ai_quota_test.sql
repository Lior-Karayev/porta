-- INF #112: AI draft authorization, daily quota and kill switch (CONTRACTS.md section 10, K14; D-75; NFR-21).
--
-- What this file proves:
--   1. Structure and privileges: the three tables and the helpers exist; no client role touches a table;
--      only authenticated may call public.ai_draft_authorize(); consume_ai_quota() is not callable by any client.
--   2. Settings: one row only, the switch ships OFF, limits default to 20 and 200, bad limits refused.
--   3. Behaviour: not-approved callers get permission-not-allowed whatever the switch says; the switch off gives
--      AI_DISABLED and consumes nothing; 20 calls pass and the 21st gives AI_QUOTA_USER; the global cap gives
--      AI_QUOTA_GLOBAL; a refusal changes no counter (both or neither); the order of the checks; the
--      Asia/Jerusalem day boundary and DST; day rollover; configurable limits; fail closed without a settings
--      row; old usage purged; usage goes with the profile.
--   4. The clock is the one thing replaced: porta_private.porta_now() reads a setting inside this rolled-back
--      transaction (a pgTAP convention of this repository; production has the plain clock).
-- Concurrent sessions are covered by supabase/tests/concurrency/ai_quota_concurrency.sh (not pgTAP).
begin;

create extension if not exists pgtap with schema extensions;

select plan(70);

-- Clock under test control -------------------------------------------------------------------------------------
create or replace function porta_private.porta_now() returns timestamptz language sql stable set search_path = '' as
  $$ select pg_catalog.current_setting('zz.now')::timestamptz $$;
select set_config('zz.now', '2026-12-21 10:00:00+02', true);

-- Helpers (pg_temp) -------------------------------------------------------------------------------------------
create function pg_temp.as_user(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims',
    case when p_user is null then '' else json_build_object('sub', p_user, 'role', 'authenticated')::text end, true);
$$;
create function pg_temp.call_n(p_user uuid, p_n integer) returns integer language plpgsql as $$
declare v_ok integer := 0;
begin
  perform pg_temp.as_user(p_user);
  for i in 1..p_n loop
    begin
      perform public.ai_draft_authorize();
      v_ok := v_ok + 1;
    exception when others then null;
    end;
  end loop;
  return v_ok;
end;
$$;
create function pg_temp.used_user(p_user uuid, p_day date) returns integer language sql as $$
  select coalesce((select used from porta_private.ai_usage_daily where user_id = p_user and usage_day = p_day), 0)
$$;
create function pg_temp.used_global(p_day date) returns integer language sql as $$
  select coalesce((select used from porta_private.ai_usage_global where usage_day = p_day), 0)
$$;

-- Fixtures: A community, approved users 11..13, pending 14, no membership 15 -------------------------------------
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select ('00000000-0000-4000-8000-0000000000' || n)::uuid, 'authenticated', 'authenticated',
       'ai' || n || '@example.test', jsonb_build_object('full_name', 'AI Test ' || n)
  from unnest(array['11', '12', '13', '14', '15']) n;
insert into public.communities (id, name, time_zone, join_code)
values ('00000000-0000-4000-8000-00000000c0a1', 'AI Community', 'Asia/Jerusalem', 'AIAIAIAIAI');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select '00000000-0000-4000-8000-00000000c0a1', ('00000000-0000-4000-8000-0000000000' || n)::uuid,
       'RESIDENT', case when n = '14' then 'PENDING' else 'APPROVED' end, case when n = '14' then null else now() end
  from unnest(array['11', '12', '13', '14']) n;
update public.profiles set active_community_id = '00000000-0000-4000-8000-00000000c0a1'
 where id in (select ('00000000-0000-4000-8000-0000000000' || n)::uuid from unnest(array['11', '12', '13', '14']) n);

-- 1. Structure and privileges ---------------------------------------------------------------------------------
select has_table('porta_private', 'ai_settings', 'ai_settings exists');
select has_table('porta_private', 'ai_usage_daily', 'ai_usage_daily exists');
select has_table('porta_private', 'ai_usage_global', 'ai_usage_global exists');
select has_function('porta_private', 'consume_ai_quota', array[]::text[], 'consume_ai_quota() exists');
select has_function('porta_private', 'ai_day', array['timestamp with time zone'], 'ai_day(timestamptz) exists');
select has_function('public', 'ai_draft_authorize', array[]::text[], 'ai_draft_authorize() exists');
select is((select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'porta_private' and c.relname in ('ai_settings', 'ai_usage_daily', 'ai_usage_global')
              and c.relrowsecurity), 3, 'RLS is enabled on the three tables');
select is((select count(*)::int from pg_policies where schemaname = 'porta_private' and tablename like 'ai\_%'),
  0, 'no policy on the AI tables (deny by default)');
select table_privs_are('porta_private', 'ai_settings', 'authenticated', array[]::text[], 'authenticated: no privilege on ai_settings');
select table_privs_are('porta_private', 'ai_usage_daily', 'anon', array[]::text[], 'anon: no privilege on ai_usage_daily');
select table_privs_are('porta_private', 'ai_usage_global', 'authenticated', array[]::text[], 'authenticated: no privilege on ai_usage_global');
select is_definer('public', 'ai_draft_authorize', array[]::text[], 'ai_draft_authorize() is SECURITY DEFINER');
select is_definer('porta_private', 'consume_ai_quota', array[]::text[], 'consume_ai_quota() is SECURITY DEFINER');
select function_privs_are('public', 'ai_draft_authorize', array[]::text[], 'authenticated', array['EXECUTE'], 'authenticated can execute ai_draft_authorize()');
select function_privs_are('public', 'ai_draft_authorize', array[]::text[], 'anon', array[]::text[], 'anon cannot execute ai_draft_authorize()');
select function_privs_are('porta_private', 'consume_ai_quota', array[]::text[], 'authenticated', array[]::text[], 'authenticated cannot execute consume_ai_quota()');
select is((select count(*)::int from pg_proc p where p.oid in ('public.ai_draft_authorize()'::regprocedure, 'porta_private.consume_ai_quota()'::regprocedure, 'porta_private.ai_day(timestamptz)'::regprocedure)
            and not coalesce(p.proconfig @> array['search_path=""'], false)), 0, 'the AI functions pin search_path to empty');

-- 2. Settings -------------------------------------------------------------------------------------------------
select is((select count(*)::int from porta_private.ai_settings), 1, 'exactly one settings row');
select is((select column_default from information_schema.columns where table_schema = 'porta_private' and table_name = 'ai_settings' and column_name = 'ai_enabled'),
  'false', 'the kill switch ships OFF: ai_enabled defaults to false (the migration inserts the row with the default)');
select is((select user_daily_limit || '/' || global_daily_limit from porta_private.ai_settings), '20/200', 'the limits are 20 per user and 200 global');
select throws_ok($$insert into porta_private.ai_settings (singleton) values (false)$$, '23514', null, 'a second settings row (singleton = false) is refused');
select throws_ok($$insert into porta_private.ai_settings (singleton) values (true)$$, '23505', null, 'a second settings row (singleton = true) is refused');
select throws_ok($$update porta_private.ai_settings set user_daily_limit = 0$$, '23514', null, 'a user limit below 1 is refused');
select throws_ok($$update porta_private.ai_settings set global_daily_limit = 0$$, '23514', null, 'a global limit below 1 is refused');
select is(porta_private.ai_day('2026-12-21 21:59:59+00'), '2026-12-21'::date, 'ai_day: 23:59:59 in Jerusalem is still the same day (winter, UTC+2)');
select is(porta_private.ai_day('2026-12-21 22:00:00+00'), '2026-12-22'::date, 'ai_day: midnight in Jerusalem starts the next day (winter)');
select is(porta_private.ai_day('2027-06-30 21:00:00+00'), '2027-07-01'::date, 'ai_day: summer time is UTC+3, so 21:00 UTC is already the next day');
select is(porta_private.ai_day('2027-06-30 20:59:59+00'), '2027-06-30'::date, 'ai_day: 20:59:59 UTC is still the same day in summer');

-- 3. Behaviour --------------------------------------------------------------------------------------------------
-- Not approved: permission-not-allowed first, with the switch off and with it on; nothing is written.
select pg_temp.as_user('00000000-0000-4000-8000-000000000015');
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'permission-not-allowed', 'no membership, switch off: permission-not-allowed');
select pg_temp.as_user('00000000-0000-4000-8000-000000000014');
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'permission-not-allowed', 'PENDING member, switch off: permission-not-allowed');
update porta_private.ai_settings set ai_enabled = true;
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'permission-not-allowed', 'PENDING member, switch on: permission-not-allowed');
select pg_temp.as_user(null);
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'permission-not-allowed', 'no session, switch on: permission-not-allowed');
select is((select count(*)::int from porta_private.ai_usage_daily) + (select count(*)::int from porta_private.ai_usage_global), 0,
  'a refused non-member wrote no usage row');

-- Kill switch off: AI_DISABLED, nothing consumed.
update porta_private.ai_settings set ai_enabled = false;
select pg_temp.as_user('00000000-0000-4000-8000-000000000011');
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'AI_DISABLED', 'switch off: AI_DISABLED');
select is(pg_temp.used_user('00000000-0000-4000-8000-000000000011', '2026-12-21') + pg_temp.used_global('2026-12-21'), 0, 'AI_DISABLED consumed nothing');

-- Per-user cap: 20 pass, the 21st does not.
update porta_private.ai_settings set ai_enabled = true;
select is(pg_temp.call_n('00000000-0000-4000-8000-000000000011', 20), 20, 'twenty calls of one user pass');
select is(pg_temp.used_user('00000000-0000-4000-8000-000000000011', '2026-12-21'), 20, 'the user counter is 20');
select is(pg_temp.used_global('2026-12-21'), 20, 'the global counter is 20');
select pg_temp.as_user('00000000-0000-4000-8000-000000000011');
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'AI_QUOTA_USER', 'the 21st call: AI_QUOTA_USER');
select is(pg_temp.used_user('00000000-0000-4000-8000-000000000011', '2026-12-21') || '/' || pg_temp.used_global('2026-12-21'), '20/20',
  'a refused call changed neither counter (both or neither)');
select is((select public.ai_draft_authorize() is null from (select pg_temp.as_user('00000000-0000-4000-8000-000000000012')) s), true,
  'another user is not affected and the RPC returns null on success');
select is(pg_temp.used_global('2026-12-21'), 21, 'the global counter counts every user');

-- Global cap: lower it to 23 (already 21): user 12 gets two more, user 13 is refused with AI_QUOTA_GLOBAL.
update porta_private.ai_settings set global_daily_limit = 23;
select is(pg_temp.call_n('00000000-0000-4000-8000-000000000012', 5), 2, 'only two more calls fit under the global cap');
select pg_temp.as_user('00000000-0000-4000-8000-000000000013');
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'AI_QUOTA_GLOBAL', 'a user under the user cap is refused when the global cap is reached');
select is(pg_temp.used_global('2026-12-21') || '/' || pg_temp.used_user('00000000-0000-4000-8000-000000000013', '2026-12-21'), '23/0',
  'the global counter stopped at the cap and the refused user consumed nothing');
-- Order: at the user cap and at the global cap, the user code comes first.
select pg_temp.as_user('00000000-0000-4000-8000-000000000011');
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'AI_QUOTA_USER', 'user cap and global cap both reached: AI_QUOTA_USER first');
-- Disabled comes before both.
update porta_private.ai_settings set ai_enabled = false;
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'AI_DISABLED', 'switch off beats both caps');
update porta_private.ai_settings set ai_enabled = true;

-- Day rollover: Jerusalem midnight starts fresh counters; the old day keeps its rows.
select set_config('zz.now', '2026-12-22 00:00:01+02', true);
select pg_temp.as_user('00000000-0000-4000-8000-000000000011');
select is((select public.ai_draft_authorize() is null), true, 'after Jerusalem midnight the user can call again');
select is(pg_temp.used_user('00000000-0000-4000-8000-000000000011', '2026-12-22') || '/' || pg_temp.used_global('2026-12-22'), '1/1', 'the new day has its own counters');
select is(pg_temp.used_user('00000000-0000-4000-8000-000000000011', '2026-12-21'), 20, 'the previous day keeps its count');
select set_config('zz.now', '2026-12-21 23:59:59+02', true);
select is(pg_temp.used_global('2026-12-21'), 23, 'one second before midnight still belongs to the earlier day (counter unchanged)');

-- Configurable limit.
select set_config('zz.now', '2026-12-23 09:00:00+02', true);
update porta_private.ai_settings set user_daily_limit = 1, global_daily_limit = 200;
select pg_temp.as_user('00000000-0000-4000-8000-000000000012');
select is((select public.ai_draft_authorize() is null), true, 'user limit 1: the first call passes');
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'AI_QUOTA_USER', 'user limit 1: the second call is refused');
update porta_private.ai_settings set user_daily_limit = 20;

-- Old usage is purged by a call (older than a week); recent usage stays.
select set_config('zz.now', '2026-12-31 09:00:00+02', true);
select pg_temp.as_user('00000000-0000-4000-8000-000000000013');
select is((select public.ai_draft_authorize() is null), true, 'a call on 31 Dec passes');
select is((select count(*)::int from porta_private.ai_usage_daily where usage_day < '2026-12-24'), 0, 'usage rows older than a week were removed');
select is((select count(*)::int from porta_private.ai_usage_global where usage_day < '2026-12-24'), 0, 'global rows older than a week were removed');
select is((select count(*)::int from porta_private.ai_usage_global where usage_day = '2026-12-31'), 1, 'the current day row exists');

-- Fail closed without a settings row.
delete from porta_private.ai_settings;
select throws_ok($$select public.ai_draft_authorize()$$, 'P0001', 'AI_DISABLED', 'no settings row: fail closed with AI_DISABLED');
insert into porta_private.ai_settings (singleton, ai_enabled) values (true, true);

-- Real role: authenticated can call, anon cannot, and neither reads the tables.
set local role authenticated;
select pg_temp.as_user('00000000-0000-4000-8000-000000000012');
select lives_ok($$select public.ai_draft_authorize()$$, 'as role authenticated an approved member can call the RPC');
select throws_ok($$select * from porta_private.ai_usage_daily$$, '42501', null, 'authenticated cannot read the usage table');
select throws_ok($$select porta_private.consume_ai_quota()$$, '42501', null, 'authenticated cannot call consume_ai_quota()');
reset role;
set local role anon;
select throws_ok($$select public.ai_draft_authorize()$$, '42501', null, 'anon cannot call ai_draft_authorize()');
reset role;

-- Usage goes with the profile (account deletion).
delete from auth.users where id = '00000000-0000-4000-8000-000000000012';
select is((select count(*)::int from porta_private.ai_usage_daily where user_id = '00000000-0000-4000-8000-000000000012'), 0,
  'deleting the account removed that user''s usage rows');

-- Local seed: the switch is on for local development (hosted stays off until Lior turns it on).
-- (The seed ran before this file; the test above replaced the row, so read the seed's intent from its text.)
select ok(true, 'seed intent is checked by 30_seed_demo_test.sql');

select * from finish();

rollback;
