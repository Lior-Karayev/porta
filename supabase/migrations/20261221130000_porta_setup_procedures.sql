-- INF #185 (P-F01.4 F014-8, Q-F014-3; SETUP_OPS_PROPOSAL.md section 8 overrides sections 1 to 7): the setup
-- procedures, the run ledger and the execution roles.
--
-- What this adds
--   * schema porta_setup, owned by the NOLOGIN role porta_setup_owner (not postgres). Its functions are SECURITY DEFINER,
--     search_path pinned to '', and EXECUTE is revoked from PUBLIC, anon, authenticated and service_role (AC-10.26);
--     every role gets explicit grants. The owner holds only the table privileges the functions need, through policies
--     that name that role alone, so no client role gains any policy.
--   * two execution roles, created without a password and without LOGIN (Lior sets the passwords in the dashboard):
--       porta_setup        routine: create_community, add_gate, rename_gate, set_gate_active, reinstate_member,
--                          the verify_* functions and the run_* ledger functions. Nothing else.
--       porta_setup_admin  privileged: all of the above plus make_administrator and remove_member, and it is the only
--                          role that may switch off a community's LAST active gate.
--     Neither has a table privilege, CREATE, BYPASSRLS, superuser or a membership in the other. The database refuses a
--     sensitive call made by the routine role (a missing EXECUTE grant, or setup-privileged-required inside the
--     function), whatever the workflow decided.
--   * porta_private.setup_runs, the append-only ledger of applied run files (unique on the file's sha256).
--   * a unique index on lower(communities.name): the natural key of create_community (the baseline had none).
--
-- Every procedure is idempotent: it upserts by natural key and returns 'created', 'updated' or 'unchanged'. Errors are
-- P0001 with a code ('setup-...'); a missing privilege is 42501. They are raised only on the setup path, never reach a
-- client, and are documented in CONTRACTS.md section 13, not in the client registry of section 7.
--
-- Mutating procedures also refuse to run outside a run (run_begin first). A run file is executed by
-- .github/scripts/setup-run-exec.sh in ONE transaction: run_begin, one run_call per call, one
-- run_verify per verify call, run_finish (the ledger insert). A failed verify, or any error, rolls everything back and
-- writes no ledger row.

-- 1. Roles (cluster-wide: they survive `supabase db reset`, so every statement is idempotent) --------------------------
do $$
declare
  v_role text;
begin
  foreach v_role in array array['porta_setup_owner', 'porta_setup', 'porta_setup_admin'] loop
    if not exists (select 1 from pg_catalog.pg_roles where rolname = v_role) then
      execute pg_catalog.format(
        'create role %I nologin noinherit nosuperuser nocreatedb nocreaterole nobypassrls noreplication', v_role);
    end if;
  end loop;
  -- A role of that name may already exist (roles are cluster-wide). Every dangerous attribute that it has is switched off
  -- (LOGIN is left alone: Lior sets it with the password), and a role that still has one makes the migration fail.
  for v_role in
    select r.rolname::text from pg_catalog.pg_roles r
     where r.rolname in ('porta_setup_owner', 'porta_setup', 'porta_setup_admin')
       and (r.rolsuper or r.rolinherit or r.rolcreatedb or r.rolcreaterole or r.rolreplication or r.rolbypassrls)
  loop
    execute pg_catalog.format('alter role %I nosuperuser noinherit nocreatedb nocreaterole noreplication nobypassrls', v_role);
  end loop;
  if exists (select 1 from pg_catalog.pg_roles r
              where r.rolname in ('porta_setup_owner', 'porta_setup', 'porta_setup_admin')
                and (r.rolsuper or r.rolinherit or r.rolcreatedb or r.rolcreaterole or r.rolreplication or r.rolbypassrls)) then
    raise exception 'setup-role-attributes: a porta_setup role has a dangerous attribute that could not be removed';
  end if;
end;
$$;

-- The deploying role must be able to SET ROLE to the owner to create the functions in its name (PostgreSQL 16 and later
-- grant the creator only ADMIN OPTION). INHERIT FALSE: it gains none of the owner's privileges by membership.
grant porta_setup_owner to current_user with inherit false, set true;

-- A setup session is short and never idles in a transaction. These are session defaults of the two login roles.
alter role porta_setup set statement_timeout = '60s';
alter role porta_setup set lock_timeout = '15s';
alter role porta_setup set idle_in_transaction_session_timeout = '60s';
alter role porta_setup_admin set statement_timeout = '60s';
alter role porta_setup_admin set lock_timeout = '15s';
alter role porta_setup_admin set idle_in_transaction_session_timeout = '60s';
alter role porta_setup connection limit 3;
alter role porta_setup_admin connection limit 3;

-- 2. The natural key of a community -------------------------------------------------------------------------------
create unique index communities_name_uq on public.communities ((lower(name)));

-- 3. The ledger ------------------------------------------------------------------------------------------------------
create table porta_private.setup_runs (
  id          uuid        primary key default gen_random_uuid(),
  file        text        not null check (char_length(file) between 1 and 200),
  sha256      text        not null unique check (sha256 ~ '^[0-9a-f]{64}$'),
  git_sha     text        not null check (git_sha ~ '^[0-9a-f]{40}$'),
  run_id      text        not null check (char_length(run_id) between 1 and 40),
  executed_by text        not null,
  privileged  boolean     not null,
  results     jsonb       not null,
  applied_at  timestamptz not null default porta_private.porta_now()
);
alter table porta_private.setup_runs enable row level security;
revoke all on table porta_private.setup_runs from public, anon, authenticated;

comment on table porta_private.setup_runs is
  'F014-8: one row per applied setup run file (append-only: the owner role has SELECT and INSERT only). The unique key on sha256 refuses a repeated or concurrent run. results lists the procedure and result of every call, never an argument.';

-- 4. The owner role: only the privileges the procedures need ----------------------------------------------------------
grant usage on schema public, porta_private to porta_setup_owner;
grant select, insert on public.communities, public.gates, public.community_members to porta_setup_owner;
-- UPDATE only on the columns the procedures change (no join_code, no ids, no user_id)
grant update (time_zone) on public.communities to porta_setup_owner;
grant update (name, is_active) on public.gates to porta_setup_owner;
grant update (role, status, requested_at, decided_at, decided_by) on public.community_members to porta_setup_owner;
grant select on public.profiles to porta_setup_owner;
grant update (active_community_id) on public.profiles to porta_setup_owner;
grant select, insert on porta_private.setup_runs to porta_setup_owner;
grant execute on function porta_private.porta_now() to porta_setup_owner;  -- the column defaults call it

-- Row-level security stays on and the tables stay deny-by-default for every client role: the only policies name the
-- owner role alone (the privilege grants above bound what that policy can reach).
create policy porta_setup_owner_all on public.communities for all to porta_setup_owner using (true) with check (true);
create policy porta_setup_owner_all on public.gates for all to porta_setup_owner using (true) with check (true);
create policy porta_setup_owner_all on public.community_members for all to porta_setup_owner using (true) with check (true);
create policy porta_setup_owner_all on public.profiles for all to porta_setup_owner using (true) with check (true);
create policy porta_setup_owner_all on porta_private.setup_runs for all to porta_setup_owner using (true) with check (true);

-- auth.users is Supabase's: the lookup of a user by e-mail is a tiny definer function owned by the deploying role, and
-- the owner role may execute that and nothing else of auth.
create function porta_private.setup_user_id(p_email text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select u.id from auth.users u where lower(u.email) = lower(p_email) limit 1;
$$;
revoke all on function porta_private.setup_user_id(text) from public, anon, authenticated, service_role;
grant execute on function porta_private.setup_user_id(text) to porta_setup_owner;

-- 5. The procedures -----------------------------------------------------------------------------------------------------
create schema porta_setup authorization porta_setup_owner;

set local role porta_setup_owner;
revoke all on schema porta_setup from public;
grant usage on schema porta_setup to porta_setup, porta_setup_admin;
alter default privileges for role porta_setup_owner revoke execute on functions from public;

-- Who is calling: the login role, or the role a SET ROLE chose. (current_user inside a SECURITY DEFINER function is the
-- owner, so it cannot tell.) A session of porta_setup cannot SET ROLE to porta_setup_admin: it is not a member.
create function porta_setup._caller()
returns text
language sql
stable
set search_path = ''
as $$
  select case when pg_catalog.current_setting('role') = 'none'
              then session_user::text else pg_catalog.current_setting('role') end;
$$;

-- The common guard. The advisory locks and the row locks below give serialised, fresh answers only under READ
-- COMMITTED (a new snapshot per statement after a lock), so any other level is refused. p_admin: the privileged role only.
create function porta_setup._guard(p_admin boolean)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if pg_catalog.current_setting('transaction_isolation') <> 'read committed' then
    raise exception 'setup-isolation-invalid' using errcode = 'P0001';
  end if;
  if p_admin and porta_setup._caller() <> 'porta_setup_admin' then
    raise exception 'setup-privileged-required' using errcode = '42501';
  end if;
end;
$$;

-- A mutating procedure runs only inside a run (after run_begin): a call outside one is refused. This is hardening, not a
-- barrier: the run state is a transaction-local setting that the executor script sets through run_begin (CONTRACTS 13.3).
create function porta_setup._require_run()
returns void
language plpgsql
set search_path = ''
as $$
begin
  if coalesce(pg_catalog.current_setting('porta_setup.run_sha', true), '') = '' then
    raise exception 'setup-run-not-started' using errcode = 'P0001';
  end if;
end;
$$;

create function porta_setup._community_id(p_community text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  select c.id into v_id from public.communities c where lower(c.name) = lower(p_community);
  if v_id is null then
    raise exception 'setup-community-not-found' using errcode = 'P0001';
  end if;
  return v_id;
end;
$$;

create function porta_setup.create_community(p_name text, p_time_zone text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes    bytea := pg_catalog.decode(pg_catalog.replace(pg_catalog.gen_random_uuid()::text, '-', ''), 'hex');
  v_code     text := '';
  v_index    integer;
  v_id       uuid;
  v_zone     text;
  v_rows     integer;
begin
  perform porta_setup._guard(false);
  perform porta_setup._require_run();
  select c.id, c.time_zone into v_id, v_zone from public.communities c where lower(c.name) = lower(p_name) for update;
  if v_id is null then
    -- 12 characters, 5 random bits each, from the bytes of a CSPRNG uuid that carry no fixed version or variant bit
    foreach v_index in array array[0, 1, 2, 3, 4, 5, 9, 10, 11, 12, 13, 14] loop
      v_code := v_code || pg_catalog.substr(v_alphabet, (pg_catalog.get_byte(v_bytes, v_index) & 31) + 1, 1);
    end loop;
    insert into public.communities (name, time_zone, join_code) values (p_name, p_time_zone, v_code)
    on conflict ((lower(name))) do nothing;
    get diagnostics v_rows = row_count;
    return case when v_rows = 1 then 'created' else 'unchanged' end;
  end if;
  if v_zone = p_time_zone then
    return 'unchanged';
  end if;
  update public.communities set time_zone = p_time_zone where id = v_id;
  return 'updated';
end;
$$;

create function porta_setup.add_gate(p_community text, p_gate text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community uuid;
  v_rows      integer;
begin
  perform porta_setup._guard(false);
  perform porta_setup._require_run();
  v_community := porta_setup._community_id(p_community);
  insert into public.gates (community_id, name) values (v_community, p_gate)
  on conflict (community_id, (lower(name))) do nothing;
  get diagnostics v_rows = row_count;
  return case when v_rows = 1 then 'created' else 'unchanged' end;
end;
$$;

create function porta_setup.rename_gate(p_community text, p_gate text, p_new_name text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community uuid;
  v_id        uuid;
  v_name      text;
begin
  perform porta_setup._guard(false);
  perform porta_setup._require_run();
  v_community := porta_setup._community_id(p_community);
  select g.id, g.name into v_id, v_name
    from public.gates g where g.community_id = v_community and lower(g.name) = lower(p_gate) for update;
  if v_id is null then
    -- already renamed by an earlier run? then there is nothing to do; otherwise the gate is unknown
    if exists (select 1 from public.gates g where g.community_id = v_community and lower(g.name) = lower(p_new_name)) then
      return 'unchanged';
    end if;
    raise exception 'setup-gate-not-found' using errcode = 'P0001';
  end if;
  if v_name = p_new_name then
    return 'unchanged';
  end if;
  if exists (select 1 from public.gates g
              where g.community_id = v_community and lower(g.name) = lower(p_new_name) and g.id <> v_id) then
    raise exception 'setup-gate-name-taken' using errcode = 'P0001';
  end if;
  update public.gates set name = p_new_name where id = v_id;
  return 'updated';
end;
$$;

-- Switching a gate on, or off while another gate stays active, is routine. Switching off a community's LAST active gate
-- is privileged: the check runs here, inside the transaction, after a lock on every gate of the community, so two
-- concurrent deactivations cannot both pass it.
create function porta_setup.set_gate_active(p_community text, p_gate text, p_active boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community uuid;
  v_id        uuid;
  v_current   boolean;
begin
  perform porta_setup._guard(false);
  perform porta_setup._require_run();
  if p_active is null then
    raise exception 'setup-argument-invalid' using errcode = 'P0001';
  end if;
  v_community := porta_setup._community_id(p_community);
  perform 1 from public.gates g where g.community_id = v_community order by g.id for update;
  select g.id, g.is_active into v_id, v_current
    from public.gates g where g.community_id = v_community and lower(g.name) = lower(p_gate);
  if v_id is null then
    raise exception 'setup-gate-not-found' using errcode = 'P0001';
  end if;
  if v_current = p_active then
    return 'unchanged';
  end if;
  if not p_active
     and not exists (select 1 from public.gates g where g.community_id = v_community and g.is_active and g.id <> v_id) then
    perform porta_setup._guard(true);  -- the last active gate: privileged only
  end if;
  update public.gates set is_active = p_active where id = v_id;
  return 'updated';
end;
$$;

create function porta_setup.make_administrator(p_community text, p_email text)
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

create function porta_setup.remove_member(p_community text, p_email text)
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
  perform porta_setup._guard(true);
  perform porta_setup._require_run();
  v_community := porta_setup._community_id(p_community);
  v_user := porta_private.setup_user_id(p_email);
  select m.status into v_status
    from public.community_members m where m.community_id = v_community and m.user_id = v_user for update;
  if not found then
    raise exception 'setup-member-not-found' using errcode = 'P0001';
  end if;
  if v_status = 'REMOVED' then
    return 'unchanged';
  end if;
  update public.community_members
     set status = 'REMOVED', decided_at = porta_private.porta_now()
   where community_id = v_community and user_id = v_user;
  return 'updated';
end;
$$;

-- Reinstating a REMOVED member puts them back to PENDING (P-F01.3, SB-23 option B): the administrator then approves in the
-- app, with decided_by set (NFR-20), so decided_at and decided_by are cleared and requested_at starts again. The setup path
-- never approves. A member who is already PENDING or APPROVED is unchanged; a REJECTED member is not a removed one. A former
-- ADMINISTRATOR comes back as a RESIDENT: administrator rights return only through the privileged make_administrator run, so
-- an in-app approval can never restore them (AC-10.26, F014-5). This procedure is therefore routine.
create function porta_setup.reinstate_member(p_community text, p_email text)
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

-- 6. The verify functions: read-only (STABLE), no side effects, true only when the stated state holds ---------------------
create function porta_setup.verify_community(p_name text, p_time_zone text default null)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.communities c
                  where c.name = p_name and (p_time_zone is null or c.time_zone = p_time_zone));
$$;

create function porta_setup.verify_gate(p_community text, p_gate text, p_active boolean default null)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.gates g join public.communities c on c.id = g.community_id
                  where c.name = p_community and g.name = p_gate and (p_active is null or g.is_active = p_active));
$$;

create function porta_setup.verify_gate_count(p_community text, p_active boolean, p_expected integer)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select pg_catalog.count(*) from public.gates g join public.communities c on c.id = g.community_id
           where c.name = p_community and g.is_active = p_active) = p_expected;
$$;

create function porta_setup.verify_member(p_community text, p_email text, p_role text, p_status text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.community_members m join public.communities c on c.id = m.community_id
                  where c.name = p_community and m.user_id = porta_private.setup_user_id(p_email)
                    and m.role = p_role and m.status = p_status);
$$;

-- 7. The run functions (called only by the executor script; a run file may not call them) ----------------------------------
create function porta_setup.run_begin(p_file text, p_sha256 text, p_git_sha text, p_run_id text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform porta_setup._guard(false);
  if p_sha256 !~ '^[0-9a-f]{64}$' or p_git_sha !~ '^[0-9a-f]{40}$' or p_file is null or p_run_id is null then
    raise exception 'setup-argument-invalid' using errcode = 'P0001';
  end if;
  -- one execution of a file at a time; the second waits here and then sees the first one's ledger row
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('porta_setup:' || p_sha256, 0));
  if exists (select 1 from porta_private.setup_runs r where r.sha256 = p_sha256) then
    return 'applied';
  end if;
  perform pg_catalog.set_config('porta_setup.run_file', p_file, true);
  perform pg_catalog.set_config('porta_setup.run_sha', p_sha256, true);
  perform pg_catalog.set_config('porta_setup.run_git', p_git_sha, true);
  perform pg_catalog.set_config('porta_setup.run_id', p_run_id, true);
  perform pg_catalog.set_config('porta_setup.run_calls', '[]', true);
  return 'run';
end;
$$;

create function porta_setup.run_call(p_index integer, p_procedure text, p_result text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform porta_setup._guard(false);
  if coalesce(pg_catalog.current_setting('porta_setup.run_sha', true), '') = '' then
    raise exception 'setup-run-not-started' using errcode = 'P0001';
  end if;
  if p_result is null or p_result not in ('created', 'updated', 'unchanged') then
    raise exception 'setup-result-invalid' using errcode = 'P0001';
  end if;
  perform pg_catalog.set_config('porta_setup.run_calls',
    (pg_catalog.current_setting('porta_setup.run_calls')::jsonb
      || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('n', p_index, 'procedure', p_procedure, 'result', p_result)))::text,
    true);
  return p_result;
end;
$$;

create function porta_setup.run_verify(p_index integer, p_name text, p_ok boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform porta_setup._guard(false);
  if coalesce(pg_catalog.current_setting('porta_setup.run_sha', true), '') = '' then
    raise exception 'setup-run-not-started' using errcode = 'P0001';
  end if;
  if p_ok is not true then
    raise exception 'setup-verify-failed' using errcode = 'P0001';
  end if;
  perform pg_catalog.set_config('porta_setup.run_calls',
    (pg_catalog.current_setting('porta_setup.run_calls')::jsonb
      || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object('n', p_index, 'verify', p_name, 'result', 'ok')))::text,
    true);
end;
$$;

create function porta_setup.run_finish()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sha     text := coalesce(pg_catalog.current_setting('porta_setup.run_sha', true), '');
  v_results jsonb;
  v_caller  text := porta_setup._caller();
begin
  perform porta_setup._guard(false);
  if v_sha = '' then
    raise exception 'setup-run-not-started' using errcode = 'P0001';
  end if;
  v_results := pg_catalog.current_setting('porta_setup.run_calls')::jsonb;
  insert into porta_private.setup_runs (file, sha256, git_sha, run_id, executed_by, privileged, results)
  values (pg_catalog.current_setting('porta_setup.run_file'), v_sha, pg_catalog.current_setting('porta_setup.run_git'),
          pg_catalog.current_setting('porta_setup.run_id'), v_caller, v_caller = 'porta_setup_admin', v_results);
  perform pg_catalog.set_config('porta_setup.run_sha', '', true);
  return pg_catalog.jsonb_build_object('sha256', v_sha, 'results', v_results);
end;
$$;

-- 8. Explicit grants (nothing is executable by default) ---------------------------------------------------------------------
revoke all on function
  porta_setup._caller(), porta_setup._guard(boolean), porta_setup._require_run(), porta_setup._community_id(text),
  porta_setup.create_community(text, text), porta_setup.add_gate(text, text), porta_setup.rename_gate(text, text, text),
  porta_setup.set_gate_active(text, text, boolean), porta_setup.make_administrator(text, text),
  porta_setup.remove_member(text, text), porta_setup.reinstate_member(text, text),
  porta_setup.verify_community(text, text), porta_setup.verify_gate(text, text, boolean),
  porta_setup.verify_gate_count(text, boolean, integer), porta_setup.verify_member(text, text, text, text),
  porta_setup.run_begin(text, text, text, text), porta_setup.run_call(integer, text, text),
  porta_setup.run_verify(integer, text, boolean), porta_setup.run_finish()
from public, anon, authenticated, service_role;

grant execute on function
  porta_setup.create_community(text, text), porta_setup.add_gate(text, text), porta_setup.rename_gate(text, text, text),
  porta_setup.set_gate_active(text, text, boolean), porta_setup.reinstate_member(text, text),
  porta_setup.verify_community(text, text), porta_setup.verify_gate(text, text, boolean),
  porta_setup.verify_gate_count(text, boolean, integer), porta_setup.verify_member(text, text, text, text),
  porta_setup.run_begin(text, text, text, text), porta_setup.run_call(integer, text, text),
  porta_setup.run_verify(integer, text, boolean), porta_setup.run_finish()
to porta_setup, porta_setup_admin;

grant execute on function porta_setup.make_administrator(text, text), porta_setup.remove_member(text, text)
to porta_setup_admin;

comment on schema porta_setup is
  'F014-8 (#185): the setup procedures, run from reviewed run files by the setup-run workflow. Executable only by porta_setup (routine) and porta_setup_admin (privileged); no client role, no service_role.';
comment on function porta_setup.set_gate_active(text, text, boolean) is
  'Idempotent. Switching off the LAST active gate of a community needs porta_setup_admin (setup-privileged-required otherwise), checked under a row lock on the community''s gates.';

reset role;
