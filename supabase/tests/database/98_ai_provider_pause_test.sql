-- P-F06.3 #70: AI drafts stop when the provider's daily quota is used up (CONTRACTS.md, "P-F06.3 provider
-- daily quota"; AC-13.51, AC-13.53).
--
-- What this file proves:
--   1. Structure and privileges: the new columns, the default zone, the zone check, and that only
--      authenticated may call public.ai_note_provider_exhausted().
--   2. Who a report is taken from: an approved member whose own unit was consumed in the last 30 seconds,
--      whatever the usage day. Everyone else changes nothing, and every caller gets the same empty answer.
--   3. The switch-off: it ends at the first midnight in the provider's zone after the consumed unit (23 and
--      25 hour days included), drafts answer AI_DISABLED and consume nothing until then, one in force is
--      neither extended nor replaced, and the documented clear statement ends it.
-- The clock is replaced as in 93_ai_quota_test.sql; everything is rolled back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(58);

create or replace function porta_private.porta_now() returns timestamptz language sql stable set search_path = '' as
  $$ select pg_catalog.current_setting('zz.now')::timestamptz $$;
select set_config('zz.now', '2026-12-21 10:00:00+00', true);

create function pg_temp.at(p_instant timestamptz) returns void language sql as $$
  select set_config('zz.now', p_instant::text, true);
$$;
create function pg_temp.as_user(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims',
    case when p_user is null then '' else json_build_object('sub', p_user, 'role', 'authenticated')::text end, true);
