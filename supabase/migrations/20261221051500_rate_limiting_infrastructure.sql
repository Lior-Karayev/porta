-- Migration: rate-limiting infrastructure (INF #108; CONTRACTS.md section 9, K15; D-68; NFR-06)
-- Owner (D-57): Lior shared (INF)          Implemented by: porta-supabase-engineer
--
-- What this adds (all in porta_private, callable only by SECURITY DEFINER RPCs and Edge-Function-called RPCs):
--   - porta_private.rate_limit_buckets: server-only counters, one row per (scope, subject, window start).
--   - rate_limit_window_start / rate_limit_used / rate_limit_hit / rate_limit_check / rate_limit_require:
--     fixed-window counters and limit checks (per-IP digest, per-token digest, per-account join-code limit).
--   - rate_limit_ip_subject: the only way an IP-derived subject enters SQL (a keyed digest, never an address).
--   - registry codes rate-limited and rate-limit-invalid (CONTRACTS.md sections 7.1 and 9.5).
--
-- What this does NOT add, on purpose:
--   - any E-08 table or row (RATE_LIMITED summary rows are P-F04's SQL writing into P-F05's table; the shape
--     is proposed in CONTRACTS.md section 9.6, pending Avishag's agreement);
--   - the trusted IP header name (D-68: recorded after the O-1 probe; the digest is made in the Edge Function);
--   - any change to an existing object. Forward-only: nothing existing is removed or changed.
--
-- Every function takes the decision instant from the caller (porta_private.porta_now() in production), so
-- tests fix the clock without a test hook. Every function pins search_path to empty and is owned by postgres.
-- A count written here is part of the caller's transaction: a later raise rolls it back (CONTRACTS.md 9.3).

begin;

-- 1. Counters ----------------------------------------------------------------------------------------
-- No client role holds any privilege; RLS is enabled with no policy as a second line of defence. The subject
-- is an opaque key (a keyed digest, a token digest or a user id): the CHECK refuses anything that could be an
-- IP address (a colon-free 64 hex digest, or a short key), but the contract is that SQL never sees a raw IP.
create table porta_private.rate_limit_buckets (
  scope        text        not null check (scope ~ '^[a-z][a-z0-9_]{0,39}$'),
  subject      text        not null check (subject ~ '^[0-9a-z:_-]{1,128}$'),
  window_start timestamptz not null,
  hits         integer     not null check (hits >= 1),
  expires_at   timestamptz not null,
  constraint rate_limit_buckets_pkey primary key (scope, subject, window_start)
);
create index rate_limit_buckets_expires_at_idx on porta_private.rate_limit_buckets (expires_at);
alter table porta_private.rate_limit_buckets enable row level security;
revoke all on table porta_private.rate_limit_buckets from public, anon, authenticated;

-- 2. Argument checks and the window --------------------------------------------------------------------
-- One place for the scope, subject, window and limit rules of CONTRACTS.md 9.2 and 9.3. Anything else is a
-- programming or Edge Function error, never user input, so it raises rate-limit-invalid.
create function porta_private.rate_limit_validate(
  p_scope text,
  p_subject text,
  p_window_seconds integer,
  p_windows integer,
  p_limit integer default null,
  p_check_limit boolean default false)
returns void
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_scope is null or p_scope !~ '^[a-z][a-z0-9_]{0,39}$'
     or p_subject is null or p_subject !~ '^[0-9a-z:_-]{1,128}$'
     or p_window_seconds is null or p_window_seconds < 1 or p_window_seconds > 86400
     or p_windows is null or p_windows < 1 or p_windows > 60
     or (p_check_limit and (p_limit is null or p_limit < 1)) then
    raise exception 'rate-limit-invalid' using errcode = 'P0001';
  end if;
end;
$$;

-- Start of the epoch-aligned window that contains p_at (60 s is the clock minute, 3600 s the clock hour, UTC).
-- This is also the key of an E-08 summary row (CONTRACTS.md 9.6).
create function porta_private.rate_limit_window_start(p_at timestamptz, p_window_seconds integer)
returns timestamptz
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_at is null or not pg_catalog.isfinite(p_at)
     or p_window_seconds is null or p_window_seconds < 1 or p_window_seconds > 86400 then
    raise exception 'rate-limit-invalid' using errcode = 'P0001';
  end if;
  return pg_catalog.to_timestamp(
    pg_catalog.floor(extract(epoch from p_at) / p_window_seconds) * p_window_seconds);
end;
$$;

-- 3. Counting ----------------------------------------------------------------------------------------
-- Sum of hits in the window of p_at and the previous p_windows - 1 windows. Read-only.
create function porta_private.rate_limit_used(
  p_scope text,
  p_subject text,
  p_at timestamptz,
  p_window_seconds integer,
  p_windows integer default 1)
returns integer
language plpgsql
stable
set search_path = ''
as $$
declare
  v_start timestamptz;
begin
  perform porta_private.rate_limit_validate(p_scope, p_subject, p_window_seconds, p_windows);
  v_start := porta_private.rate_limit_window_start(p_at, p_window_seconds);
  return coalesce((
    select pg_catalog.sum(b.hits)::integer
      from porta_private.rate_limit_buckets b
     where b.scope = p_scope
       and b.subject = p_subject
       and b.window_start between v_start - pg_catalog.make_interval(secs => (p_windows - 1) * p_window_seconds)
                              and v_start), 0);
end;
$$;

-- Removes buckets whose last window has ended, at most p_max rows per call (the helpers call it with the
-- default, so the table needs no scheduler and no call is slow). Returns the number of rows removed.
create function porta_private.rate_limit_purge(p_at timestamptz, p_max integer default 25)
returns integer
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_removed integer;
begin
  delete from porta_private.rate_limit_buckets b
   where b.ctid = any (array(
     select x.ctid
       from porta_private.rate_limit_buckets x
      where x.expires_at <= p_at
      order by x.expires_at
      limit greatest(coalesce(p_max, 0), 0)
        for update skip locked));
  get diagnostics v_removed = row_count;
  return v_removed;
end;
$$;

-- Counts one event in the window of p_at (atomic upsert: concurrent calls lose no count) and returns the new
-- total over the p_windows windows. For events counted after the fact, such as a wrong join code.
create function porta_private.rate_limit_hit(
  p_scope text,
  p_subject text,
  p_at timestamptz,
  p_window_seconds integer,
  p_windows integer default 1)
returns integer
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_start timestamptz;
begin
  perform porta_private.rate_limit_validate(p_scope, p_subject, p_window_seconds, p_windows);
  v_start := porta_private.rate_limit_window_start(p_at, p_window_seconds);
  insert into porta_private.rate_limit_buckets as b (scope, subject, window_start, hits, expires_at)
  values (p_scope, p_subject, v_start, 1, v_start + pg_catalog.make_interval(secs => p_windows * p_window_seconds))
  on conflict (scope, subject, window_start)
  do update set hits = b.hits + 1,
                expires_at = greatest(b.expires_at, excluded.expires_at);
  perform porta_private.rate_limit_purge(p_at);
  return porta_private.rate_limit_used(p_scope, p_subject, p_at, p_window_seconds, p_windows);
end;
$$;

-- 4. Limit checks ------------------------------------------------------------------------------------
-- Atomic check-and-count. The advisory lock serialises the callers of one (scope, subject) until the
-- transaction ends, so every caller sees the committed counts of the earlier ones. Over the limit the call
-- counts nothing (a denial neither counts nor extends the lock-out) and never raises.
create function porta_private.rate_limit_check(
  p_scope text,
  p_subject text,
  p_limit integer,
  p_at timestamptz,
  p_window_seconds integer,
  p_windows integer default 1)
returns table (allowed boolean, used integer, window_start timestamptz, retry_after_seconds integer)
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_start  timestamptz;
  v_used   integer;
  v_oldest timestamptz;
begin
  perform porta_private.rate_limit_validate(p_scope, p_subject, p_window_seconds, p_windows, p_limit, true);
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_scope || ':' || p_subject, 0));
  v_start := porta_private.rate_limit_window_start(p_at, p_window_seconds);
  v_used := porta_private.rate_limit_used(p_scope, p_subject, p_at, p_window_seconds, p_windows);
  window_start := v_start;
  if v_used >= p_limit then
    select pg_catalog.min(b.window_start) into v_oldest
      from porta_private.rate_limit_buckets b
     where b.scope = p_scope
       and b.subject = p_subject
       and b.window_start between v_start - pg_catalog.make_interval(secs => (p_windows - 1) * p_window_seconds)
                              and v_start;
    allowed := false;
    used := v_used;
    -- Lower bound: the oldest counted window leaves the range at oldest + p_windows * p_window_seconds.
    retry_after_seconds := greatest(1, pg_catalog.ceil(extract(epoch from
      (coalesce(v_oldest, v_start) + pg_catalog.make_interval(secs => p_windows * p_window_seconds) - p_at)))::integer);
  else
    allowed := true;
    used := porta_private.rate_limit_hit(p_scope, p_subject, p_at, p_window_seconds, p_windows);
    retry_after_seconds := 0;
  end if;
  return next;
