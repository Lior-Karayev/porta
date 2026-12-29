-- P-F05.4 #71, slice 2: the entry-notification switch of one permission (FR-29, PD-F02-18; PRD P-F05.4 sections 8
-- and 11; P-F02 FD-02.13).
--
-- The column public.permissions.notify_on_entry exists since #85 and gets its first value from
-- create_one_time_permission(). This function is the only way to change it afterwards. The push sender (P-F05.3)
-- reads the column itself.

create function public.set_notify_on_entry(p_permission_id uuid, p_on boolean)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_member     porta_private.membership := porta_private.require_approved_member();
  v_permission public.permissions;
  v_at         timestamptz;
begin
  -- The same callers as get_permission(): approved residents (PD-F02-23).
  if v_member.role <> 'RESIDENT' then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  if p_on is null then
    raise exception 'permission-invalid' using errcode = 'P0001';
  end if;

  -- The lock keeps the status as it is until this transaction ends, so the permission cannot be cancelled between
  -- the check and the change. One refusal for a permission of somebody else, of an earlier community, or of nobody.
  select p.* into v_permission
  from public.permissions p
  where p.id = p_permission_id
    and p.resident_id = v_member.user_id
    and p.community_id = v_member.community_id
    and p.type = 'ONE_TIME'
  for update;
  if not found then
    raise exception 'permission-not-found' using errcode = 'P0001';
  end if;
  if v_permission.stored_status = 'CANCELLED' then
    raise exception 'permission-invalid-transition' using errcode = 'P0001';
  end if;

  v_at := porta_private.porta_now();
  -- The value it already has changes nothing, updated_at included (CONTRACTS section 16.3).
  -- created_notify_on_entry stays: a repeated create request is compared with it (D-66).
  if v_permission.notify_on_entry <> p_on then
    update public.permissions
       set notify_on_entry = p_on, updated_at = v_at
     where id = v_permission.id
    returning * into v_permission;
  end if;
  return porta_private.permission_view(v_permission, v_at);
end;
$$;
revoke all on function public.set_notify_on_entry(uuid, boolean) from public, anon, authenticated, service_role;
grant execute on function public.set_notify_on_entry(uuid, boolean) to authenticated;

comment on function public.set_notify_on_entry(uuid, boolean) is
  'Client RPC (authenticated, approved residents). Turns the entry notification of one of the caller''s own one-time permissions on or off and returns its permission view. Else permission-not-allowed, permission-invalid, permission-not-found or permission-invalid-transition.';
