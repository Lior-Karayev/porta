-- P-F05.3 #65, release condition RC2: a phone that was left without a proper sign-out stops getting pushes
-- (PRD P-F05.3 section 8 rule 8; CONTRACTS.md section 18.7).
--
-- A phone counts only while the session that registered it still exists, and only for 30 days after it last
-- registered. The app registers at every start, so a phone in use never reaches the limit. Both functions keep their
-- signature, answer and grants. register_device() also deletes the caller's own phones that are past the 30 days.

alter table public.device_tokens add column session_id uuid;

comment on column public.device_tokens.session_id is
  'The sign-in session (auth.sessions) that registered the phone last. Not a secret. No foreign key: deleting a session must not depend on this table.';

create or replace function public.register_device(p_push_token text, p_platform text)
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
  insert into public.device_tokens as d (user_id, platform, push_token, session_id)
  values (v_member.user_id, p_platform, p_push_token, nullif(auth.jwt() ->> 'session_id', '')::uuid)
  on conflict (push_token) do update
     set user_id = excluded.user_id, platform = excluded.platform, updated_at = excluded.updated_at,
         session_id = excluded.session_id
  returning d.id into v_device;

  -- A phone that no longer counts (30 days, as in entry_push_targets) is not kept.
  delete from public.device_tokens
   where user_id = v_member.user_id and updated_at <= porta_private.porta_now() - interval '30 days';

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

create or replace function public.entry_push_targets(p_event_id uuid)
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
    join auth.sessions s on s.id = d.session_id and s.user_id = d.user_id
   where e.id = p_event_id
     and e.kind = 'RECEIPT'
     and e.result = 'GRANTED'
     and r.notifications_enabled
     and p.notify_on_entry
     and d.updated_at > porta_private.porta_now() - interval '30 days'
   order by d.updated_at desc, d.id;
$$;

comment on function public.entry_push_targets(uuid) is
  'Server only (service_role). One row for each phone that gets a push about this granted entry; empty when none is due (PRD P-F05.3, rules 3 and 8).';
