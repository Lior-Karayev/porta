-- Migration: rate-limit purge grace period and the isolation-level precondition (INF #168; RQA-B-08, RQA-B-09; CONTRACTS.md 9.3)
-- Owner (D-57): Lior shared (INF)          Implemented by: porta-supabase-engineer
--
-- Two corrections to the helpers of 20261221051500_rate_limiting_infrastructure.sql (and of 20261221090000, whose ip_ rule
-- rate_limit_validate keeps), written as forward `create or replace function` (same signatures, so the privileges stay):
--
--   RQA-B-08. p_at is porta_now(), the start of the caller's transaction, so two concurrent callers have different
--   clocks. A caller with a later p_at could delete a bucket that a caller with an earlier p_at still counts (an
--   undercount) or still upserts into (a row lock outside the documented lock order, possibly a deadlock at a minute
--   boundary). rate_limit_purge now removes only buckets that expired MORE THAN ONE MINUTE before p_at, which covers
--   any transaction shorter than a minute.
--
--   RQA-B-09. The advisory lock of rate_limit_check and rate_limit_require serialises callers and gives a fresh view
--   only under READ COMMITTED (each statement of a volatile function takes a new snapshot after the lock). Under
--   REPEATABLE READ or SERIALIZABLE the snapshot of the caller that waited is older than the commit it waited for,
--   so a burst could pass the guard. Both functions now refuse any other isolation level with rate-limit-invalid
--   (PostgREST runs every request in a READ COMMITTED transaction, the PostgreSQL default, so no client is affected).
--
-- Forward-only; nothing existing is removed.

begin;

create or replace function porta_private.rate_limit_validate(
  p_scope text,
  p_subject text,
  p_window_seconds integer,
  p_windows integer,
  p_limit integer default null,
  p_check_limit boolean default false)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if p_scope is null or p_scope !~ '^[a-z][a-z0-9_]{0,39}$'
     or p_subject is null or p_subject !~ '^[0-9a-z:_-]{1,128}$'
     -- An ip_ scope takes only the keyed digest made by rate_limit_ip_subject (20261221090000, #164).
     or (pg_catalog.left(p_scope, 3) = 'ip_' and p_subject !~ '^[0-9a-f]{64}$')
     or p_window_seconds is null or p_window_seconds < 1 or p_window_seconds > 86400
     or p_windows is null or p_windows < 1 or p_windows > 60
     or (p_check_limit and (p_limit is null or p_limit < 1)) then
    raise exception 'rate-limit-invalid' using errcode = 'P0001';
  end if;
  -- check and require take the advisory lock and rely on a new snapshot after it: READ COMMITTED only (RQA-B-09).
  if p_check_limit and pg_catalog.current_setting('transaction_isolation') <> 'read committed' then
    raise exception 'rate-limit-invalid' using errcode = 'P0001';
  end if;
end;
$$;

create or replace function porta_private.rate_limit_purge(p_at timestamptz, p_max integer default 25)
returns integer
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_removed integer;
begin
  -- A bucket is removed only when it expired more than a minute before p_at: concurrent transactions have
  -- different p_at values (the start of each), and a later one must not delete what an earlier one still uses.
  delete from porta_private.rate_limit_buckets b
   where b.ctid = any (array(
     select x.ctid
       from porta_private.rate_limit_buckets x
      where x.expires_at <= p_at - pg_catalog.make_interval(mins => 1)
      order by x.expires_at
      limit greatest(coalesce(p_max, 0), 0)
        for update skip locked));
  get diagnostics v_removed = row_count;
  return v_removed;
end;
$$;

comment on function porta_private.rate_limit_purge(timestamptz, integer) is
  'INF #108/#168: removes buckets that expired more than one minute before p_at (grace for concurrent transactions), at most p_max rows.';
comment on function porta_private.rate_limit_validate(text, text, integer, integer, integer, boolean) is
  'INF #108/#168: argument checks; with p_check_limit (check and require) it also refuses any isolation level but READ COMMITTED.';

commit;
