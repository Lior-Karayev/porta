-- Migration: what a guest sees behind an invitation link (P-F04.2 server slice, #59; D-63, D-64)
-- Owner (D-57): Daniel Benfusi (P-F04)
-- Design: docs/features/P-F04.2-guest-invitation-page-in-the.md sections 8 and 11;
--   the order of the checks: Master Diagram 3 and docs/features/P-F04-guest-access-simulated-gate.md section 8.2.
-- Depends on: 20261228100000 (invitations), 20261229090000 (permission_status).
-- Rollback: forward-only. A corrective migration would remove the two functions (reviewed, not applied).
--
-- What this migration contains
--   1  porta_private.guest_access_state(...)   the one decision, shared with the gate request of P-F04.3
--   2  public.get_invitation_status(text)      the answer for the page; the Edge Function invitation-status only
-- No table, column or trigger. Nothing here writes (FD-04.02, AC-08.32).

begin;

-- 1. The decision -----------------------------------------------------------------------------------------
-- The first failing check wins; the numbers are those of Master Diagram 3:
--   2 cancelled  3 suspended  4 the owner is no approved member  5 not started  6 ended  8 gate  9 openings
-- Check 1 (is the link known?) is the caller's. The first half of check 8 (is it the gate of this permission?)
-- exists only in a gate request: there a wrong gate comes before GATE_INACTIVE, EXHAUSTED and READY (P-F04.3).
-- permission_status() gives everything but the owner and the gate. Its order differs in one place: it says
-- EXHAUSTED before SCHEDULED, but for a guest the start time comes first, so that is asked here.
--
-- Only one-time permissions are on the server now; check 7 (the weekly hours) comes with P-F02.4 (Q-F042-1).
-- Until then a recurring permission has no answer (null, "could not check" on the page), never a wrong one.
create function porta_private.guest_access_state(
  p_permission        public.permissions,
  p_owner_is_approved boolean,
  p_gate_is_active    boolean,
  p_at                timestamptz)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_status text;
begin
  if p_permission.type is distinct from 'ONE_TIME' then
    return null;
  end if;
  v_status := porta_private.permission_status(p_permission.stored_status, p_permission.valid_from,
    p_permission.valid_until, p_permission.used_openings, p_permission.max_openings, p_at);
  return case
    when v_status in ('CANCELLED', 'SUSPENDED')  then v_status
    when p_owner_is_approved is not true         then 'SUSPENDED'
    when v_status = 'EXPIRED'                    then 'EXPIRED'
    when p_at < p_permission.valid_from          then 'NOT_STARTED'
    when p_gate_is_active is not true            then 'GATE_INACTIVE'
    when v_status = 'EXHAUSTED'                  then 'EXHAUSTED'
    else 'READY'
  end;
end;
$$;
revoke all on function porta_private.guest_access_state(public.permissions, boolean, boolean, timestamptz)
  from public, anon, authenticated, service_role;
comment on function porta_private.guest_access_state(public.permissions, boolean, boolean, timestamptz) is
  'P-F04 §8.2: READY, or the first reason a guest cannot enter at the instant p_at. Checks 2 to 9 of Master Diagram 3 without the requested gate. Null for a recurring permission, until P-F02.4.';

-- 2. The answer for the page --------------------------------------------------------------------------------
-- Every digest that finds nothing gives the same answer, null and badly formed ones too (FD-04.17). The answer
-- has no ID of the permission or the invitation and nothing about the resident (NFR-09).
create function public.get_invitation_status(p_token_digest text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_at         timestamptz := porta_private.porta_now();
  v_permission public.permissions;
  v_community  public.communities;
  v_gate       public.gates;
  v_approved   boolean;
  v_state      text;
begin
  select p.* into v_permission
    from public.invitations i
    join public.permissions p on p.id = i.permission_id
   where i.token_digest = p_token_digest;
  if not found then
    return pg_catalog.jsonb_build_object('state', 'INVALID_LINK', 'serverTime', v_at);
  end if;

  select c.* into v_community from public.communities c where c.id = v_permission.community_id;
  select g.* into v_gate from public.gates g where g.id = v_permission.gate_id;
  v_approved := exists (
    select 1 from public.community_members m
     where m.community_id = v_permission.community_id
       and m.user_id = v_permission.resident_id
       and m.status = 'APPROVED');
  v_state := porta_private.guest_access_state(v_permission, v_approved, v_gate.is_active, v_at);
  if v_state is null then
    return null;
  end if;

  return pg_catalog.jsonb_build_object(
      'state',             v_state,
      'serverTime',        v_at,
      'communityName',     v_community.name,
      'timeZone',          v_community.time_zone,
      'guestName',         v_permission.guest_name,
      'gate',              pg_catalog.jsonb_build_object(
                             'id', v_gate.id, 'name', v_gate.name, 'active', v_gate.is_active),
      'validFrom',         v_permission.valid_from,
      'validUntil',        v_permission.valid_until,
      'remainingOpenings', v_permission.max_openings - v_permission.used_openings)
    || case when v_state = 'NOT_STARTED'
         then pg_catalog.jsonb_build_object(
                'nextWindowStart', v_permission.valid_from, 'nextWindowEnd', v_permission.valid_until)
         else '{}'::jsonb end;
end;
$$;
revoke all on function public.get_invitation_status(text) from public, anon, authenticated, service_role;
grant execute on function public.get_invitation_status(text) to service_role;
comment on function public.get_invitation_status(text) is
  'P-F04.2, server only: the state of the invitation with this token digest (D-64) and what W-01 shows. Called by the Edge Function invitation-status. Writes nothing.';

commit;
