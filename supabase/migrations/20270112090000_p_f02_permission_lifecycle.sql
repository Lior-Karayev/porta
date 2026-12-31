-- Migration: suspend, resume and cancel a one-time permission on the server (P-F02.3 slice 1, #60)
-- Owner (D-57): Daniel Benfusi (P-F02)
-- Design: docs/features/P-F02.3-server-permission-lifecycle.md sections 8 and 11; CONTRACTS.md section 16.5.
-- Depends on: 20261221034247 (membership helpers, porta_now), 20261227090000 (tables),
--   20261229090000 (permission_status, permission_view). It uses nothing of a later-dated migration.
-- Rollback: forward-only. A corrective migration would remove the functions; no table or column is changed.
--
-- What this migration contains
--   1  porta_private.lifecycle_target     which stored status an action leads to, or that it is refused
--   2  porta_private.change_lifecycle     the steps the three actions share
--   3  public.suspend_permission, public.resume_permission, public.cancel_permission

begin;

-- 1. The transitions (FD-02.10) ------------------------------------------------------------------------------
-- The answer is the stored status after the action. The same value as before means "nothing to do", which is a
-- success. Null means "refused". Suspend looks at the status of this moment, resume at the stored one, cancel at
-- neither. The same table as in the local repository of the app; both are tested with the "transitions" cases of
-- test/fixtures/permission_rule_vectors.json.
create function porta_private.lifecycle_target(p_action text, p_stored_status text, p_status text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case p_action
    when 'SUSPEND' then case when p_status in ('ACTIVE', 'SCHEDULED', 'SUSPENDED') then 'SUSPENDED' end
    when 'RESUME'  then case when p_stored_status in ('ACTIVE', 'SUSPENDED') then 'ACTIVE' end
    when 'CANCEL'  then 'CANCELLED'
  end;
$$;
revoke all on function porta_private.lifecycle_target(text, text, text)
  from public, anon, authenticated, service_role;
comment on function porta_private.lifecycle_target(text, text, text) is
  'P-F02 FD-02.10: the stored status after SUSPEND, RESUME or CANCEL; null when the action is refused.';

-- 2. The shared steps ----------------------------------------------------------------------------------------
-- The order matters: the role, the caller's own permission with a row lock, the clock, the decision, the change.
-- The clock is read after the lock. A call that had to wait for another one therefore decides with the time and
-- the status of the moment it goes on, not of the moment it was sent.
create function porta_private.change_lifecycle(
  p_member        porta_private.membership,
  p_permission_id uuid,
  p_action        text)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_permission public.permissions;
  v_at         timestamptz;
  v_target     text;
begin
  -- The same callers as get_permission() (PD-F02-23). "is distinct from" also refuses a missing role.
  if p_member.role is distinct from 'RESIDENT' then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;

  -- One refusal for a permission of somebody else, of an earlier community, of nobody, or a recurring one (until
  -- P-F02.4). "no key update" is enough, because the key does not change, and rows that point to this permission
  -- can still be inserted. Only this row is locked (lock order: P-F04 section 8.3).
  select p.* into v_permission
  from public.permissions p
  where p.id = p_permission_id
    and p.resident_id = p_member.user_id
    and p.community_id = p_member.community_id
    and p.type = 'ONE_TIME'
  for no key update;
  if not found then
    raise exception 'permission-not-found' using errcode = 'P0001';
  end if;

  v_at := porta_private.porta_now();
  v_target := porta_private.lifecycle_target(p_action, v_permission.stored_status,
    porta_private.permission_status(v_permission.stored_status, v_permission.valid_from, v_permission.valid_until,
      v_permission.used_openings, v_permission.max_openings, v_at));
  if v_target is null then
    raise exception 'permission-invalid-transition' using errcode = 'P0001';
  end if;

  -- Only a real change is written, so a repeated action leaves updated_at as it is.
  if v_target <> v_permission.stored_status then
    update public.permissions
       set stored_status = v_target, updated_at = v_at
     where id = v_permission.id
    returning * into v_permission;
  end if;
  return porta_private.permission_view(v_permission, v_at);
end;
$$;
revoke all on function porta_private.change_lifecycle(porta_private.membership, uuid, text)
  from public, anon, authenticated, service_role;
comment on function porta_private.change_lifecycle(porta_private.membership, uuid, text) is
  'P-F02.3: the shared steps of suspend_permission, resume_permission and cancel_permission. Called by them only.';

-- 3. Client functions ----------------------------------------------------------------------------------------
create function public.suspend_permission(p_permission_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
begin
  return porta_private.change_lifecycle(v_member, p_permission_id, 'SUSPEND');
end;
$$;
revoke all on function public.suspend_permission(uuid) from public, anon, authenticated, service_role;
grant execute on function public.suspend_permission(uuid) to authenticated;
comment on function public.suspend_permission(uuid) is
  'Client RPC (authenticated, approved residents). Suspends one of the caller''s own one-time permissions and returns its permission view. Else permission-not-allowed, permission-not-found or permission-invalid-transition.';

create function public.resume_permission(p_permission_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
begin
  return porta_private.change_lifecycle(v_member, p_permission_id, 'RESUME');
end;
$$;
revoke all on function public.resume_permission(uuid) from public, anon, authenticated, service_role;
grant execute on function public.resume_permission(uuid) to authenticated;
comment on function public.resume_permission(uuid) is
  'Client RPC (authenticated, approved residents). Resumes one of the caller''s own one-time permissions and returns its permission view. Else permission-not-allowed, permission-not-found or permission-invalid-transition.';

create function public.cancel_permission(p_permission_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
begin
  return porta_private.change_lifecycle(v_member, p_permission_id, 'CANCEL');
end;
$$;
revoke all on function public.cancel_permission(uuid) from public, anon, authenticated, service_role;
grant execute on function public.cancel_permission(uuid) to authenticated;
comment on function public.cancel_permission(uuid) is
  'Client RPC (authenticated, approved residents). Cancels one of the caller''s own one-time permissions for good and returns its permission view. Else permission-not-allowed or permission-not-found.';

commit;
