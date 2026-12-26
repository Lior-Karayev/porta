-- P-F05.4 #71, slice 1: the global switch for entry notifications (FR-29, D-66; PRD P-F05.4 sections 8 and 11).
--
-- The column public.profiles.notifications_enabled exists since #194 without any client privilege. These two
-- functions are the only way in which the app reads or changes it (CONTRACTS section 5.1). Both take the user from
-- the session and have no user parameter, so nobody can name another person's switch. The push sender (P-F05.3)
-- reads the column itself.

create function public.get_entry_notifications()
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
begin
  return (select p.notifications_enabled from public.profiles p where p.id = v_member.user_id);
end;
$$;
revoke all on function public.get_entry_notifications() from public, anon, authenticated, service_role;
grant execute on function public.get_entry_notifications() to authenticated;

comment on function public.get_entry_notifications() is
  'Client RPC (authenticated, approved members). The caller''s own global switch for entry notifications. Else permission-not-allowed.';

create function public.set_entry_notifications(p_on boolean)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
  v_stored boolean;
begin
  if p_on is null then
    raise exception 'notification-setting-invalid' using errcode = 'P0001';
  end if;

  update public.profiles
     set notifications_enabled = p_on
   where id = v_member.user_id
  returning notifications_enabled into v_stored;
  return v_stored;
end;
$$;
revoke all on function public.set_entry_notifications(boolean) from public, anon, authenticated, service_role;
grant execute on function public.set_entry_notifications(boolean) to authenticated;

comment on function public.set_entry_notifications(boolean) is
  'Client RPC (authenticated, approved members). Stores the caller''s own global switch for entry notifications and returns the stored value. Else permission-not-allowed or notification-setting-invalid.';
