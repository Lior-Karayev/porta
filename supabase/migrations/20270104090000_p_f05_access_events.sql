-- Migration: the activity log and the device tokens, the tables of P-F05 (#92; E-08, E-09)
-- Owner (D-57): Avishag Yonatan (P-F05)
-- Design: docs/features/P-F05.2-server-activity-log.md sections 8 and 11; the recording contract that Daniel
--   confirmed on #93; docs/architecture/CONTRACTS.md sections 9.6 and 18.
-- Depends on: 20261221034247 (profiles, communities, gates, porta_now(), normalise_request_key(),
--   require_approved_member()), 20261227090000 (permissions), 20261228100000 (invitations).
-- Used by: the gate transaction (P-F04.3), the rate limiter (P-F04.5), the push functions (P-F05.3).
-- Rollback: forward-only. A corrective migration would remove the functions and the two tables (reviewed,
--   not applied).
--
-- What this migration contains
--   1  public.access_events                          one row per gate request, or per minute of refused requests
--   2  porta_private.access_events_guard()           keeps the log append-only, also for the table owner
--   3  porta_private.record_gate_receipt(...)        } the only two functions that write the log; called by
--   4  porta_private.record_rate_limit_summary(...)  } P-F04 inside its own transaction
--   5  public.list_my_access_events(...)             the only client RPC: the caller's own history
--   6  public.device_tokens                          table only; its functions come with P-F05.3 (#65)
--
-- No IP address, nothing derived from one, and no invitation token is stored here (NFR-05, NFR-09).

begin;

-- 1. access_events -------------------------------------------------------------------------------------
-- The foreign keys have no cascade: removing a permission or an invitation never removes its history.
create table public.access_events (
  id                  uuid        primary key default gen_random_uuid(),
  kind                text        not null check (kind in ('RECEIPT', 'RATE_LIMIT_SUMMARY')),
  invitation_id       uuid        null references public.invitations (id),
  permission_id       uuid        null references public.permissions (id),
  community_id        uuid        null references public.communities (id),
  -- What the guest asked for. No foreign key on purpose: a guest can send any id, and the refusal of an
  -- unknown gate (GATE_NOT_ALLOWED) must still be recorded.
  requested_gate_id   uuid        null,
  request_id          text        null check (request_id ~ '^[0-9a-f]{32}$'),
  guest_name_snapshot text        null,
  occurred_at         timestamptz not null check (isfinite(occurred_at)),
  channel             text        not null check (channel in ('WEB', 'APP')),
  result              text        not null check (result in ('GRANTED', 'DENIED')),
  reason_code         text        null,
  remaining_after     integer     null check (remaining_after >= 0),
  attempt_count       integer     null check (attempt_count >= 1),

  -- One request and its answer. Every value is tested for null first: a CHECK that evaluates to null would
  -- let the row in.
  constraint access_events_receipt_shape check (
    kind <> 'RECEIPT'
    or (num_nulls(invitation_id, permission_id, community_id, requested_gate_id, request_id, guest_name_snapshot) = 0
        and attempt_count is null
        and ((result = 'GRANTED' and reason_code is null)
             or (result = 'DENIED' and reason_code is not null
                 and reason_code in ('NOT_STARTED', 'OUTSIDE_HOURS', 'SUSPENDED', 'GATE_INACTIVE', 'CANCELLED',
                                     'EXPIRED', 'EXHAUSTED', 'GATE_NOT_ALLOWED'))))
  ),
  -- The refused requests of one minute (CONTRACTS section 9.6): of one invitation, or of all invalid links
  -- together, and then without any link to a permission.
  constraint access_events_summary_shape check (
    kind <> 'RATE_LIMIT_SUMMARY'
    or (num_nulls(invitation_id, permission_id, community_id, requested_gate_id) in (0, 4)
        and num_nonnulls(request_id, guest_name_snapshot, remaining_after) = 0
        and attempt_count is not null
        -- Only the start of a clock minute: any other instant would make a row of every denial.
        and mod(extract(epoch from occurred_at), 60) = 0
        and result = 'DENIED'
        and reason_code is not null and reason_code = 'RATE_LIMITED')
  )
);
create unique index access_events_receipt_uq
  on public.access_events (invitation_id, request_id) where kind = 'RECEIPT';
create unique index access_events_summary_uq
  on public.access_events (invitation_id, occurred_at)
  where kind = 'RATE_LIMIT_SUMMARY' and invitation_id is not null;
create unique index access_events_invalid_link_summary_uq
  on public.access_events (occurred_at) where kind = 'RATE_LIMIT_SUMMARY' and invitation_id is null;
-- The history of S-06: the events of a permission, newest first, then by id.
create index access_events_history_idx
  on public.access_events (permission_id, occurred_at desc, id desc);

alter table public.access_events enable row level security;
-- service_role too: Supabase grants it everything on a new table, and nobody writes this one directly.
revoke all on table public.access_events from public, anon, authenticated, service_role;

comment on table public.access_events is
  'P-F05 E-08: the append-only activity log. No client privilege, no policy. Written only by porta_private.record_gate_receipt() and record_rate_limit_summary().';
comment on column public.access_events.requested_gate_id is
  'The gate the guest asked for, as sent. No foreign key: it may not exist.';
comment on column public.access_events.guest_name_snapshot is
  'The guest name when the request was made. Becomes ''deleted'' when the account of the resident is deleted (NFR-10).';
comment on column public.access_events.occurred_at is
  'Receipt: the instant of the decision. Summary: the start of the rate-limit window.';

-- 2. Append-only ---------------------------------------------------------------------------------------
-- Only three changes are possible: the attempt count of a summary goes up by exactly 1, the guest name of
-- a receipt becomes 'deleted', and an event that is at least 12 months old is removed (the purge, #151).
create function porta_private.access_events_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_allowed public.access_events;
begin
  if tg_op = 'UPDATE' then
    v_allowed := old;
    if old.kind = 'RATE_LIMIT_SUMMARY' then
      v_allowed.attempt_count := old.attempt_count + 1;
    else
      v_allowed.guest_name_snapshot := 'deleted';
    end if;
    if new is not distinct from v_allowed then
      return new;
    end if;
  elsif tg_op = 'DELETE' then
    if old.occurred_at <= porta_private.porta_now() - interval '12 months' then
      return old;
    end if;
  end if;
  -- Every other update or delete, and always the emptying of the whole table.
  raise exception 'activity-event-invalid' using errcode = 'P0001';
end;
$$;
revoke all on function porta_private.access_events_guard() from public, anon, authenticated, service_role;

create trigger access_events_guard_rows
  before update or delete on public.access_events
  for each row execute function porta_private.access_events_guard();
create trigger access_events_guard_table
  before truncate on public.access_events
  for each statement execute function porta_private.access_events_guard();

comment on function porta_private.access_events_guard() is
  'P-F05: refuses every change of the activity log except the three that the design allows (AC-06.21, AC-06.61).';

-- 3. record_gate_receipt -------------------------------------------------------------------------------
-- Runs in the caller's transaction, so the event and the opening are saved together or not at all.
-- A second receipt of the same request raises 23505 (unique_violation), which is passed on unchanged: the
-- gate transaction reads the stored answer then (P-F04 section 8.3, step 9).
create function porta_private.record_gate_receipt(
  p_invitation_id     uuid,
  p_requested_gate_id uuid,
  p_request_id        text,
  p_channel           text,
  p_result            text,
  p_reason_code       text,
  p_remaining_after   integer,
  p_occurred_at       timestamptz
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_request_id text := porta_private.normalise_request_key(p_request_id);
  v_event_id   uuid;
begin
  -- The community, the permission and the guest name come from the invitation, never from the caller.
  insert into public.access_events (kind, invitation_id, permission_id, community_id, requested_gate_id, request_id,
                                    guest_name_snapshot, occurred_at, channel, result, reason_code, remaining_after)
  select 'RECEIPT', i.id, p.id, p.community_id, p_requested_gate_id, v_request_id,
         p.guest_name, p_occurred_at, p_channel, p_result, p_reason_code, p_remaining_after
    from public.invitations i
    join public.permissions p on p.id = i.permission_id
   where i.id = p_invitation_id
  returning id into v_event_id;

  if v_event_id is null then
    raise exception 'activity-event-invalid' using errcode = 'P0001';
  end if;
  return v_event_id;
exception
  -- The rules are the constraints of the table; they are not repeated here.
  when check_violation or not_null_violation then
    raise exception 'activity-event-invalid' using errcode = 'P0001';
end;
$$;
revoke all on function porta_private.record_gate_receipt(uuid, uuid, text, text, text, text, integer, timestamptz)
  from public, anon, authenticated, service_role;

comment on function porta_private.record_gate_receipt(uuid, uuid, text, text, text, text, integer, timestamptz) is
  'P-F05: records one gate request and its answer in the caller''s transaction and returns the event id. Else 23505 for a repeated request, activity-event-invalid or invalid-request-key.';

-- 4. record_rate_limit_summary -------------------------------------------------------------------------
-- p_invitation_id is null for an invalid link. The first call of a window inserts the row, every further
-- call adds 1 in the same atomic statement, so no attempt is lost when many arrive together.
create function porta_private.record_rate_limit_summary(
  p_invitation_id uuid,
  p_channel       text,
  p_window_start  timestamptz
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if p_invitation_id is null then
    insert into public.access_events as e (kind, occurred_at, channel, result, reason_code, attempt_count)
    values ('RATE_LIMIT_SUMMARY', p_window_start, p_channel, 'DENIED', 'RATE_LIMITED', 1)
    on conflict (occurred_at) where kind = 'RATE_LIMIT_SUMMARY' and invitation_id is null
    do update set attempt_count = e.attempt_count + 1;
    return;
  end if;

  insert into public.access_events as e (kind, invitation_id, permission_id, community_id, requested_gate_id,
                                         occurred_at, channel, result, reason_code, attempt_count)
  select 'RATE_LIMIT_SUMMARY', i.id, p.id, p.community_id, p.gate_id,
         p_window_start, p_channel, 'DENIED', 'RATE_LIMITED', 1
    from public.invitations i
    join public.permissions p on p.id = i.permission_id
   where i.id = p_invitation_id
  on conflict (invitation_id, occurred_at) where kind = 'RATE_LIMIT_SUMMARY' and invitation_id is not null
  do update set attempt_count = e.attempt_count + 1;

  if not found then
    raise exception 'activity-event-invalid' using errcode = 'P0001';
  end if;
exception
  when check_violation or not_null_violation then
    raise exception 'activity-event-invalid' using errcode = 'P0001';
end;
$$;
revoke all on function porta_private.record_rate_limit_summary(uuid, text, timestamptz)
  from public, anon, authenticated, service_role;

comment on function porta_private.record_rate_limit_summary(uuid, text, timestamptz) is
  'P-F05: counts one rate-limited request in the row of its window, in the caller''s transaction (CONTRACTS section 9.6). Null invitation: the shared row of all invalid links.';

-- 5. list_my_access_events -----------------------------------------------------------------------------
-- Another resident's permission and an unknown one give the same empty list (AC-06.18). A row without a
-- permission (invalid links) never matches the join (AC-06.7).
create function public.list_my_access_events(p_permission_id uuid default null, p_result text default null)
returns table (
  id                  uuid,
  kind                text,
  community_id        uuid,
  permission_id       uuid,
  requested_gate_id   uuid,
  requested_gate_name text,
  guest_name_snapshot text,
  occurred_at         timestamptz,
  channel             text,
  result              text,
  reason_code         text,
  remaining_after     integer,
  attempt_count       integer
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
begin
  if p_result is not null and p_result not in ('GRANTED', 'DENIED') then
    raise exception 'activity-filter-invalid' using errcode = 'P0001';
  end if;

  return query
  select e.id, e.kind, e.community_id, e.permission_id, e.requested_gate_id, g.name, e.guest_name_snapshot,
         e.occurred_at, e.channel, e.result, e.reason_code, e.remaining_after, e.attempt_count
    from public.permissions p
    join public.access_events e on e.permission_id = p.id
    -- Active or not, but only a gate of the same community: a crafted id reveals no name.
    left join public.gates g on g.id = e.requested_gate_id and g.community_id = p.community_id
   where p.resident_id = v_member.user_id
     and p.community_id = v_member.community_id
     and (p_permission_id is null or p.id = p_permission_id)
     and (p_result is null or e.result = p_result)
   order by e.occurred_at desc, e.id desc
   limit 500;
end;
$$;
revoke all on function public.list_my_access_events(uuid, text) from public, anon, authenticated, service_role;
grant execute on function public.list_my_access_events(uuid, text) to authenticated;

comment on function public.list_my_access_events(uuid, text) is
  'Client RPC (authenticated, approved members). The events of the caller''s own permissions in their active community, newest first, at most 500. Else permission-not-allowed or activity-filter-invalid.';

-- 6. device_tokens -------------------------------------------------------------------------------------
-- cascade: for an account that is really deleted. A resident who has permissions is anonymised instead, so
-- the script of #151 deletes these rows itself (Q-32).
create table public.device_tokens (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles (id) on delete cascade,
  platform   text        not null check (platform = 'ANDROID'),
  push_token text        not null unique check (char_length(push_token) between 1 and 2048),
  updated_at timestamptz not null default porta_private.porta_now()
);
create index device_tokens_user_idx on public.device_tokens (user_id);
alter table public.device_tokens enable row level security;
revoke all on table public.device_tokens from public, anon, authenticated, service_role;

comment on table public.device_tokens is
  'P-F05 E-09: the phones that get entry notifications. No client privilege, no policy. Written only by the functions of P-F05.3.';

commit;
