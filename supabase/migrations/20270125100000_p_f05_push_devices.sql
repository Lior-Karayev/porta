-- P-F05.3 #65, slice 2 on the server: the phones that get entry notifications, and who gets one (FR-29, NFR-08;
-- PRD P-F05.3 sections 8 and 11; CONTRACTS section 18.7).
--
-- The table public.device_tokens exists since #92 without any privilege. These four functions are its only access:
--   register_device, unregister_device    client RPCs of the app
--   entry_push_targets, drop_device       server only, called by supabase/functions/_shared/entry_push.ts
-- A push token is never part of an error text, and no statement here can fail on a constraint that names it.

create function public.register_device(p_push_token text, p_platform text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
  v_device uuid;
begin
  -- Bytes, not characters: the value must fit the unique index.
  if p_push_token is null or octet_length(p_push_token) not between 1 and 2048
     or p_platform is distinct from 'ANDROID' then
    raise exception 'notification-device-invalid' using errcode = 'P0001';
  end if;

  -- One registration of a resident at a time, so that two together cannot pass the limit of 10.
  perform 1 from public.profiles p where p.id = v_member.user_id for no key update;

  -- A phone belongs to one account: the last one that registered it (rule 4).
  insert into public.device_tokens as d (user_id, platform, push_token)
  values (v_member.user_id, p_platform, p_push_token)
  on conflict (push_token) do update
     set user_id = excluded.user_id, platform = excluded.platform, updated_at = excluded.updated_at
  returning d.id into v_device;

  -- At most 10 phones: this one and the 9 that registered last.
  delete from public.device_tokens
   where user_id = v_member.user_id
     and id <> v_device
     and id not in (select o.id from public.device_tokens o
                     where o.user_id = v_member.user_id and o.id <> v_device
                     order by o.updated_at desc, o.id
                     limit 9);
end;
$$;
revoke all on function public.register_device(text, text) from public, anon, authenticated, service_role;
grant execute on function public.register_device(text, text) to authenticated;

comment on function public.register_device(text, text) is
  'Client RPC (authenticated, approved members). Registers this phone for the caller''s entry notifications, or moves it to them; at most 10 phones, the oldest is replaced. Else permission-not-allowed or notification-device-invalid.';

-- No membership check on purpose: a removed resident can still sign out cleanly.
create function public.unregister_device(p_push_token text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.profiles p where p.id = auth.uid()) then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  if p_push_token is null or octet_length(p_push_token) not between 1 and 2048 then
    raise exception 'notification-device-invalid' using errcode = 'P0001';
  end if;

  delete from public.device_tokens where push_token = p_push_token and user_id = auth.uid();
end;
$$;
revoke all on function public.unregister_device(text) from public, anon, authenticated, service_role;
grant execute on function public.unregister_device(text) to authenticated;

comment on function public.unregister_device(text) is
  'Client RPC (any signed-in user). Deletes the caller''s own registration of this phone; no answer tells whether it existed. Else permission-not-allowed or notification-device-invalid.';

-- Rule 3, read at sending time. The gate transaction has checked the opening itself.
create function public.entry_push_targets(p_event_id uuid)
returns table (
  push_token    text,
  guest_name    text,
  gate_name     text,
  permission_id uuid
)
language sql
stable
security definer
set search_path = ''
as $$
  select d.push_token, e.guest_name_snapshot, g.name, p.id
    from public.access_events e
    join public.permissions p on p.id = e.permission_id
    join public.gates g on g.id = p.gate_id
    join public.profiles r on r.id = p.resident_id and r.active_community_id = p.community_id
    join public.community_members m
      on m.user_id = r.id and m.community_id = p.community_id and m.status = 'APPROVED'
    join public.device_tokens d on d.user_id = r.id
   where e.id = p_event_id
     and e.kind = 'RECEIPT'
     and e.result = 'GRANTED'
     and r.notifications_enabled
     and p.notify_on_entry
   order by d.updated_at desc, d.id;
$$;
revoke all on function public.entry_push_targets(uuid) from public, anon, authenticated, service_role;
grant execute on function public.entry_push_targets(uuid) to service_role;

comment on function public.entry_push_targets(uuid) is
  'Server only (service_role). One row for each phone that gets a push about this granted entry; empty when none is due (PRD P-F05.3, rule 3).';

create function public.drop_device(p_push_token text)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  delete from public.device_tokens where push_token = p_push_token;
$$;
revoke all on function public.drop_device(text) from public, anon, authenticated, service_role;
grant execute on function public.drop_device(text) to service_role;

comment on function public.drop_device(text) is
  'Server only (service_role). Deletes a registration that Firebase reports as UNREGISTERED (PRD P-F05.3, rule 5).';
