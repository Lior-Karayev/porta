-- INF #185 (PR202-V2-01): the one-active-membership rule (AC-10.7a) under parallel runs.
--
-- make_administrator and reinstate_member check "this user is not PENDING or APPROVED in another community" and then write.
-- With per-file concurrency in the setup-run workflow two DIFFERENT run files can execute at the same time, and under READ
-- COMMITTED both could pass the check and commit: one user active in two communities. Both procedures now take a per-user
-- advisory transaction lock before the check, so the second run waits for the first one's commit and then sees its row and is
-- refused (setup-member-elsewhere). The database enforces this, not the workflow. Two runs that touch two users in opposite
-- order can deadlock; PostgreSQL then aborts one of them, which rolls back whole (fails closed).
--
-- CREATE OR REPLACE keeps the owner and the grants (porta_setup_owner, explicit EXECUTE); the functions are re-created as the
-- owner role. Nothing is dropped or narrowed.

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
  -- an administrator lands in their community: set the active pointer when none is set yet
  update public.profiles set active_community_id = v_community where id = v_user and active_community_id is null;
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
  return 'updated';
end;
$$;

reset role;
