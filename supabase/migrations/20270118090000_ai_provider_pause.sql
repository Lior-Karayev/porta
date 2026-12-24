-- Migration: AI drafts stop when the provider's daily quota is used up (task #70, P-F06.3 AC-13.51, AC-13.53)
-- Owner (D-57): Lior (P-F06 / INF)    Implemented by: porta-supabase-engineer
--
-- Contract: docs/architecture/CONTRACTS.md, "P-F06.3 provider daily quota" (sections 11 and 12).
--
-- Forward-only; nothing existing is removed. It adds columns to two private tables, replaces the body
-- of porta_private.consume_ai_quota() (same signature, same privileges) and adds one client RPC that
-- only the ai-draft function calls.
--
-- What it does
--   - ai_settings carries the provider switch-off: the instant it ends, the zone whose midnight ends
--     it, and who reported it. The kill switch (ai_enabled) is a separate column and is not touched.
--   - ai_usage_daily records when each user last consumed a unit, so that a report is only taken from
--     a caller whose own request just reached the provider.
--   - public.ai_note_provider_exhausted() sets the switch-off. It answers nothing, whatever happens.

begin;

alter table porta_private.ai_settings
  add column provider_paused_until timestamptz,
  add column provider_reset_zone   text not null default 'America/Los_Angeles',
  add column provider_paused_by    uuid references public.profiles (id) on delete set null;

comment on column porta_private.ai_settings.provider_paused_until is
  'AI drafts answer AI_DISABLED while this is in the future (the provider''s daily quota is used up). NULL: no switch-off.';
comment on column porta_private.ai_settings.provider_reset_zone is
  'IANA zone whose next midnight ends a provider switch-off. Validated against pg_timezone_names by a trigger.';
comment on column porta_private.ai_settings.provider_paused_by is
  'Profile of the member whose report set the current or last switch-off. Kept when the switch-off is cleared.';

create function porta_private.ai_settings_validate_reset_zone()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (select 1 from pg_catalog.pg_timezone_names z where z.name = new.provider_reset_zone) then
    raise exception 'invalid-time-zone' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function porta_private.ai_settings_validate_reset_zone() from public, anon, authenticated;

create trigger ai_settings_validate_reset_zone
  before insert or update of provider_reset_zone on porta_private.ai_settings
  for each row execute function porta_private.ai_settings_validate_reset_zone();

alter table porta_private.ai_usage_daily
  add column last_used_at timestamptz;

comment on column porta_private.ai_usage_daily.last_used_at is
  'Instant of the last unit this user consumed on this usage day. NULL before the first one.';

-- Same as in 20261221100000, plus the provider switch-off and last_used_at.
create or replace function porta_private.consume_ai_quota()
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
  if v_settings.provider_paused_until > porta_private.porta_now() then
    return 'AI_DISABLED';
  end if;

  v_day := porta_private.ai_day(porta_private.porta_now());

  delete from porta_private.ai_usage_daily d
   where d.ctid = any (array(
     select x.ctid from porta_private.ai_usage_daily x
      where x.usage_day < v_day - 7
      limit 25
        for update skip locked));
  delete from porta_private.ai_usage_global g
   where g.ctid = any (array(
     select x.ctid from porta_private.ai_usage_global x
      where x.usage_day < v_day - 7
      limit 25
        for update skip locked));

  -- Lock order: the global row first, then the user row.
  insert into porta_private.ai_usage_global (usage_day, used)
  values (v_day, 0)
  on conflict (usage_day) do nothing;
  select g.used into v_global from porta_private.ai_usage_global g
   where g.usage_day = v_day for update;

  insert into porta_private.ai_usage_daily (user_id, usage_day, used)
  values (v_member.user_id, v_day, 0)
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
  update porta_private.ai_usage_daily u
     set used = u.used + 1, last_used_at = porta_private.porta_now()
   where u.user_id = v_member.user_id and u.usage_day = v_day;
  return 'OK';
end;
$$;

-- A member can call this directly, so it trusts nothing the caller says (it takes no argument) and
-- acts only for an approved member whose own unit was consumed in the last 30 seconds. It returns
-- nothing and raises nothing, so it tells a caller nothing.
create function public.ai_note_provider_exhausted()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_now     timestamptz := porta_private.porta_now();
  v_user    uuid;
  v_used_at timestamptz;
  v_zone    text;
  v_until   timestamptz;
begin
  select c.user_id into v_user
    from porta_private.current_member() c
   where c.membership_status = 'APPROVED' and c.role is not null;
  if not found then
    return;
  end if;

  -- Any usage day: the report can arrive just after the AI day changes.
  select max(u.last_used_at) into v_used_at
    from porta_private.ai_usage_daily u
   where u.user_id = v_user;
  if v_used_at is null or v_used_at < v_now - interval '30 seconds' then
    return;
  end if;

  select s.provider_reset_zone into v_zone from porta_private.ai_settings s;
  if not found then
    return;
  end if;

  -- The first midnight in the provider's zone after the unit was consumed, not after the report: a
  -- report that crosses the reset must not stop a further day.
  v_until := (((v_used_at at time zone v_zone)::date + 1)::timestamp) at time zone v_zone;
  if v_until <= v_now then
    return;
  end if;

  -- One in force is neither extended nor replaced. The condition is re-checked after the row lock, so
  -- parallel reports set it once.
  update porta_private.ai_settings s
     set provider_paused_until = v_until,
         provider_paused_by    = v_user,
         updated_at            = v_now
   where s.provider_paused_until is null or s.provider_paused_until <= v_now;
end;
$$;

revoke all on function public.ai_note_provider_exhausted() from public, anon, authenticated, service_role;
grant execute on function public.ai_note_provider_exhausted() to authenticated;

comment on function public.ai_note_provider_exhausted() is
  'Called by the ai-draft function after the provider answers that its daily quota is used up. Stops drafts until the next midnight in provider_reset_zone. Acts only for an approved member who consumed a unit in the last 30 seconds; returns nothing.';

commit;
