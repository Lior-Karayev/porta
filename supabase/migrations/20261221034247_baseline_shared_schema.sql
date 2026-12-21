-- Migration: baseline shared schema (INF.1 #75; D-67 SB-16..SB-20, D-71, D-57)
-- Owner (D-57): Lior shared infrastructure and schema (Database & Supabase Engineer)
-- Design: docs/architecture/SUPABASE_SHARED_SCHEMA_PROPOSAL.md sections 2 and 5.2 (steps 0b to 4);
--   docs/architecture/SUPABASE_SETUP_DECISIONS.md sections 4 (SB-07 helpers), 5 (privilege model), 10.
-- Depends on: 20260101000000_porta_private_invitation_token_helpers.sql (creates schema porta_private).
-- Rollback: forward-only. A corrective migration would drop the objects below in reverse order; safe
--   only while no feature migration references them (reviewed, not applied).
--
-- What this migration contains
--   0b  default-privilege baseline, porta_private.porta_now(), porta_private.normalise_request_key()
--   1   public.profiles (+ sign-up trigger on auth.users)
--   2   public.communities (+ time-zone trigger), public.gates
--   3   public.community_members, then profiles.active_community_id composite foreign key
--   4   porta_private.current_member(), require_approved_member(), require_admin(), and the read-only
--       client RPCs get_my_session(), get_community_context(), list_active_gates()
--
-- What it deliberately does NOT contain (later tasks, no feature logic here, D-57)
--   - join_community, cancel_join, list_pending_members, decide_member and the membership transition
--     trigger (proposal section 3, step 6; SB-23 is still open). No client role can write any shared
--     table, and no function writes community_members yet, so nothing needs the trigger today.
--   - seed data (task #76), the error-code registry (#77), rate limiting, AI quota.
--   - any P-F02..P-F05 table or RPC.
--
-- Access model (D-67 SB-18 option A): RLS is ENABLED on all four tables with NO policy, and anon and
-- authenticated hold NO table privilege. Everything a client reads goes through the SECURITY DEFINER
-- RPCs below. RLS is a second line of defence only: the definer functions run as postgres, which has
-- BYPASSRLS on Supabase, so the guarantee for the logic inside them is the privilege baseline and the
-- catch-all pgTAP tests (supabase/tests/database/20_*, 21_*).
--
-- Error convention (SETUP_DECISIONS section 4, item 5): every raised failure is
--   raise exception '<failure-code>' using errcode = 'P0001'
-- Codes used here: permission-not-allowed, invalid-request-key, invalid-time-zone.

begin;

-- 0b. Default privileges -----------------------------------------------------------------------------
-- PostgreSQL grants EXECUTE on every new function to PUBLIC, and Supabase grants new tables, sequences
-- and functions in "public" to anon, authenticated and service_role. Revoke both, once, for objects the
-- migration owner (postgres) creates from now on (issue #123 direction; SETUP_DECISIONS section 5,
-- rule 5). A schema-scoped revoke cannot remove the global PUBLIC default, so there are two kinds of
-- statement. These defaults are a convenience: every object below ALSO revokes explicitly.
alter default privileges for role postgres revoke execute on functions from public;
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke execute on functions from anon, authenticated;

-- Server clock. Plain clock_timestamp(): no branch, no setting lookup, no test hook (P-F04 section 13.1).
-- pgTAP files replace it inside their own rolled-back transaction when they need a fixed clock.
create function porta_private.porta_now()
returns timestamptz
language sql
volatile
set search_path = ''
as $$
  select pg_catalog.clock_timestamp();
$$;

-- Request-key normaliser (SB-20 B-prime). The app sends 128-bit hex; a hyphenated UUID is accepted too.
-- Result: 32 lowercase hex characters. Exactly two input shapes (case-insensitive); anything else,
-- NULL included, raises invalid-request-key, so a NOT NULL violation (23502) never reaches a client.
create function porta_private.normalise_request_key(p_key text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_key text := pg_catalog.lower(p_key);
begin
  if v_key is not null
     and (v_key ~ '^[0-9a-f]{32}$'
          or v_key ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') then
    return pg_catalog.replace(v_key, '-', '');
  end if;
  raise exception 'invalid-request-key' using errcode = 'P0001';
end;
$$;

-- 1. profiles ----------------------------------------------------------------------------------------
-- One row per Supabase Auth user. Holds only what is about the person. The composite foreign key of
-- active_community_id is added after community_members exists (the two tables reference each other).
create table public.profiles (
  id                  uuid        primary key references auth.users (id) on delete cascade,
  full_name           text        not null
                      check (char_length(btrim(full_name)) between 1 and 80),
  active_community_id uuid        null,
  created_at          timestamptz not null default porta_private.porta_now(),
  constraint profiles_full_name_trimmed check (full_name = btrim(full_name))
);
alter table public.profiles enable row level security;
revoke all on table public.profiles from public, anon, authenticated;

comment on table public.profiles is
  'D-67 SB-16: one row per auth user (id = auth.uid()). Person data only; membership is community_members. No client privilege, no policy: read through get_my_session().';
comment on column public.profiles.full_name is
  'Trimmed, 1 to 80 characters (the app rule of P-F01.1; C7). Written only by the sign-up trigger (SB-19).';
comment on column public.profiles.active_community_id is
  'D-67 SB-17: the user''s active membership. Composite FK to community_members (MATCH SIMPLE: null allowed). The server derives the community from it, never from a client parameter.';

-- Sign-up trigger (SB-19): writes id and full_name only. Every other metadata value is ignored, so a
-- crafted signUp(data: {role: ..., community_id: ...}) has no effect. It must stay trivial: if it
-- raises, sign-up fails for everyone. A missing or out-of-bounds name makes the insert violate the
-- table constraints, and Auth returns a generic database error (the backstop for a client that
-- bypasses the adapter's own validation).
create function porta_private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, pg_catalog.btrim(new.raw_user_meta_data ->> 'full_name'));
  return new;
end;
$$;
revoke all on function porta_private.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function porta_private.handle_new_user();

-- 2. communities and gates ----------------------------------------------------------------------------
create table public.communities (
  id         uuid        primary key default gen_random_uuid(),
  name       text        not null check (char_length(btrim(name)) between 2 and 80 and name = btrim(name)),
  time_zone  text        not null,
  join_code  text        not null unique check (join_code ~ '^[A-Z0-9]{10,12}$'),
  created_at timestamptz not null default porta_private.porta_now()
);
alter table public.communities enable row level security;
revoke all on table public.communities from public, anon, authenticated;

comment on table public.communities is
  'D-67 SB-16: a community (building or neighbourhood). Created only by the setup script (A-11); no RPC creates or edits one. No client privilege, no policy.';
comment on column public.communities.time_zone is
  'IANA name, for example Asia/Jerusalem. Validated against pg_timezone_names by a trigger (a CHECK cannot query a view).';
comment on column public.communities.join_code is
  'Never granted to a client and never returned by an RPC except the admin join-code RPC. 10 to 12 characters from A-Z0-9, generated by the setup script with a CSPRNG (proposal F9).';

create function porta_private.communities_validate_time_zone()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (select 1 from pg_catalog.pg_timezone_names z where z.name = new.time_zone) then
    raise exception 'invalid-time-zone' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke all on function porta_private.communities_validate_time_zone() from public, anon, authenticated;

create trigger communities_validate_time_zone
  before insert or update of time_zone on public.communities
  for each row execute function porta_private.communities_validate_time_zone();

create table public.gates (
  id           uuid        primary key default gen_random_uuid(),
  community_id uuid        not null references public.communities (id) on delete restrict,
  name         text        not null check (char_length(name) between 2 and 40 and name = btrim(name)),
  is_active    boolean     not null default true,
  created_at   timestamptz not null default porta_private.porta_now()
);
create unique index gates_community_name_uq on public.gates (community_id, lower(name));
alter table public.gates enable row level security;
revoke all on table public.gates from public, anon, authenticated;

comment on table public.gates is
  'D-67 SB-16 / FR-04: a gate of a community. Name 2 to 40 characters, unique per community (case-insensitive). Created only by the setup script. No client privilege, no policy: read through list_active_gates().';

-- 3. community_members, then the profiles foreign key --------------------------------------------------
create table public.community_members (
  community_id uuid        not null references public.communities (id) on delete restrict,
  user_id      uuid        not null references public.profiles (id)    on delete cascade,
  role         text        not null default 'RESIDENT' check (role in ('RESIDENT', 'ADMIN')),
  status       text        not null default 'PENDING'
               check (status in ('PENDING', 'APPROVED', 'REJECTED', 'REMOVED')),
  requested_at timestamptz not null default porta_private.porta_now(),
  decided_by   uuid        null references public.profiles (id) on delete set null,
  decided_at   timestamptz null,
  primary key (community_id, user_id),
  -- decided_by is NOT required here: the transition trigger (later task) requires it on the move into
  -- APPROVED or REJECTED, and the on-delete-set-null action must be able to clear it afterwards.
  constraint members_decision_consistent check (
    (status = 'PENDING' and decided_at is null and decided_by is null)
    or (status <> 'PENDING' and decided_at is not null)
  )
);
create index community_members_user_idx on public.community_members (user_id);
create index community_members_decided_by_idx on public.community_members (decided_by);
alter table public.community_members enable row level security;
revoke all on table public.community_members from public, anon, authenticated;

comment on table public.community_members is
  'D-67 SB-16: membership of a user in a community with role, status and who/when decided. No row = no membership (NONE). Written only by RPCs and the setup script. No client privilege, no policy.';
comment on column public.community_members.role is
  'RESIDENT or ADMIN. ADMIN is set only by the setup script (D-31); no RPC writes role.';
comment on column public.community_members.status is
  'PENDING, APPROVED, REJECTED or REMOVED (state machine: proposal section 3).';

alter table public.profiles
  add constraint profiles_active_membership_fk
  foreign key (active_community_id, id)
  references public.community_members (community_id, user_id)
  on delete set null (active_community_id);

-- 4. Membership helpers (SB-07 contracts; proposal 2.4) ---------------------------------------------------
-- All in porta_private: executable by no client role, and anon and authenticated have no USAGE on the
-- schema. Each returns (user_id, community_id, role, membership_status) for auth.uid()'s ACTIVE membership.
create type porta_private.membership as (
  user_id           uuid,
  community_id      uuid,
  role              text,
  membership_status text
);
revoke all on type porta_private.membership from public, anon, authenticated;

-- current_member(): zero rows when there is no active membership; otherwise the row with its status,
-- whatever it is. Never raises. NOT an authorisation check: only get_my_session() and the two helpers
-- below call it.
create function porta_private.current_member()
returns setof porta_private.membership
language sql
stable
security definer
set search_path = ''
as $$
  select m.user_id, m.community_id, m.role, m.status
  from public.profiles p
  join public.community_members m
    on m.community_id = p.active_community_id and m.user_id = p.id
  where p.id = auth.uid();
$$;

-- require_approved_member(): the row for an APPROVED member, otherwise raises permission-not-allowed
-- (no membership, PENDING, REJECTED, REMOVED, or no signed-in user). Every feature RPC calls it as its
-- first statement; community and owner come from it, never from a parameter.
create function porta_private.require_approved_member()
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
  where c.membership_status = 'APPROVED';
  if not found then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  return v_member;
end;
$$;

-- require_admin(): as above, and role must be ADMIN. A status other than APPROVED is refused first, so a
-- removed administrator keeps no authority.
create function porta_private.require_admin()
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
  where c.membership_status = 'APPROVED' and c.role = 'ADMIN';
  if not found then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  return v_member;
end;
$$;

revoke all on function porta_private.porta_now() from public, anon, authenticated;
revoke all on function porta_private.normalise_request_key(text) from public, anon, authenticated;
revoke all on function porta_private.current_member() from public, anon, authenticated;
revoke all on function porta_private.require_approved_member() from public, anon, authenticated;
revoke all on function porta_private.require_admin() from public, anon, authenticated;

comment on function porta_private.porta_now() is
  'Server clock (clock_timestamp()). The only time source for server-written columns.';
comment on function porta_private.normalise_request_key(text) is
  'SB-20 B-prime: 32 hex or hyphenated UUID, any case -> 32 lowercase hex; anything else (NULL included) raises invalid-request-key.';
comment on function porta_private.current_member() is
  'SB-07: active membership of auth.uid(); zero rows when none; never raises; never an authorisation check.';
comment on function porta_private.require_approved_member() is
  'SB-07: the APPROVED active membership of auth.uid(), else raises permission-not-allowed. First statement of every feature RPC.';
comment on function porta_private.require_admin() is
  'SB-07: as require_approved_member() and role = ADMIN, else raises permission-not-allowed.';

-- 4b. Read-only client RPCs ---------------------------------------------------------------------------
-- SECURITY DEFINER, search_path pinned, EXECUTE for authenticated only.

-- get_my_session(): the signed-in user's profile and active membership. Never raises for a missing or
-- non-approved membership. membership_status is NONE (and community_id, role are null) when there is no
-- active membership. Zero rows only if no profile exists for the caller (no session).
create function public.get_my_session()
returns table (
  user_id           uuid,
  full_name         text,
  community_id      uuid,
  role              text,
  membership_status text
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.full_name, m.community_id, m.role, coalesce(m.membership_status, 'NONE')
  from public.profiles p
  left join porta_private.current_member() m on m.user_id = p.id
  where p.id = auth.uid();
$$;

-- get_community_context(): id, name and time zone of the caller's community. Approved members only.
-- The helper is called in the declare block, before any query, so the refusal does not depend on the plan
-- (a SQL function with the helper in a FROM clause could skip it when the other side is empty).
-- Never returns join_code.
create function public.get_community_context()
returns table (
  id        uuid,
  name      text,
  time_zone text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
begin
  return query
    select c.id, c.name, c.time_zone
    from public.communities c
    where c.id = v_member.community_id;
end;
$$;

-- list_active_gates(): the active gates of the caller's community, sorted by name. Approved members only.
create function public.list_active_gates()
returns table (
  id           uuid,
  community_id uuid,
  name         text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member porta_private.membership := porta_private.require_approved_member();
begin
  return query
    select g.id, g.community_id, g.name
    from public.gates g
    where g.community_id = v_member.community_id and g.is_active
    order by lower(g.name), g.name, g.id;
end;
$$;

revoke all on function public.get_my_session() from public, anon, authenticated;
revoke all on function public.get_community_context() from public, anon, authenticated;
revoke all on function public.list_active_gates() from public, anon, authenticated;
grant execute on function public.get_my_session() to authenticated;
grant execute on function public.get_community_context() to authenticated;
grant execute on function public.list_active_gates() to authenticated;

comment on function public.get_my_session() is
  'Client RPC (authenticated). Profile + active membership of auth.uid(); membership_status NONE when no membership; never raises for membership state.';
comment on function public.get_community_context() is
  'Client RPC (authenticated, approved members). id, name, time_zone of the active community; never join_code. Else permission-not-allowed.';
comment on function public.list_active_gates() is
  'Client RPC (authenticated, approved members). Active gates of the active community sorted by name. Else permission-not-allowed.';

commit;