$$;
create function pg_temp.u(p_n text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000000000' || p_n)::uuid
$$;
create function pg_temp.draft(p_n text) returns void language plpgsql as $$
begin
  perform pg_temp.as_user(pg_temp.u(p_n));
  perform public.ai_draft_authorize();
end;
$$;
create function pg_temp.report(p_n text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(case when p_n is null then null else pg_temp.u(p_n) end);
  return public.ai_note_provider_exhausted()::text;
end;
$$;
create function pg_temp.paused_until() returns timestamptz language sql as $$
  select provider_paused_until from porta_private.ai_settings
$$;
create function pg_temp.paused_by() returns uuid language sql as $$
  select provider_paused_by from porta_private.ai_settings
$$;
-- The statement of the runbook (supabase/README.md).
create function pg_temp.clear() returns void language sql as $$
  update porta_private.ai_settings set provider_paused_until = null, updated_at = porta_private.porta_now();
$$;

-- Fixtures: approved 21..23, pending 24, no membership 25, rejected 26, removed 27 -------------------------------
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.u(n), 'authenticated', 'authenticated', 'ap' || n || '@example.test',
       jsonb_build_object('full_name', 'AI Pause ' || n)
  from unnest(array['21', '22', '23', '24', '25', '26', '27']) n;
insert into public.communities (id, name, time_zone, join_code)
values ('00000000-0000-4000-8000-00000000c0a2', 'AI Pause Community', 'Asia/Jerusalem', 'APAPAPAPAP');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select '00000000-0000-4000-8000-00000000c0a2', pg_temp.u(n), 'RESIDENT',
       case n when '24' then 'PENDING' when '26' then 'REJECTED' when '27' then 'REMOVED' else 'APPROVED' end,
       case when n = '24' then null else now() end
  from unnest(array['21', '22', '23', '24', '26', '27']) n;
update public.profiles set active_community_id = '00000000-0000-4000-8000-00000000c0a2'
 where id in (select pg_temp.u(n) from unnest(array['21', '22', '23', '24', '26', '27']) n);
update porta_private.ai_settings set ai_enabled = true;

-- 1. Structure and privileges ---------------------------------------------------------------------------------
select has_column('porta_private', 'ai_settings', 'provider_paused_until', 'ai_settings.provider_paused_until exists');
select has_column('porta_private', 'ai_usage_daily', 'last_used_at', 'ai_usage_daily.last_used_at exists');
select is((select provider_reset_zone from porta_private.ai_settings), 'America/Los_Angeles', 'the provider resets at Pacific midnight by default');
select throws_ok($$update porta_private.ai_settings set provider_reset_zone = 'Mars/Olympus'$$, 'P0001', 'invalid-time-zone', 'an unknown zone name is refused');
select throws_ok($$update porta_private.ai_settings set provider_reset_zone = 'ABC5'$$, 'P0001', 'invalid-time-zone', 'a POSIX offset string is not a zone name');
select is_definer('public', 'ai_note_provider_exhausted', array[]::text[], 'the report RPC is SECURITY DEFINER');
select function_returns('public', 'ai_note_provider_exhausted', array[]::text[], 'void', 'the report RPC returns nothing');
select function_privs_are('public', 'ai_note_provider_exhausted', array[]::text[], 'authenticated', array['EXECUTE'], 'authenticated can execute the report RPC');
select function_privs_are('public', 'ai_note_provider_exhausted', array[]::text[], 'anon', array[]::text[], 'anon cannot execute the report RPC');
select function_privs_are('public', 'ai_note_provider_exhausted', array[]::text[], 'service_role', array[]::text[], 'service_role cannot execute the report RPC');
select is((select p.proconfig @> array['search_path=""'] from pg_proc p where p.oid = 'public.ai_note_provider_exhausted()'::regprocedure),
  true, 'the report RPC pins search_path to empty');

-- 2. Who a report is taken from -------------------------------------------------------------------------------
select is(pg_temp.report('21'), '', 'a member who consumed nothing gets the empty answer');
select is(pg_temp.paused_until(), null, 'and changes nothing');
select lives_ok($$select pg_temp.draft('21')$$, 'member 21 consumes a unit at 10:00:00');
select is(pg_temp.report('22') || pg_temp.report('24') || pg_temp.report('25') || pg_temp.report(null), '',
  'another member, a pending one, a non-member and no user all get the empty answer');
select is(pg_temp.paused_until(), null, 'and none of them changes anything');

-- The same callers, each with a unit consumed this very instant (written directly: the draft RPC refuses them),
-- so that only the membership check stands between their report and the switch-off.
insert into porta_private.ai_usage_daily (user_id, usage_day, used, last_used_at)
select pg_temp.u(n), porta_private.ai_day(porta_private.porta_now()), 1, porta_private.porta_now()
  from unnest(array['24', '25', '26', '27']) n;
select is(pg_temp.report('24'), '', 'a pending member with a unit this instant gets the empty answer');
select is(pg_temp.paused_until(), null, 'and changes nothing');
select is(pg_temp.report('25'), '', 'a user with no membership and a unit this instant gets the empty answer');
select is(pg_temp.paused_until(), null, 'and changes nothing');
select is(pg_temp.report('26'), '', 'a rejected member with a unit this instant gets the empty answer');
select is(pg_temp.paused_until(), null, 'and changes nothing');
select is(pg_temp.report('27'), '', 'a removed member with a unit this instant gets the empty answer');
select is(pg_temp.paused_until(), null, 'and changes nothing');
select is(pg_temp.report('99') || coalesce(pg_temp.paused_until()::text, 'none'), 'none',
  'a signed-in user without a profile gets the empty answer and changes nothing');
-- Control: the same unit counts once its owner is approved. A removed member goes back through PENDING, and an
-- approval names who decided (the membership guard, CONTRACTS 14.6).
update public.community_members set status = 'PENDING', decided_at = null where user_id = pg_temp.u('27');
update public.community_members set status = 'APPROVED', decided_by = pg_temp.u('21'), decided_at = now()
 where user_id = pg_temp.u('27');
select pg_temp.report('27');
select is(pg_temp.paused_by(), pg_temp.u('27'), 'the same unit is taken once its owner is an approved member');
select pg_temp.clear();
delete from porta_private.ai_usage_daily where user_id in (select pg_temp.u(n) from unnest(array['24', '25', '26', '27']) n);
select pg_temp.at('2026-12-21 10:00:31+00');
select is(pg_temp.report('21'), '', '31 seconds after the unit: the empty answer');
select is(pg_temp.paused_until(), null, 'and nothing changes');

-- 3. The switch-off ---------------------------------------------------------------------------------------------
select pg_temp.at('2026-12-21 10:00:30+00');
select is(pg_temp.report('21'), '', '30 seconds after the unit: the same empty answer');
select is(pg_temp.paused_until(), '2026-12-22 08:00:00+00'::timestamptz, 'drafts stop until the next Pacific midnight');
select is(pg_temp.paused_by(), pg_temp.u('21'), 'the reporter is recorded');
select is((select updated_at from porta_private.ai_settings), '2026-12-21 10:00:30+00'::timestamptz,
  'and updated_at is the instant of the report');
select throws_ok($$select pg_temp.draft('22')$$, 'P0001', 'AI_DISABLED', 'another member gets AI_DISABLED');
select is((select coalesce(sum(used), 0)::int from porta_private.ai_usage_daily where user_id = pg_temp.u('22'))
          || '/' || (select used::text from porta_private.ai_usage_global where usage_day = '2026-12-21'),
  '0/1', 'the refused request consumes nothing, neither the user nor the community count');
select throws_ok($$select pg_temp.draft('24')$$, 'P0001', 'permission-not-allowed', 'membership is checked before the switch-off');
update porta_private.ai_settings set user_daily_limit = 1;
select throws_ok($$select pg_temp.draft('21')$$, 'P0001', 'AI_DISABLED', 'the switch-off is answered before the user cap');
update porta_private.ai_settings set user_daily_limit = 20, global_daily_limit = 1;
select throws_ok($$select pg_temp.draft('22')$$, 'P0001', 'AI_DISABLED', 'and before the community cap');
update porta_private.ai_settings set global_daily_limit = 200;
update porta_private.ai_settings set ai_enabled = false;
update porta_private.ai_settings set ai_enabled = true;
select throws_ok($$select pg_temp.draft('22')$$, 'P0001', 'AI_DISABLED', 'turning the kill switch off and on does not clear it');

update porta_private.ai_settings set provider_paused_until = '2026-12-21 11:00:00+00', provider_paused_by = pg_temp.u('22');
select is(pg_temp.report('21'), '', 'a report while a switch-off is in force gets the empty answer');
select is(pg_temp.paused_until(), '2026-12-21 11:00:00+00'::timestamptz, 'and does not extend it');
select is(pg_temp.paused_by(), pg_temp.u('22'), 'or replace who set it');

update porta_private.ai_settings set provider_paused_until = '2026-12-22 08:00:00+00';
select pg_temp.at('2026-12-22 07:59:59+00');
select throws_ok($$select pg_temp.draft('22')$$, 'P0001', 'AI_DISABLED', 'one second before the end: still off');
select pg_temp.at('2026-12-22 08:00:00+00');
select lives_ok($$select pg_temp.draft('22')$$, 'at that instant AI works again');
select is(pg_temp.report('22'), '', 'a report after an ended switch-off');
select is(pg_temp.paused_until(), '2026-12-23 08:00:00+00'::timestamptz, 'replaces it: a unit at midnight itself belongs to the day that starts');

select pg_temp.clear();
select is(pg_temp.paused_until(), null, 'the runbook statement ends the switch-off');
select is(pg_temp.paused_by(), pg_temp.u('22'), 'and keeps who had set it');
select lives_ok($$select pg_temp.draft('23')$$, 'drafts work again after the clear');

-- The report crosses the provider's reset: the quota it saw is already new.
select pg_temp.at('2026-12-23 07:59:50+00');
select pg_temp.draft('21');
select pg_temp.at('2026-12-23 08:00:05+00');
select pg_temp.report('21');
select is(pg_temp.paused_until(), null, 'a report that crosses the reset does not stop a further day');

-- The report arrives after the AI usage day (Asia/Jerusalem) has changed.
select pg_temp.at('2026-12-23 21:59:50+00');
select pg_temp.draft('21');
select pg_temp.at('2026-12-23 22:00:10+00');
select pg_temp.report('21');
select is(pg_temp.paused_until(), '2026-12-24 08:00:00+00'::timestamptz, 'a unit of the previous usage day still counts for the report');
select pg_temp.clear();

-- 23 and 25 hour days in the provider's zone.
select pg_temp.at('2027-03-14 08:00:10+00');
select pg_temp.draft('21');
select pg_temp.report('21');
select is(pg_temp.paused_until(), '2027-03-15 07:00:00+00'::timestamptz, 'spring forward: the next Pacific midnight is 23 hours after the last one');
select pg_temp.clear();

-- A summer instant: the provider's zone is at UTC-7.
select pg_temp.at('2027-07-15 10:00:00+00');
select pg_temp.draft('21');
select pg_temp.report('21');
select is(pg_temp.paused_until(), '2027-07-16 07:00:00+00'::timestamptz, 'in summer the next Pacific midnight is at 07:00 UTC');
select pg_temp.clear();

select pg_temp.at('2027-11-07 07:00:10+00');
select pg_temp.draft('21');
select pg_temp.report('21');
select is(pg_temp.paused_until(), '2027-11-08 08:00:00+00'::timestamptz, 'fall back: it is 25 hours after the last one');
select pg_temp.clear();

update porta_private.ai_settings set provider_reset_zone = 'Asia/Jerusalem';
select pg_temp.at('2027-11-10 10:00:00+00');
select pg_temp.draft('21');
select pg_temp.report('21');
select is(pg_temp.paused_until(), '2027-11-10 22:00:00+00'::timestamptz, 'the zone is a setting: Jerusalem midnight');
select pg_temp.clear();

-- The reporter's account is deleted: the switch-off stays.
select pg_temp.at('2027-11-12 10:00:00+00');
select pg_temp.draft('23');
select pg_temp.report('23');
delete from auth.users where id = pg_temp.u('23');
select is(pg_temp.paused_by(), null, 'deleting the reporter clears provider_paused_by');
select is(pg_temp.paused_until(), '2027-11-12 22:00:00+00'::timestamptz, 'and leaves the switch-off in force');

-- 4. As the client roles ----------------------------------------------------------------------------------------
select pg_temp.as_user(pg_temp.u('21'));
set local role authenticated;
select lives_ok($$select public.ai_note_provider_exhausted()$$, 'a signed-in caller can call the report RPC');
set local role anon;
select throws_ok($$select public.ai_note_provider_exhausted()$$, '42501', null, 'anon is refused by privilege');
reset role;

select * from finish();
rollback;
