-- Migration: community membership (P-F01.3, task #56; CONTRACTS.md section 14, K11; AC-10.1 to AC-10.19)
-- Owner (D-57): Lior (P-F01 / shared schema)          Implemented by: porta-supabase-engineer
-- Design: SUPABASE_SHARED_SCHEMA_PROPOSAL.md section 3 (transition matrix and trigger steps; SB-23 = option B)
--         and CONTRACTS.md section 14 (RPCs, order of checks, locks, pointer rule).
-- Depends on: 20261221034247 (baseline), 20261221051500 (rate limiting), 20261221140000 (setup membership lock).
--
-- What this adds:
--   - porta_private.follow_active_community(): the pointer rule of section 14.3 step 5, in one place.
--   - porta_private.community_members_transition() and its BEFORE INSERT OR UPDATE trigger: the membership state
--     machine, enforced for every writer.
--   - public.join_community(), cancel_join(), list_pending_members(), decide_member(), EXECUTE for authenticated only.
--   - porta_setup.make_administrator() and reinstate_member() follow the pointer rule (section 14.7).
--   - the comment on communities.join_code is corrected.
--
-- Forward-only. No table or column is added, changed or removed. cancel_join() deletes exactly one row: the caller's
-- own PENDING request.

begin;

-- 1. Pointer rule (section 14.3 step 5) --------------------------------------------------------------------
-- The active community moves to p_community_id when it is null or points at a REJECTED or REMOVED membership,
-- never away from a PENDING or APPROVED one. The caller has already established that the user has a membership
-- in p_community_id (the composite key on profiles refuses anything else). SECURITY INVOKER: it runs as the
-- definer of the function that calls it (postgres, or porta_setup_owner in the setup procedures).
create function porta_private.follow_active_community(p_user_id uuid, p_community_id uuid)
returns void
language sql
volatile
set search_path = ''
as $$
  update public.profiles p
     set active_community_id = p_community_id
   where p.id = p_user_id
     and (p.active_community_id is null
          or exists (select 1 from public.community_members m
                      where m.user_id = p.id and m.community_id = p.active_community_id
                        and m.status in ('REJECTED', 'REMOVED')));
$$;

revoke all on function porta_private.follow_active_community(uuid, uuid) from public, anon, authenticated;
grant execute on function porta_private.follow_active_community(uuid, uuid) to porta_setup_owner;
comment on function porta_private.follow_active_community(uuid, uuid) is
  'CONTRACTS 14.3 step 5: moves the active community when it is null or points at a REJECTED or REMOVED membership.';

-- 2. Membership state machine (proposal section 3) ----------------------------------------------------------
-- SECURITY INVOKER on purpose: current_user is the role that executes the statement. The API path is a request
-- that entered through PostgREST (session_user = 'authenticator'); everything else is the script path.
create function porta_private.community_members_transition()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_api constant boolean := session_user = 'authenticator';
begin
  if tg_op = 'INSERT' then
    -- step 5: through the API a membership starts as a resident's open request, nothing else
    if v_api and not (new.role = 'RESIDENT' and new.status = 'PENDING'
                      and new.decided_by is null and new.decided_at is null) then
      raise exception 'permission-not-allowed' using errcode = 'P0001';
    end if;
    return new;
  end if;

  -- step 1: a row never moves to another community or user, and the API never changes a role
  if new.community_id <> old.community_id or new.user_id <> old.user_id
     or (v_api and new.role <> old.role) then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;

  -- step 2: no status change
  if new.status = old.status then
    -- a: the deciding account was deleted (ON DELETE SET NULL): decided_by alone becomes null
    if old.decided_by is not null and new.decided_by is null and new.role = old.role
       and new.requested_at = old.requested_at and new.decided_at is not distinct from old.decided_at then
      return new;
    end if;
    -- b: the API cannot rewrite the audit columns
    if v_api and (new.decided_by is distinct from old.decided_by
                  or new.decided_at is distinct from old.decided_at
                  or new.requested_at is distinct from old.requested_at) then
      raise exception 'permission-not-allowed' using errcode = 'P0001';
    end if;
    return new;
  end if;

  -- section 14.6: a setup run makes an administrator from any status, with no deciding account
  if not v_api and current_user = 'porta_setup_owner' and new.role = 'ADMIN' and new.status = 'APPROVED' then
    return new;
  end if;

  -- an open request is a resident's: reopening a row never carries a role back to PENDING (AC-10.26)
  if new.status = 'PENDING' and new.role <> 'RESIDENT' then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;

  -- step 3: the transition matrix; the script path is a superset of the API path
  if not (
       (old.status = 'PENDING' and new.status in ('APPROVED', 'REJECTED'))
    or (old.status = 'REJECTED' and new.status = 'PENDING')
    or (not v_api and new.status = 'REMOVED' and old.status in ('PENDING', 'APPROVED', 'REJECTED'))
    or (not v_api and old.status = 'REMOVED' and new.status = 'PENDING')
  ) then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;

  -- step 4: an approval or rejection names who decided
  if new.status in ('APPROVED', 'REJECTED') and new.decided_by is null then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  -- through the API nobody decides their own request, and a decision keeps the request time
  if v_api and new.status in ('APPROVED', 'REJECTED')
     and (new.decided_by = new.user_id or new.requested_at is distinct from old.requested_at) then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function porta_private.community_members_transition() from public, anon, authenticated;
comment on function porta_private.community_members_transition() is
  'Membership state machine (proposal section 3, CONTRACTS 14.6). A refused move raises permission-not-allowed.';

create trigger community_members_transition
  before insert or update on public.community_members
  for each row execute function porta_private.community_members_transition();

-- 3. Client RPCs (CONTRACTS section 14) ---------------------------------------------------------------------
create function public.join_community(p_code text)
returns table (result text, membership_status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user      uuid := auth.uid();
  v_at        timestamptz;
  v_code      text;
  v_community uuid;
  v_status    text;
begin
  -- 0: caller, before the limit (a null subject would raise rate-limit-invalid)
  if v_user is null or not exists (select 1 from public.profiles p where p.id = v_user) then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  -- a read-only transaction (PostgREST uses one for GET) cannot count a failed code, so it gets no code answer
  if pg_catalog.current_setting('transaction_read_only') = 'on' then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  -- 1: 5 counted failures per hour (section 9.2); a blocked call writes nothing
  v_at := porta_private.porta_now();
  perform porta_private.rate_limit_require('join_code', v_user::text, 5, v_at, 3600);
  -- 2: the code. A failure is counted and RETURNED, never raised, so that the count survives (section 9.3)
  v_code := pg_catalog.upper(pg_catalog.btrim(p_code, E' \t\n\r\f\x0b'));
  if v_code ~ '^[A-Z0-9]{1,12}$' then
    select c.id into v_community from public.communities c where c.join_code = v_code;
  end if;
  if v_community is null then
    perform porta_private.rate_limit_hit('join_code', v_user::text, v_at, 3600);
    return query select 'CODE_NOT_FOUND'::text, null::text;
    return;
  end if;
  -- the per-user lock of the setup procedures (section 13.2), before any membership is read
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('porta_setup:user:' || v_user::text, 0));
  -- 3: an active membership elsewhere (AC-10.7a)
  select m.status into v_status
    from public.community_members m
   where m.user_id = v_user and m.community_id <> v_community and m.status in ('PENDING', 'APPROVED')
   order by m.status
   limit 1;
  if found then
    return query select 'ALREADY_MEMBER'::text, v_status;
    return;
  end if;
  -- 4: the caller's row in the code's community
  select m.status into v_status
    from public.community_members m
   where m.community_id = v_community and m.user_id = v_user
     for update;
  if not found then
    insert into public.community_members (community_id, user_id, role, status)
    values (v_community, v_user, 'RESIDENT', 'PENDING');
    v_status := 'PENDING';
  elsif v_status = 'REJECTED' then
    update public.community_members m
       set status = 'PENDING', decided_by = null, decided_at = null, requested_at = porta_private.porta_now()
     where m.community_id = v_community and m.user_id = v_user;
    v_status := 'PENDING';
  elsif v_status = 'REMOVED' then
    raise exception 'community-membership-removed' using errcode = 'P0001';
  end if;
  -- 5: the pointer
  perform porta_private.follow_active_community(v_user, v_community);
  return query select 'JOINED'::text, v_status;
end;
$$;

create function public.cancel_join()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null or not exists (select 1 from public.profiles p where p.id = v_user) then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('porta_setup:user:' || v_user::text, 0));
  -- the caller's own open request and nothing else; the composite key sets the pointer to null
  delete from public.community_members m
   using public.profiles p
   where p.id = v_user and m.user_id = p.id and m.community_id = p.active_community_id and m.status = 'PENDING';
  if not found then
    raise exception 'community-not-pending' using errcode = 'P0001';
  end if;
