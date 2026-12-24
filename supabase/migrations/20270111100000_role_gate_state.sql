-- Migration: gate state and server-function privileges (P-F01.4, task #66; CONTRACTS.md section 15, K6)
-- Owner (D-57): Lior (P-F01 / shared schema)          Implemented by: porta-supabase-engineer
-- Depends on: 20261221034247 (baseline), 20261221100000 (ai_draft_authorize).
--
-- What this adds:
--   - porta_private.gate_state(community, gate): the one definition of an active gate (section 15.3), offered to the
--     feature owners. No client role and not service_role can execute it.
--   - service_role loses EXECUTE on the four earlier client RPCs, and on every function created in public from now on
--     by default (section 15.2): a client RPC is for authenticated only.
--   - porta_private.require_approved_member() also refuses a membership without a role (AC-10.28), as require_admin()
--     already does.
--
-- Forward-only. No table, column or row is changed.

begin;

-- 1. Gate state (section 15.3) ------------------------------------------------------------------------------
-- A gate of another community answers like an unknown id, so nothing about it is revealed. The function reads no
-- caller identity and takes no lock: a caller that needs the answer to hold locks the gate row first.
create function porta_private.gate_state(p_community_id uuid, p_gate_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select case when g.is_active then 'ACTIVE' else 'INACTIVE' end
       from public.gates g
      where g.community_id = p_community_id and g.id = p_gate_id),
    'NOT_FOUND');
$$;
revoke all on function porta_private.gate_state(uuid, uuid) from public, anon, authenticated, service_role;
comment on function porta_private.gate_state(uuid, uuid) is
  'P-F01.4 (CONTRACTS.md 15.3): ACTIVE, INACTIVE or NOT_FOUND (another community, unknown id or null). Internal.';

-- 2. Client RPCs are not server functions (section 15.2) ----------------------------------------------------
revoke execute on function
  public.get_my_session(),
  public.get_community_context(),
  public.list_active_gates(),
  public.ai_draft_authorize()
from service_role;

-- A server-only function states its grant in its own migration.
alter default privileges for role postgres in schema public revoke execute on functions from service_role;

-- F014-9 / AC-10.28: a missing role is never a pass. The column is NOT NULL, so this changes nothing for stored data;
-- create or replace keeps the owner and the revokes of the baseline.
create or replace function porta_private.require_approved_member()
returns porta_private.membership
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership;
begin
  select c.* into v_member
  from porta_private.current_member() c
  where c.membership_status = 'APPROVED' and c.role is not null;
  if not found then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  return v_member;
end;
$$;

commit;
