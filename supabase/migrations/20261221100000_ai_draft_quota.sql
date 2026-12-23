-- Migration: AI draft authorization, daily quota and kill switch (INF #112; CONTRACTS.md section 11, K14; D-75; NFR-21)
-- Owner (D-57): Lior (P-F06 / INF)          Implemented by: porta-supabase-engineer
--
-- What this adds:
--   - porta_private.ai_settings: ONE row with the kill switch (ai_enabled) and the two daily limits (20 / 200).
--     The switch ships OFF: AI stays off until Lior has done the free-tier and region check (#111) and turns it on
--     with one SQL statement. Only Lior changes it (SQL editor or an admin script), never the app.
--   - porta_private.ai_usage_daily (per user and Asia/Jerusalem day) and ai_usage_global (per day): counts only,
--     no prompt text, no draft (NFR-09, P-F06.2 F062-6).
--   - porta_private.ai_day(), porta_private.consume_ai_quota() and the one client RPC public.ai_draft_authorize(),
--     called by the Edge Function ai-draft with the caller's JWT (never with the service-role key).
--
-- Codes: permission-not-allowed (not an approved member), then AI_DISABLED (kill switch off), AI_QUOTA_USER
-- (per-user cap), AI_QUOTA_GLOBAL (global cap). The three AI_ codes are UPPER_SNAKE as D-75 fixed them
-- (CONTRACTS.md 7.1). A refusal consumes nothing; a success consumes one unit and is never refunded.
--
-- Forward-only; nothing existing is removed or changed.

begin;

-- 1. Configuration: one row, kill switch OFF --------------------------------------------------------------
create table porta_private.ai_settings (
  singleton          boolean     primary key default true check (singleton),
  ai_enabled         boolean     not null default false,
  user_daily_limit   integer     not null default 20  check (user_daily_limit >= 1),
  global_daily_limit integer     not null default 200 check (global_daily_limit >= 1),
  updated_at         timestamptz not null default porta_private.porta_now()
);
alter table porta_private.ai_settings enable row level security;
revoke all on table porta_private.ai_settings from public, anon, authenticated;
insert into porta_private.ai_settings (singleton) values (true);

-- 2. Usage counters -----------------------------------------------------------------------------------------
-- A user's rows go with the profile (account deletion, NFR-10). The day is the Asia/Jerusalem calendar day.
create table porta_private.ai_usage_daily (
  user_id   uuid    not null references public.profiles (id) on delete cascade,
  usage_day date    not null,
  used      integer not null default 0 check (used >= 0),
  constraint ai_usage_daily_pkey primary key (user_id, usage_day)
);
create table porta_private.ai_usage_global (
  usage_day date    primary key,
  used      integer not null default 0 check (used >= 0)
);
alter table porta_private.ai_usage_daily enable row level security;
alter table porta_private.ai_usage_global enable row level security;
revoke all on table porta_private.ai_usage_daily from public, anon, authenticated;
revoke all on table porta_private.ai_usage_global from public, anon, authenticated;

-- 3. Helpers ------------------------------------------------------------------------------------------------
-- The calendar day of an instant in Asia/Jerusalem (K13): the counters start again at local midnight, DST included.
create function porta_private.ai_day(p_at timestamptz)
returns date
language sql
immutable
set search_path = ''
as $$
  select (p_at at time zone 'Asia/Jerusalem')::date;
$$;

-- Membership, kill switch, per-user cap, global cap, then both increments, in one transaction.
-- Returns OK or a code as data (it raises only permission-not-allowed, from require_approved_member());
-- public.ai_draft_authorize() turns a code into the failure. Lock order is always the global row first and the
-- user row second, so concurrent callers never deadlock and never exceed a cap: they queue on the global row
-- and each sees the committed counts of the one before. A missing settings row fails closed (AI_DISABLED).
create function porta_private.consume_ai_quota()
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_member   porta_private.membership := porta_private.require_approved_member();
  v_settings porta_private.ai_settings;
  v_day      date;
  v_global   integer;
  v_user     integer;
begin
  select s.* into v_settings from porta_private.ai_settings s;
  if not found or not v_settings.ai_enabled then
    return 'AI_DISABLED';
  end if;
  v_day := porta_private.ai_day(porta_private.porta_now());

  -- Usage older than a week is not needed any more; a few rows per call, so nothing needs a scheduler.
  delete from porta_private.ai_usage_daily d
   where d.ctid = any (array(
     select x.ctid from porta_private.ai_usage_daily x
      where x.usage_day < v_day - 7 limit 25 for update skip locked));
  delete from porta_private.ai_usage_global g
   where g.ctid = any (array(
     select x.ctid from porta_private.ai_usage_global x
      where x.usage_day < v_day - 7 limit 25 for update skip locked));

  insert into porta_private.ai_usage_global (usage_day, used) values (v_day, 0)
  on conflict (usage_day) do nothing;
  select g.used into v_global from porta_private.ai_usage_global g where g.usage_day = v_day for update;

  insert into porta_private.ai_usage_daily (user_id, usage_day, used) values (v_member.user_id, v_day, 0)
  on conflict (user_id, usage_day) do nothing;
  select u.used into v_user from porta_private.ai_usage_daily u
   where u.user_id = v_member.user_id and u.usage_day = v_day for update;

  if v_user >= v_settings.user_daily_limit then
    return 'AI_QUOTA_USER';
  end if;
  if v_global >= v_settings.global_daily_limit then
    return 'AI_QUOTA_GLOBAL';
  end if;

  update porta_private.ai_usage_global g set used = g.used + 1 where g.usage_day = v_day;
  update porta_private.ai_usage_daily u set used = u.used + 1
   where u.user_id = v_member.user_id and u.usage_day = v_day;
  return 'OK';
end;
$$;

-- 4. The one client RPC ---------------------------------------------------------------------------------------
-- Called by the Edge Function ai-draft with the caller's JWT. Success returns nothing and has consumed one unit;
-- a refusal raises the code (K11 form, message = code) and has consumed nothing.
create function public.ai_draft_authorize()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_code text := porta_private.consume_ai_quota();
begin
  if v_code = 'AI_DISABLED' then
    raise exception 'AI_DISABLED' using errcode = 'P0001';
  elsif v_code = 'AI_QUOTA_USER' then
    raise exception 'AI_QUOTA_USER' using errcode = 'P0001';
  elsif v_code = 'AI_QUOTA_GLOBAL' then
    raise exception 'AI_QUOTA_GLOBAL' using errcode = 'P0001';
  end if;
end;
$$;

-- 5. Privileges -----------------------------------------------------------------------------------------------
revoke all on function porta_private.ai_day(timestamptz) from public, anon, authenticated;
revoke all on function porta_private.consume_ai_quota() from public, anon, authenticated;
revoke all on function public.ai_draft_authorize() from public, anon, authenticated;
grant execute on function public.ai_draft_authorize() to authenticated;

comment on table porta_private.ai_settings is
  'INF #112: one row, the AI kill switch (ai_enabled, ships false) and the daily limits. Changed only by Lior.';
comment on function porta_private.consume_ai_quota() is
  'INF #112: approved member, kill switch, per-user and global daily caps, both increments or none; returns OK or an AI_ code as data.';
comment on function public.ai_draft_authorize() is
  'INF #112 / D-75: called by ai-draft with the caller JWT; consumes one unit or raises permission-not-allowed, AI_DISABLED, AI_QUOTA_USER or AI_QUOTA_GLOBAL.';

commit;
