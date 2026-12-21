-- Migration: bind the per-IP rate-limit scope to the digest constructor (INF #164; RQA-A-02, RQA-A-05)
-- Owner (D-57): Lior shared (INF)          Implemented by: porta-supabase-engineer
--
-- Why: 20261221051500_rate_limiting_infrastructure.sql says in a comment that its subject rule "refuses
-- anything that could be an IP address". It does not: the rule '^[0-9a-z:_-]{1,128}$' accepts a raw IPv4
-- address (203.0.113.7), a raw IPv6 address (2001:db8::1) and an IPv6 prefix (2001:db8:1:2), and nothing
-- forced a subject of an IP scope to come from rate_limit_ip_subject (the keyed digest of D-68). That comment
-- is wrong and is superseded by the column comment below (a merged migration is never edited).
--
-- What this does (forward-only; no object is dropped, nothing is deleted by the migration itself):
--   1. Every scope whose name starts with ip_ (today only ip_invalid_link) takes only a subject of exactly
--      64 lower-case hex characters, the output of porta_private.rate_limit_ip_subject. A dotted or colon
--      address, a prefix and a digest in upper case are all refused with rate-limit-invalid, in the shared
--      argument check (rate_limit_validate, used by every helper) and, as a second line, by a CHECK
--      constraint on the table. The other scopes are not affected.
--   2. rate_limit_check also purges expired buckets when it denies (RQA-A-05): until now only
--      rate_limit_hit purged, so a subject that was only ever denied left expired rows behind. Retention is
--      documented in the comments below: every rate_limit_hit and every rate_limit_check, allowed or denied,
--      removes at most 25 expired rows of the whole table; rate_limit_used and rate_limit_require never write
--      (require raises, so a purge in it would be rolled back).
--
-- The two functions are replaced with CREATE OR REPLACE (same signatures), so their grants stay: no client
-- role has any. The contract for a valid digest is unchanged.

begin;

-- 1. The IP scope accepts digests only ---------------------------------------------------------------------
create or replace function porta_private.rate_limit_validate(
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
     -- A scope that names an IP takes only the keyed digest made by rate_limit_ip_subject (D-68): 64 lower-case
     -- hex characters. A raw IPv4 or IPv6 address and an IPv6 prefix never pass.
     or (pg_catalog.left(p_scope, 3) = 'ip_' and p_subject !~ '^[0-9a-f]{64}$')
     or p_window_seconds is null or p_window_seconds < 1 or p_window_seconds > 86400
     or p_windows is null or p_windows < 1 or p_windows > 60
     or (p_check_limit and (p_limit is null or p_limit < 1)) then
    raise exception 'rate-limit-invalid' using errcode = 'P0001';
  end if;
end;
$$;

-- Second line of defence on the table: whatever writes a row, an ip_ scope holds only a digest.
alter table porta_private.rate_limit_buckets
  add constraint rate_limit_buckets_ip_subject_digest
  check (scope !~ '^ip_' or subject ~ '^[0-9a-f]{64}$');

-- 2. Purge on the deny path -------------------------------------------------------------------------------
create or replace function porta_private.rate_limit_check(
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
    -- A denial counts nothing, but it still removes expired rows (at most 25), so a subject that is only ever
    -- denied does not leave the table growing (RQA-A-05). Done after the answer is computed, so it cannot change it.
    perform porta_private.rate_limit_purge(p_at);
  else
    allowed := true;
    used := porta_private.rate_limit_hit(p_scope, p_subject, p_at, p_window_seconds, p_windows);
    retry_after_seconds := 0;
  end if;
  return next;
end;
$$;

-- 3. Comments (the documentation of record) --------------------------------------------------------------
comment on column porta_private.rate_limit_buckets.subject is
  'INF #108/#164: an opaque key of 1 to 128 characters [0-9a-z:_-] (a token digest, a user id as text, a keyed digest). The character rule does NOT keep an address out: for the scopes named ip_* the subject must be exactly 64 lower-case hex characters (porta_private.rate_limit_ip_subject, D-68), enforced by rate_limit_validate and a CHECK; no raw IP is ever stored.';
comment on table porta_private.rate_limit_buckets is
  'INF #108: server-only fixed-window counters, one row per (scope, subject, window_start). No client privilege. Retention: a row expires when its last window ends and is removed by the next rate_limit_hit or rate_limit_check (allowed or denied) of any subject, at most 25 rows per call; rate_limit_used and rate_limit_require never write.';
comment on function porta_private.rate_limit_check(text, text, integer, timestamptz, integer, integer) is
  'INF #108/#164: atomic check-and-count; over the limit it counts nothing, returns allowed = false with the window key and a retry lower bound, and purges up to 25 expired buckets.';
comment on function porta_private.rate_limit_validate(text, text, integer, integer, integer, boolean) is
  'INF #108/#164: the one argument check of the rate_limit_* helpers; an ip_* scope takes only a 64 lower-case hex subject.';

commit;
