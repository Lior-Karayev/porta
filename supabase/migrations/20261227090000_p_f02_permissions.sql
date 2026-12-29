-- Migration: permissions and their weekly rule, the tables of P-F02 (#85; E-04, E-06)
-- Owner (D-57): Daniel Benfusi (P-F02)
-- Design: docs/features/P-F02-permission-management.md sections 8.1 and 11.1;
--   docs/architecture/SUPABASE_SETUP_DECISIONS.md sections 5 (privileges) and 7 (request keys); D-66, D-67.
-- Depends on: 20261221034247_baseline_shared_schema.sql (profiles, communities, gates, porta_now()).
-- Used by: 20261228100000 invitations (P-F03.2, #94), access_events (P-F05.2, #92), the create RPCs (#86).
--   Its timestamp must stay earlier than theirs.
-- Rollback: forward-only. A corrective migration would remove both tables, recurrence_rules first; safe
--   only while no later migration references them (reviewed, not applied).
--
-- What this migration contains
--   1  public.permissions        one row per guest permission, one-time or recurring
--   2  public.recurrence_rules   the weekdays and daily hours of a recurring permission
--
-- What it does NOT contain: any function. Create, list and details are #86, suspend, resume and cancel are
-- #60, the counter is P-F04.3. The create RPC of #86 also writes the invitation, in the same transaction
-- (FD-02.18, C11).
--
-- The CHECKs below are the last line of defence. A client gets readable errors from the RPCs; these rules
-- stop server code from storing a badly formed permission. They do not check everything: the gate's state
-- and community, "not in the past", the order of the weekdays and "every recurring permission has a rule"
-- stay with the create RPC (CONTRACTS section 16.3).

begin;

-- 1. permissions ---------------------------------------------------------------------------------------
create table public.permissions (
  id                uuid        primary key default gen_random_uuid(),
  -- restrict: deleting an account or a community never silently deletes permissions. An account deletion
  -- cancels them first and keeps them, so that their links can show "cancelled" (NFR-10, Q-F032-3, #151).
  resident_id       uuid        not null references public.profiles (id)    on delete restrict,
  community_id      uuid        not null references public.communities (id) on delete restrict,
  gate_id           uuid        not null references public.gates (id)       on delete restrict,
  -- char_length counts Unicode code points, as Dart's runes.length does (PD-F02-22). The list is exactly
  -- what Dart's String.trim() removes (D-71, Q-7).
  guest_name        text        not null
                    check (char_length(guest_name) between 1 and 60
                           and guest_name = btrim(guest_name,
                             E'\u0009\u000A\u000B\u000C\u000D\u0020\u0085\u00A0\u1680'
                             '\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200A'
                             '\u2028\u2029\u202F\u205F\u3000\uFEFF')),
  type              text        not null check (type in ('ONE_TIME', 'RECURRING')),
  -- ONE_TIME: two instants, the end inclusive (PD-F02-6).
  valid_from        timestamptz null,
  valid_until       timestamptz null,
  -- RECURRING: two dates in the community's time zone, both inclusive (FD-02.07).
  start_date        date        null,
  end_date          date        null,
  max_openings      integer     not null,
  used_openings     integer     not null default 0,
  stored_status     text        not null default 'ACTIVE'
                    check (stored_status in ('ACTIVE', 'SUSPENDED', 'CANCELLED')),
  notify_on_entry   boolean     not null default true,
  -- The value sent with the create request; it never changes. notify_on_entry can change later, so a
  -- repeated create request is compared with this column instead (D-66). No default: a create that forgets
  -- it must fail, not store a wrong value.
  created_notify_on_entry boolean not null,
  created_via       text        not null default 'FORM' check (created_via in ('FORM', 'AI_DRAFT')),
  create_request_id text        not null check (create_request_id ~ '^[0-9a-f]{32}$'),
  created_at        timestamptz not null default porta_private.porta_now(),
  updated_at        timestamptz not null default porta_private.porta_now(),

  -- One permission per request key of a resident (FD-02.16). Two residents never collide.
  constraint permissions_request_key_uq unique (resident_id, create_request_id),
  -- Only the target of the foreign key of recurrence_rules, which needs both columns.
  constraint permissions_id_type_uq unique (id, type),
  constraint permissions_openings_range check (used_openings between 0 and max_openings),

  -- FR-06. The two instants are subtracted, so a clock change counts as the real hour it is (PD-F02-4).
  -- Every column is tested for null first: a CHECK that evaluates to null would let the row in.
  constraint permissions_one_time_shape check (
    type <> 'ONE_TIME'
    or (valid_from is not null and valid_until is not null
        and start_date is null and end_date is null
        and valid_until > valid_from
        and valid_until - valid_from <= interval '168 hours'
        and max_openings between 1 and 20)
  ),
  -- FR-07. At most 365 dates, both ends included.
  constraint permissions_recurring_shape check (
    type <> 'RECURRING'
    or (start_date is not null and end_date is not null
        and valid_from is null and valid_until is null
        and isfinite(start_date) and isfinite(end_date)
        and end_date >= start_date
        and end_date - start_date <= 364
        and max_openings between 1 and 500)
  )
);
-- The resident's list: own rows of the active community, newest first, then by id (FD-02.12).
create index permissions_resident_list_idx
  on public.permissions (resident_id, community_id, created_at desc, id desc);
create index permissions_community_idx on public.permissions (community_id);
create index permissions_gate_idx on public.permissions (gate_id);

alter table public.permissions enable row level security;
-- service_role too: Supabase grants it everything on a new table, but the Edge Functions call RPCs only.
revoke all on table public.permissions from public, anon, authenticated, service_role;

comment on table public.permissions is
  'P-F02 E-04: a guest permission at one gate. No client privilege, no policy: written and read only by SECURITY DEFINER functions. The status a resident sees is derived, not stored (FD-02.08).';
comment on column public.permissions.used_openings is
  'Openings granted so far. Only goes up, and only inside the gate-open transaction of P-F04 (FR-08).';
comment on column public.permissions.stored_status is
  'ACTIVE, SUSPENDED or CANCELLED. Scheduled, expired and exhausted are derived from the other columns.';
comment on column public.permissions.created_notify_on_entry is
  'D-66: notify_on_entry as sent in the create request, kept to recognise a repeated request. Never updated, never returned to a client.';
comment on column public.permissions.create_request_id is
  'D-67 SB-20: request key from porta_private.normalise_request_key(), 32 lowercase hex. For a draft it is the draft id (PD-F02-12).';

-- 2. recurrence_rules ----------------------------------------------------------------------------------
-- At most one rule per permission (the primary key), and only for a RECURRING one: permission_type can only
-- be 'RECURRING', and the foreign key demands a permission with that same id and type.
-- The opposite, "every recurring permission has a rule", is up to the create RPC, which writes both rows
-- in one transaction (#67).
create table public.recurrence_rules (
  permission_id   uuid       primary key,
  permission_type text       not null default 'RECURRING' check (permission_type = 'RECURRING'),
  -- ISO weekdays, Monday = 1 to Sunday = 7: compare with isodow, never with dow (FD-02.05).
  -- The create RPC sorts them and removes repeats; this CHECK does not.
  days_of_week    smallint[] not null
                  check (cardinality(days_of_week) between 1 and 7
                         and array_position(days_of_week, null) is null
                         and days_of_week <@ array[1, 2, 3, 4, 5, 6, 7]::smallint[]),
  -- Local wall-clock times: start inclusive, end exclusive, same day. The end may be 24:00 (PD-F02-14).
  start_time      time       not null,
  end_time        time       not null,
  constraint recurrence_rules_permission_fk foreign key (permission_id, permission_type)
    references public.permissions (id, type) on delete cascade,
  constraint recurrence_rules_window check (end_time > start_time),
  constraint recurrence_rules_whole_minutes check (
    extract(second from start_time) = 0 and extract(second from end_time) = 0)
);
alter table public.recurrence_rules enable row level security;
revoke all on table public.recurrence_rules from public, anon, authenticated, service_role;

comment on table public.recurrence_rules is
  'P-F02 E-06: weekdays and daily window of a RECURRING permission, in the community''s local time. No client privilege, no policy.';
comment on column public.recurrence_rules.days_of_week is
  'ISO weekdays 1 (Monday) to 7 (Sunday). The create RPC stores them sorted and without repeats.';

commit;
