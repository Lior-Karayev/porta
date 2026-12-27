-- Migration: one-time permissions on the server: create, list and details (P-F02.2, #86)
-- Owner (D-57): Daniel Benfusi (P-F02)
-- Design: docs/features/P-F02.2-server-backed-one-time-permissions.md sections 8 and 11; CONTRACTS.md section 16.
-- Depends on: 20261221034247 (membership helpers, porta_now, normalise_request_key), 20261227090000 (tables),
--   20261228100000 (create_invitation). It uses nothing of a later-dated migration, so a release may stop here.
-- Rollback: forward-only. A corrective migration would remove the functions; no table or row is changed.
--
-- What this migration contains
--   1  porta_private.dart_trim               the trim of the app, for names
--   2  porta_private.one_time_input_is_valid the rules of the form, repeated by the server
--   3  porta_private.permission_status       the status at one instant
--   4  porta_private.permission_view         what a client sees of a permission
--   5  public.create_one_time_permission, public.list_my_permissions, public.get_permission
--
-- The time is always a parameter of the helpers (FD-02.17). The client functions read porta_now() once, so
-- everything in one answer belongs to the same instant, and the tests can choose the instant.
--
-- Recurring permissions come with P-F02.4. Until then no function creates one, and these functions read
-- ONE_TIME rows only, so that a recurring row could never be shown with a wrong status.

begin;

-- 1. The app's trim ------------------------------------------------------------------------------------------
-- The same characters as the CHECK of permissions.guest_name (D-71, Q-7).
create function porta_private.dart_trim(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.btrim(p_text,
    E'\u0009\u000A\u000B\u000C\u000D\u0020\u0085\u00A0\u1680'
    '\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200A'
    '\u2028\u2029\u202F\u205F\u3000\uFEFF');
$$;
revoke all on function porta_private.dart_trim(text) from public, anon, authenticated, service_role;
comment on function porta_private.dart_trim(text) is
  'P-F02: removes exactly what String.trim() of Dart removes (D-71).';

-- 2. The input rules (FD-02.04) ------------------------------------------------------------------------------
-- False for any null. The gate is not here: it needs a lock and is checked by the create function.
-- The 1096 days refuse a mistyped year; the calendar of the app ends about two years ahead. The length is
-- checked as end minus 168 hours, and only for a near end: subtracting two extreme dates would be an error.
create function porta_private.one_time_input_is_valid(
  p_guest_name   text,
  p_valid_from   timestamptz,
  p_valid_until  timestamptz,
  p_max_openings integer,
  p_at           timestamptz)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    pg_catalog.char_length(porta_private.dart_trim(p_guest_name)) between 1 and 60
    and p_valid_until > p_valid_from
    and p_valid_until > p_at
    and case when p_valid_until <= p_at + interval '1096 days'
             then p_valid_from >= p_valid_until - interval '168 hours'
             else false end
    and p_max_openings between 1 and 20, false);
$$;
revoke all on function porta_private.one_time_input_is_valid(text, timestamptz, timestamptz, integer, timestamptz)
  from public, anon, authenticated, service_role;
comment on function porta_private.one_time_input_is_valid(text, timestamptz, timestamptz, integer, timestamptz) is
  'P-F02 FD-02.04: whether a one-time permission with these values may be created at the instant p_at.';

-- 3. The status at one instant (FR-13, FD-02.08) -------------------------------------------------------------
-- The first match wins, in the order of Master Diagram 2. The end is inclusive: at exactly valid_until the
-- permission is still active (PD-F02-6). The same rules as derivePermissionStatus() in the app.
create function porta_private.permission_status(
  p_stored_status text,
  p_valid_from    timestamptz,
  p_valid_until   timestamptz,
  p_used_openings integer,
  p_max_openings  integer,
  p_at            timestamptz)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when p_stored_status <> 'ACTIVE'       then p_stored_status
    when p_at > p_valid_until              then 'EXPIRED'
    when p_used_openings >= p_max_openings then 'EXHAUSTED'
    when p_at < p_valid_from               then 'SCHEDULED'
    else 'ACTIVE'
  end;
$$;
revoke all on function porta_private.permission_status(text, timestamptz, timestamptz, integer, integer, timestamptz)
  from public, anon, authenticated, service_role;
comment on function porta_private.permission_status(text, timestamptz, timestamptz, integer, integer, timestamptz) is
  'P-F02 FD-02.08: ACTIVE, SCHEDULED, SUSPENDED, EXPIRED, EXHAUSTED or CANCELLED of a one-time permission at the instant p_at.';

-- 4. What a client sees (FD-02.17) ---------------------------------------------------------------------------
-- One definition for the three client functions. Every column of the table is here except
-- created_notify_on_entry, which is for the server only (D-66).
create function porta_private.permission_view(p_permission public.permissions, p_at timestamptz)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_status text := porta_private.permission_status(p_permission.stored_status, p_permission.valid_from,
    p_permission.valid_until, p_permission.used_openings, p_permission.max_openings, p_at);
  -- Only a permission that is active or still to come has a window (FD-02.09).
  v_has_window boolean := v_status in ('ACTIVE', 'SCHEDULED');
begin
  return pg_catalog.jsonb_build_object(
    'id',                 p_permission.id,
    'resident_id',        p_permission.resident_id,
    'community_id',       p_permission.community_id,
    'gate_id',            p_permission.gate_id,
    'guest_name',         p_permission.guest_name,
    'type',               p_permission.type,
    'valid_from',         p_permission.valid_from,
    'valid_until',        p_permission.valid_until,
    'max_openings',       p_permission.max_openings,
    'used_openings',      p_permission.used_openings,
    'stored_status',      p_permission.stored_status,
    'notify_on_entry',    p_permission.notify_on_entry,
    'created_via',        p_permission.created_via,
    'create_request_id',  p_permission.create_request_id,
    'created_at',         p_permission.created_at,
    'updated_at',         p_permission.updated_at,
    'status',             v_status,
    'next_window_start',  case when v_has_window then p_permission.valid_from end,
    'next_window_end',    case when v_has_window then p_permission.valid_until end,
    'remaining_openings', p_permission.max_openings - p_permission.used_openings,
    'server_time',        p_at);
end;
$$;
revoke all on function porta_private.permission_view(public.permissions, timestamptz)
  from public, anon, authenticated, service_role;
comment on function porta_private.permission_view(public.permissions, timestamptz) is
  'P-F02 FD-02.17: a permission with its status, window, remaining openings and server time, all for the instant p_at.';

-- 5. Client functions ----------------------------------------------------------------------------------------
-- Each one is for an approved RESIDENT. The community and the owner come from the session (FD-02.01). An
-- administrator is refused like any other caller (PD-F02-23, decided by Lior on 26 Dec 2026).

-- create_one_time_permission(): the order matters.
--   1. who is calling   2. the request key   3. is it a repeat?   4. the rules   5. permission and invitation
-- A repeat is recognised before the rules are checked: the answer to a lost request must still arrive after the
-- period has ended or the gate was turned off.
create function public.create_one_time_permission(
  p_create_request_id text,
  p_guest_name        text,
  p_gate_id           uuid,
  p_valid_from        timestamptz,
  p_valid_until       timestamptz,
  p_max_openings      integer,
  p_notify_on_entry   boolean,
  p_created_via       text,
  p_from_draft        boolean)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_member     porta_private.membership := porta_private.require_approved_member();
  v_at         timestamptz := porta_private.porta_now();
  v_guest_name text := porta_private.dart_trim(p_guest_name);
  v_key        text;
  v_permission public.permissions;
begin
  if v_member.role <> 'RESIDENT' then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  v_key := porta_private.normalise_request_key(p_create_request_id);

  select p.* into v_permission
  from public.permissions p
  where p.resident_id = v_member.user_id and p.create_request_id = v_key;

  if not found then
    if not porta_private.one_time_input_is_valid(p_guest_name, p_valid_from, p_valid_until, p_max_openings, v_at)
       or p_notify_on_entry is null
       or p_created_via is null or p_created_via not in ('FORM', 'AI_DRAFT') then
      raise exception 'permission-invalid' using errcode = 'P0001';
    end if;
    -- The lock keeps the gate as it is until this transaction ends, so it cannot be turned off in between.
    perform 1
    from public.gates g
    where g.id = p_gate_id and g.community_id = v_member.community_id and g.is_active
    for share;
    if not found then
      raise exception 'permission-invalid' using errcode = 'P0001';
    end if;

    -- Two identical requests at the same time: the unique key lets one insert. The other waits here, inserts
    -- nothing, and goes on as a repeat.
    insert into public.permissions (
      resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until, max_openings,
      notify_on_entry, created_notify_on_entry, created_via, create_request_id, created_at, updated_at)
    values (
      v_member.user_id, v_member.community_id, p_gate_id, v_guest_name, 'ONE_TIME', p_valid_from, p_valid_until,
      p_max_openings, p_notify_on_entry, p_notify_on_entry, p_created_via, v_key, v_at, v_at)
    on conflict (resident_id, create_request_id) do nothing
    returning * into v_permission;

    if found then
      -- An error in here undoes the permission too: both exist, or neither (FD-02.18).
      perform porta_private.create_invitation(v_permission.id);
      return porta_private.permission_view(v_permission, v_at);
    end if;

    select p.* into v_permission
    from public.permissions p
    where p.resident_id = v_member.user_id and p.create_request_id = v_key;
  end if;

  -- A repeat (D-66). The stored columns are compared with the request; for the notification the value of the
  -- first request counts, because the current one can change. A draft is turned into a permission only once,
  -- so for a draft the first permission is the answer, whatever the values (PD-F02-12).
  -- Never answered: a permission of another community of the caller, or one that is not one-time.
  if v_permission.community_id <> v_member.community_id
     or v_permission.type <> 'ONE_TIME'
     or (not coalesce(p_from_draft, false)
         and (v_permission.guest_name, v_permission.gate_id, v_permission.valid_from, v_permission.valid_until,
              v_permission.max_openings, v_permission.created_notify_on_entry, v_permission.created_via)
             is distinct from
             (v_guest_name, p_gate_id, p_valid_from, p_valid_until,
              p_max_openings, p_notify_on_entry, p_created_via)) then
    raise exception 'permission-request-reused' using errcode = 'P0001';
  end if;
  return porta_private.permission_view(v_permission, v_at);
end;
$$;
revoke all on function public.create_one_time_permission(
  text, text, uuid, timestamptz, timestamptz, integer, boolean, text, boolean)
  from public, anon, authenticated, service_role;
grant execute on function public.create_one_time_permission(
  text, text, uuid, timestamptz, timestamptz, integer, boolean, text, boolean) to authenticated;
comment on function public.create_one_time_permission(
  text, text, uuid, timestamptz, timestamptz, integer, boolean, text, boolean) is
  'Client RPC (authenticated, approved residents). Creates a one-time permission and its invitation, or returns the one this request key already created. Else permission-not-allowed, invalid-request-key, permission-invalid or permission-request-reused.';

-- list_my_permissions(): a JSON array, newest first, then by id (FD-02.12). Empty when there are none.
create function public.list_my_permissions()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
  v_at     timestamptz := porta_private.porta_now();
begin
  if v_member.role <> 'RESIDENT' then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  return (
    select coalesce(
      pg_catalog.jsonb_agg(porta_private.permission_view(p, v_at) order by p.created_at desc, p.id desc), '[]')
    from public.permissions p
    where p.resident_id = v_member.user_id
      and p.community_id = v_member.community_id
      and p.type = 'ONE_TIME');
end;
$$;
revoke all on function public.list_my_permissions() from public, anon, authenticated, service_role;
grant execute on function public.list_my_permissions() to authenticated;
comment on function public.list_my_permissions() is
  'Client RPC (authenticated, approved residents). The caller''s own one-time permissions in their active community, as a JSON array of permission views. Else permission-not-allowed.';

-- get_permission(): one refusal for a permission of somebody else, of an earlier community of the caller, or of
-- nobody, so the caller cannot learn whether it exists.
create function public.get_permission(p_permission_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member     porta_private.membership := porta_private.require_approved_member();
  v_permission public.permissions;
begin
  if v_member.role <> 'RESIDENT' then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  select p.* into v_permission
  from public.permissions p
  where p.id = p_permission_id
    and p.resident_id = v_member.user_id
    and p.community_id = v_member.community_id
    and p.type = 'ONE_TIME';
  if not found then
    raise exception 'permission-not-found' using errcode = 'P0001';
  end if;
  return porta_private.permission_view(v_permission, porta_private.porta_now());
end;
$$;
revoke all on function public.get_permission(uuid) from public, anon, authenticated, service_role;
grant execute on function public.get_permission(uuid) to authenticated;
comment on function public.get_permission(uuid) is
  'Client RPC (authenticated, approved residents). One of the caller''s own one-time permissions in their active community, as a permission view. Else permission-not-allowed or permission-not-found.';

commit;