end;
$$;

create function public.list_pending_members()
returns table (user_id uuid, full_name text, email text, requested_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_admin porta_private.membership;
begin
  v_admin := porta_private.require_admin();
  return query
    select m.user_id, p.full_name, u.email::text, m.requested_at
      from public.community_members m
      join public.profiles p on p.id = m.user_id
      join auth.users u on u.id = m.user_id
     where m.community_id = v_admin.community_id and m.status = 'PENDING'
     order by m.requested_at, m.user_id;
end;
$$;

create function public.decide_member(p_user_id uuid, p_decision text)
returns table (user_id uuid, membership_status text, decided_by uuid, decided_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin  porta_private.membership;
  v_row    public.community_members%rowtype;
begin
  v_admin := porta_private.require_admin();
  if p_decision is null or p_decision not in ('APPROVED', 'REJECTED') then
    raise exception 'community-invalid-decision' using errcode = 'P0001';
  end if;
  -- the authority holds until commit: a removal of this administrator that came first is seen here, a later one waits
  perform 1 from public.community_members m
    where m.community_id = v_admin.community_id and m.user_id = v_admin.user_id
      and m.role = 'ADMIN' and m.status = 'APPROVED'
      for share;
  if not found then
    raise exception 'permission-not-allowed' using errcode = 'P0001';
  end if;
  -- only the administrator's own community is read, so no answer depends on another one. Only a PENDING row is locked
  -- for update, so two administrators who name each other cannot deadlock on the share locks above
  select m.* into v_row
    from public.community_members m
   where m.community_id = v_admin.community_id and m.user_id = p_user_id and m.status = 'PENDING'
     for update;
  if not found then
    select m.* into v_row
      from public.community_members m
     where m.community_id = v_admin.community_id and m.user_id = p_user_id and m.status <> 'PENDING';
  end if;
  if not found or v_row.status not in ('PENDING', p_decision) then
    raise exception 'community-not-pending' using errcode = 'P0001';
  end if;
  if v_row.status = 'PENDING' then
    update public.community_members m
       set status = p_decision, decided_by = v_admin.user_id, decided_at = porta_private.porta_now()
     where m.community_id = v_row.community_id and m.user_id = v_row.user_id
    returning m.* into v_row;
    if p_decision = 'APPROVED' then
      perform porta_private.follow_active_community(v_row.user_id, v_row.community_id);
    end if;
  end if;
  return query select v_row.user_id, v_row.status, v_row.decided_by, v_row.decided_at;
end;
$$;

revoke all on function public.join_community(text) from public, anon, authenticated, service_role;
revoke all on function public.cancel_join() from public, anon, authenticated, service_role;
revoke all on function public.list_pending_members() from public, anon, authenticated, service_role;
revoke all on function public.decide_member(uuid, text) from public, anon, authenticated, service_role;
grant execute on function public.join_community(text) to authenticated;
grant execute on function public.cancel_join() to authenticated;
grant execute on function public.list_pending_members() to authenticated;
grant execute on function public.decide_member(uuid, text) to authenticated;

comment on function public.join_community(text) is
  'CONTRACTS 14.3: (JOINED | CODE_NOT_FOUND | ALREADY_MEMBER, membership_status). Raises rate-limited, community-membership-removed, permission-not-allowed.';
comment on function public.cancel_join() is
  'CONTRACTS 14.4: deletes the caller''s own PENDING request, else community-not-pending.';
comment on function public.list_pending_members() is
  'CONTRACTS 14.4: PENDING requests of the approved administrator''s community (name and e-mail), oldest first.';
comment on function public.decide_member(uuid, text) is
  'CONTRACTS 14.4: APPROVED or REJECTED for a PENDING request of the administrator''s community; idempotent.';

comment on column public.communities.join_code is
  'Never granted to a client and never returned by an RPC. 10 to 12 characters from A-Z0-9, generated by the setup script with a CSPRNG (proposal F9).';

-- 4. Setup procedures follow the pointer rule (CONTRACTS 14.7) ----------------------------------------------
-- CREATE OR REPLACE keeps the owner and the grants. Only the pointer handling differs from 20261221140000.
set local role porta_setup_owner;

create or replace function porta_setup.make_administrator(p_community text, p_email text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community uuid;
  v_user      uuid;
  v_role      text;
  v_status    text;
  v_rows      integer;
begin
  perform porta_setup._guard(true);
  perform porta_setup._require_run();
  v_community := porta_setup._community_id(p_community);
  v_user := porta_private.setup_user_id(p_email);
  if v_user is null then
    raise exception 'setup-user-not-found' using errcode = 'P0001';
  end if;
  -- PR202-V2-01: two runs of different files may execute at the same time, so the one-active-membership rule (AC-10.7a) is
  -- checked and written under a per-user lock. It is held to the end of the transaction.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('porta_setup:user:' || v_user::text, 0));
  -- one active membership per user (AC-10.7a): refuse a user who is PENDING or APPROVED in another community
  if exists (select 1 from public.community_members m
              where m.user_id = v_user and m.community_id <> v_community and m.status in ('PENDING', 'APPROVED')) then
    raise exception 'setup-member-elsewhere' using errcode = 'P0001';
  end if;
  insert into public.community_members (community_id, user_id, role, status, decided_at)
  values (v_community, v_user, 'ADMIN', 'APPROVED', porta_private.porta_now())
  on conflict (community_id, user_id) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 1 then
    v_status := 'created';
  else
    select m.role, m.status into v_role, v_status
      from public.community_members m where m.community_id = v_community and m.user_id = v_user for update;
    if v_role = 'ADMIN' and v_status = 'APPROVED' then
      v_status := 'unchanged';
    else
      update public.community_members
         set role = 'ADMIN', status = 'APPROVED', decided_at = porta_private.porta_now(), decided_by = null
       where community_id = v_community and user_id = v_user;
      v_status := 'updated';
    end if;
  end if;
  -- an administrator lands in their community (CONTRACTS 14.7), also when nothing else changed
  perform porta_private.follow_active_community(v_user, v_community);
  return v_status;
end;
$$;

create or replace function porta_setup.reinstate_member(p_community text, p_email text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community uuid;
  v_user      uuid;
  v_status    text;
begin
  perform porta_setup._guard(false);
  perform porta_setup._require_run();
  v_community := porta_setup._community_id(p_community);
  v_user := porta_private.setup_user_id(p_email);
  if v_user is not null then
    -- PR202-V2-01: two runs of different files may execute at the same time, so the one-active-membership rule (AC-10.7a) is
    -- checked and written under a per-user lock. It is held to the end of the transaction.
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('porta_setup:user:' || v_user::text, 0));
  end if;
  select m.status into v_status
    from public.community_members m where m.community_id = v_community and m.user_id = v_user for update;
  if not found then
    raise exception 'setup-member-not-found' using errcode = 'P0001';
  end if;
  if v_status in ('PENDING', 'APPROVED') then
    perform porta_private.follow_active_community(v_user, v_community);
    return 'unchanged';
  end if;
  if v_status <> 'REMOVED' then
    raise exception 'setup-member-not-removed' using errcode = 'P0001';
  end if;
  -- one active membership per user (AC-10.7a), as in make_administrator: not while PENDING or APPROVED elsewhere
  if exists (select 1 from public.community_members m
              where m.user_id = v_user and m.community_id <> v_community and m.status in ('PENDING', 'APPROVED')) then
    raise exception 'setup-member-elsewhere' using errcode = 'P0001';
  end if;
  update public.community_members
     set status = 'PENDING', role = 'RESIDENT', requested_at = porta_private.porta_now(), decided_at = null, decided_by = null
   where community_id = v_community and user_id = v_user;
  perform porta_private.follow_active_community(v_user, v_community);
  return 'updated';
end;
$$;

reset role;

commit;