end;
$$;

-- Guard for an RPC that reports a lock-out as a failure (P-F01.3 join_community): raises rate-limited when
-- the count has reached p_limit; counts nothing. It takes the same advisory lock as rate_limit_check and
-- keeps it to the end of the transaction, so concurrent attempts of one subject run one after the other and
-- each sees the failures the earlier ones committed (a parallel burst cannot pass a guard together).
create function porta_private.rate_limit_require(
  p_scope text,
  p_subject text,
  p_limit integer,
  p_at timestamptz,
  p_window_seconds integer,
  p_windows integer default 1)
returns void
language plpgsql
volatile
set search_path = ''
as $$
begin
  perform porta_private.rate_limit_validate(p_scope, p_subject, p_window_seconds, p_windows, p_limit, true);
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_scope || ':' || p_subject, 0));
  if porta_private.rate_limit_used(p_scope, p_subject, p_at, p_window_seconds, p_windows) >= p_limit then
    raise exception 'rate-limited' using errcode = 'P0001';
  end if;
end;
$$;

-- 5. Trusted client IP (D-68) -------------------------------------------------------------------------
-- The Edge Function reduces the trusted client IP (IPv4 per address, IPv6 per /64) to a keyed digest
-- (HMAC-SHA256, lower-case hex, 64 characters) with a secret that never reaches SQL. This is the only
-- constructor of a subject for scope ip_invalid_link: a raw address does not pass it.
create function porta_private.rate_limit_ip_subject(p_ip_digest text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_digest text := pg_catalog.lower(p_ip_digest);
begin
  if v_digest is null or v_digest !~ '^[0-9a-f]{64}$' then
    raise exception 'rate-limit-invalid' using errcode = 'P0001';
  end if;
  return v_digest;
end;
$$;

-- 6. Privileges: nothing for any client role (the baseline default privileges already remove PUBLIC) ------
revoke all on function porta_private.rate_limit_validate(text, text, integer, integer, integer, boolean) from public, anon, authenticated;
revoke all on function porta_private.rate_limit_window_start(timestamptz, integer) from public, anon, authenticated;
revoke all on function porta_private.rate_limit_used(text, text, timestamptz, integer, integer) from public, anon, authenticated;
revoke all on function porta_private.rate_limit_purge(timestamptz, integer) from public, anon, authenticated;
revoke all on function porta_private.rate_limit_hit(text, text, timestamptz, integer, integer) from public, anon, authenticated;
revoke all on function porta_private.rate_limit_check(text, text, integer, timestamptz, integer, integer) from public, anon, authenticated;
revoke all on function porta_private.rate_limit_require(text, text, integer, timestamptz, integer, integer) from public, anon, authenticated;
revoke all on function porta_private.rate_limit_ip_subject(text) from public, anon, authenticated;

comment on table porta_private.rate_limit_buckets is
  'INF #108: server-only fixed-window counters, one row per (scope, subject, window_start). No client privilege; rows expire and are purged by the helpers.';
comment on function porta_private.rate_limit_window_start(timestamptz, integer) is
  'INF #108: start of the epoch-aligned window containing p_at (60 s = clock minute); the key of an E-08 summary.';
comment on function porta_private.rate_limit_used(text, text, timestamptz, integer, integer) is
  'INF #108: hits in the window of p_at and the previous p_windows - 1 windows. Read-only.';
comment on function porta_private.rate_limit_hit(text, text, timestamptz, integer, integer) is
  'INF #108: counts one event (atomic upsert) and returns the new total. Rolled back with the caller transaction.';
comment on function porta_private.rate_limit_check(text, text, integer, timestamptz, integer, integer) is
  'INF #108: atomic check-and-count; over the limit it counts nothing and returns allowed = false with the window key and a retry lower bound.';
comment on function porta_private.rate_limit_require(text, text, integer, timestamptz, integer, integer) is
  'INF #108: raises rate-limited when used >= p_limit; counts nothing; holds the subject advisory lock to the end of the transaction.';
comment on function porta_private.rate_limit_ip_subject(text) is
  'INF #108 / D-68: the keyed IP digest (64 hex) as a subject; a raw address raises rate-limit-invalid.';

commit;
