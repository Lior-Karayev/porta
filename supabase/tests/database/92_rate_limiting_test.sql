-- INF #108: rate-limiting infrastructure (CONTRACTS.md section 9, K15; D-68; NFR-06; FD-04.10, FD-04.11).
--
-- What this file proves:
--   1. Structure and privileges: the counter table and every helper exist, no client role (and no fresh
--      login role) can touch them, RLS is on with no policy, and the table holds no IP-shaped column.
--   2. Windows: epoch-aligned fixed windows (clock minute and clock hour), invalid arguments refused.
--   3. Limits: 10 per minute per invitation (the 11th is refused, a refusal is not counted and does not
--      extend the lock-out, the next minute starts clean); 30 per 10 minutes per IP digest (the current
--      and previous 9 windows, the oldest window leaves the range); 5 failures per account per hour with the
--      rate_limit_require guard raising rate-limited; scopes and subjects are independent.
--   4. Retention: expired buckets are purged by the helpers, at most 25 per call.
--   5. The IP subject constructor accepts only a 64-hex digest, never a raw address.
--   6. Summaries: the upsert pattern proposed in CONTRACTS.md 9.6 (modelled on a temporary table, no E-08
--      object is touched): one row per window, two across a minute boundary, only denials are counted.
--   7. Serialisation: check and require hold the advisory lock of their subject to the end of the transaction.
-- The clock is always an explicit timestamp, so no test hook exists.
begin;

create extension if not exists pgtap with schema extensions;

select plan(103);

-- 1. Structure and privileges ---------------------------------------------------------------------------
select has_table('porta_private', 'rate_limit_buckets', 'the counter table exists');
select columns_are('porta_private', 'rate_limit_buckets',
  array['scope', 'subject', 'window_start', 'hits', 'expires_at'],
  'the counter table has no column that could hold an IP or any other personal value');
select ok((select relrowsecurity from pg_class where oid = 'porta_private.rate_limit_buckets'::regclass),
  'RLS is enabled on the counter table');
select is((select count(*)::int from pg_policies where schemaname = 'porta_private' and tablename = 'rate_limit_buckets'),
  0, 'no policy exists on the counter table (deny by default)');
select table_privs_are('porta_private', 'rate_limit_buckets', 'anon', array[]::text[], 'anon: no privilege on the counter table');
select table_privs_are('porta_private', 'rate_limit_buckets', 'authenticated', array[]::text[], 'authenticated: no privilege on the counter table');

select has_function('porta_private', 'rate_limit_window_start', array['timestamp with time zone', 'integer'], 'rate_limit_window_start exists');
select has_function('porta_private', 'rate_limit_used', array['text', 'text', 'timestamp with time zone', 'integer', 'integer'], 'rate_limit_used exists');
select has_function('porta_private', 'rate_limit_hit', array['text', 'text', 'timestamp with time zone', 'integer', 'integer'], 'rate_limit_hit exists');
select has_function('porta_private', 'rate_limit_check', array['text', 'text', 'integer', 'timestamp with time zone', 'integer', 'integer'], 'rate_limit_check exists');
select has_function('porta_private', 'rate_limit_require', array['text', 'text', 'integer', 'timestamp with time zone', 'integer', 'integer'], 'rate_limit_require exists');
select has_function('porta_private', 'rate_limit_ip_subject', array['text'], 'rate_limit_ip_subject exists');

create role zz_fresh_login login;
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'porta_private' and p.proname like 'rate\_limit\_%'
      and (has_function_privilege('anon', p.oid, 'EXECUTE')
        or has_function_privilege('authenticated', p.oid, 'EXECUTE')
        or has_function_privilege('zz_fresh_login', p.oid, 'EXECUTE'))),
  0, 'no rate_limit_* helper is executable by anon, authenticated or a fresh login role');
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'porta_private' and p.proname like 'rate\_limit\_%'
      and (not coalesce(p.proconfig @> array['search_path=""'], false)
           or p.proowner <> 'postgres'::regrole)),
  0, 'every rate_limit_* helper pins search_path to empty and is owned by postgres');

-- 2. Windows ----------------------------------------------------------------------------------------------
select is(porta_private.rate_limit_window_start('2026-12-21 12:00:59+00', 60), '2026-12-21 12:00:00+00'::timestamptz,
  'a 60 s window is the clock minute (12:00:59 starts at 12:00:00)');
select is(porta_private.rate_limit_window_start('2026-12-21 12:01:00+00', 60), '2026-12-21 12:01:00+00'::timestamptz,
  'the next minute starts at 12:01:00');
select is(porta_private.rate_limit_window_start('2026-12-21 14:59:59+02', 3600), '2026-12-21 12:00:00+00'::timestamptz,
  'a 3600 s window is the clock hour in UTC (14:59:59+02 starts at 12:00:00 UTC)');
select throws_ok($$select porta_private.rate_limit_window_start('2026-12-21 12:00:00+00', 0)$$, 'P0001', 'rate-limit-invalid',
  'a window of 0 s raises rate-limit-invalid');
select throws_ok($$select porta_private.rate_limit_window_start('2026-12-21 12:00:00+00', 86401)$$, 'P0001', 'rate-limit-invalid',
  'a window above one day raises rate-limit-invalid');
select throws_ok($$select porta_private.rate_limit_window_start(null, 60)$$, 'P0001', 'rate-limit-invalid',
  'a null instant raises rate-limit-invalid');
select throws_ok($$select porta_private.rate_limit_window_start('infinity', 60)$$, 'P0001', 'rate-limit-invalid',
  'an infinite instant raises rate-limit-invalid');

-- Argument checks (scope, subject, windows, limit) -------------------------------------------------------
select throws_ok($$select porta_private.rate_limit_used('Bad Scope', 'abc', '2026-12-21 12:00:00+00', 60)$$, 'P0001', 'rate-limit-invalid',
  'an upper-case scope raises rate-limit-invalid');
select throws_ok($$select porta_private.rate_limit_used('join_code', '', '2026-12-21 12:00:00+00', 60)$$, 'P0001', 'rate-limit-invalid',
  'an empty subject raises rate-limit-invalid');
select throws_ok($$select porta_private.rate_limit_used('join_code', '1.2.3.4', '2026-12-21 12:00:00+00', 60)$$, 'P0001', 'rate-limit-invalid',
  'a dotted address as a subject raises rate-limit-invalid');
select throws_ok($$select porta_private.rate_limit_used('join_code', 'abc', '2026-12-21 12:00:00+00', 60, 0)$$, 'P0001', 'rate-limit-invalid',
  'zero windows raises rate-limit-invalid');
select throws_ok($$select porta_private.rate_limit_used('join_code', 'abc', '2026-12-21 12:00:00+00', 60, 61)$$, 'P0001', 'rate-limit-invalid',
  'more than 60 windows raises rate-limit-invalid');
select throws_ok($$select * from porta_private.rate_limit_check('join_code', 'abc', 0, '2026-12-21 12:00:00+00', 60)$$, 'P0001', 'rate-limit-invalid',
  'a limit of 0 raises rate-limit-invalid');
select throws_ok($$select * from porta_private.rate_limit_check('join_code', 'abc', null, '2026-12-21 12:00:00+00', 60)$$, 'P0001', 'rate-limit-invalid',
  'a null limit raises rate-limit-invalid (it must never read as unlimited)');
select throws_ok($$select porta_private.rate_limit_require('join_code', 'abc', null, '2026-12-21 12:00:00+00', 60)$$, 'P0001', 'rate-limit-invalid',
  'rate_limit_require with a null limit raises rate-limit-invalid');

-- 3a. Per invitation: 10 per clock minute --------------------------------------------------------------------
-- The 11th request in the minute is refused, refusals are not counted and do not extend the lock-out.
-- Calls rate_limit_check n times (one call per loop turn: a lateral join over generate_series would be
-- materialised by the planner and call the function once) and returns how many were allowed.
create function pg_temp.allowed_count(p_scope text, p_subject text, p_limit integer, p_at timestamptz,
                                      p_window_seconds integer, p_n integer) returns integer
language plpgsql as $$
declare
  v_allowed integer := 0;
  v_row record;
begin
  for i in 1..p_n loop
    select * into v_row from porta_private.rate_limit_check(p_scope, p_subject, p_limit, p_at, p_window_seconds);
    if v_row.allowed then v_allowed := v_allowed + 1; end if;
  end loop;
  return v_allowed;
end;
$$;
select is(pg_temp.allowed_count('invitation', 'aa11', 10, '2026-12-21 12:00:10+00', 60, 10), 10,
  'invitation: the first 10 requests in the minute are allowed');
select is(
  (select used from porta_private.rate_limit_check('invitation', 'aa11', 10, '2026-12-21 12:00:40+00', 60)),
  10, 'invitation: the 11th request is refused and reports used = 10');
select is(
  (select allowed from porta_private.rate_limit_check('invitation', 'aa11', 10, '2026-12-21 12:00:41+00', 60)),
  false, 'invitation: the 12th request is also refused');
select is(porta_private.rate_limit_used('invitation', 'aa11', '2026-12-21 12:00:50+00', 60), 10,
  'invitation: refusals were not counted (still 10)');
select is(
  (select window_start from porta_private.rate_limit_check('invitation', 'aa11', 10, '2026-12-21 12:00:42+00', 60)),
  '2026-12-21 12:00:00+00'::timestamptz, 'invitation: a refusal returns the window key (the minute) for the summary row');
select is(
  (select retry_after_seconds from porta_private.rate_limit_check('invitation', 'aa11', 10, '2026-12-21 12:00:30+00', 60)),
  30, 'invitation: retry_after_seconds is the time to the end of the window (12:00:30 -> 30 s)');
select is(porta_private.rate_limit_used('invitation', 'aa11', '2026-12-21 12:00:59+00', 60), 10,
  'invitation: the previous minute keeps its own count');
select is(
  (select (allowed, used)::text from porta_private.rate_limit_check('invitation', 'aa11', 10, '2026-12-21 12:01:00+00', 60)),
  '(t,1)', 'invitation: the next minute starts clean (window reset) and the request is counted');
select is(
  (select allowed from porta_private.rate_limit_check('invitation', 'bb22', 10, '2026-12-21 12:00:41+00', 60)),
  true, 'invitation: another subject is independent');
select is(
  (select allowed from porta_private.rate_limit_check('join_code', 'aa11', 10, '2026-12-21 12:00:41+00', 60)),
  true, 'invitation: another scope with the same subject is independent');

-- 3b. Per IP digest: 30 over the current and the previous 9 minutes -----------------------------------------
-- 3 hits in each of 10 consecutive minutes = 30. The 31st request is refused; when the oldest minute leaves
-- the range, requests are accepted again (AC-08.7).
do $$
begin
  perform porta_private.rate_limit_hit('ip_invalid_link', porta_private.rate_limit_ip_subject(repeat('A', 64)),
    '2026-12-21 12:00:00+00'::timestamptz + (m * interval '1 minute'), 60, 10)
    from generate_series(0, 9) m, generate_series(1, 3) h;
end $$;
select is(
  porta_private.rate_limit_used('ip_invalid_link', repeat('a', 64), '2026-12-21 12:09:30+00', 60, 10), 30,
  'ip: 30 hits over 10 minutes are summed (the digest is stored lower-case)');
select is(
  (select (allowed, used)::text from porta_private.rate_limit_check('ip_invalid_link', repeat('a', 64), 30, '2026-12-21 12:09:45+00', 60, 10)),
  '(f,30)', 'ip: the 31st attempt is refused and not counted');
select is(
  (select retry_after_seconds from porta_private.rate_limit_check('ip_invalid_link', repeat('a', 64), 30, '2026-12-21 12:09:45+00', 60, 10)),
  15, 'ip: retry_after_seconds is the time until the oldest minute (12:00) leaves the range (12:10:00 - 12:09:45)');
select is(
  (select allowed from porta_private.rate_limit_check('ip_invalid_link', repeat('a', 64), 30, '2026-12-21 12:10:00+00', 60, 10)),
  true, 'ip: when the oldest minute leaves the 10-minute range, requests are accepted again');
select is(
  porta_private.rate_limit_used('ip_invalid_link', repeat('a', 64), '2026-12-21 12:10:00+00', 60, 10), 28,
  'ip: after the oldest minute left (3 hits) and the new request (1) the total is 28');
select is(
  (select allowed from porta_private.rate_limit_check('ip_invalid_link', repeat('b', 64), 30, '2026-12-21 12:09:45+00', 60, 10)),
  true, 'ip: another digest is not affected');

-- 3c. Per account: 5 wrong join codes per clock hour ------------------------------------------------------
select lives_ok($$select porta_private.rate_limit_require('join_code', 'user-1', 5, '2026-12-21 12:10:00+00', 3600)$$,
  'join code: the guard passes with no failure counted');
select is(porta_private.rate_limit_hit('join_code', 'user-1', '2026-12-21 12:10:00+00', 3600), 1,
  'join code: a counted failure returns the new total');
do $$
begin
  perform porta_private.rate_limit_hit('join_code', 'user-1', t, 3600)
    from unnest(array['2026-12-21 12:20:00+00', '2026-12-21 12:30:00+00', '2026-12-21 12:40:00+00']::timestamptz[]) t;
end $$;
select lives_ok($$select porta_private.rate_limit_require('join_code', 'user-1', 5, '2026-12-21 12:45:00+00', 3600)$$,
  'join code: the guard still passes after 4 failures');
select is(porta_private.rate_limit_hit('join_code', 'user-1', '2026-12-21 12:50:00+00', 3600), 5,
  'join code: the fifth failure makes the total 5');
select throws_ok($$select porta_private.rate_limit_require('join_code', 'user-1', 5, '2026-12-21 12:55:00+00', 3600)$$,
  'P0001', 'rate-limited', 'join code: after 5 failures in the hour the guard raises rate-limited (P0001, message = code)');
select is(porta_private.rate_limit_used('join_code', 'user-1', '2026-12-21 12:56:00+00', 3600), 5,
  'join code: the guard counted nothing');
select lives_ok($$select porta_private.rate_limit_require('join_code', 'user-1', 5, '2026-12-21 13:00:00+00', 3600)$$,
  'join code: the next clock hour starts clean (window reset)');
select lives_ok($$select porta_private.rate_limit_require('join_code', 'user-2', 5, '2026-12-21 12:55:00+00', 3600)$$,
  'join code: another account is independent');

-- 4. Retention ------------------------------------------------------------------------------------------------
-- 40 more buckets that expire at 13:01; at 14:00 they are all expired.
do $$
begin
  perform porta_private.rate_limit_hit('retention', 's' || i, '2026-12-21 13:00:00+00', 60) from generate_series(1, 40) i;
end $$;
select cmp_ok((select count(*)::int from porta_private.rate_limit_buckets where expires_at <= '2026-12-21 14:00:00+00'), '>', 25,
  'there are more than 25 expired buckets to purge');
select is(porta_private.rate_limit_purge('2026-12-21 14:00:00+00', 5), 5, 'purge removes at most the requested number of rows');
select cmp_ok((select count(*)::int from porta_private.rate_limit_buckets where expires_at <= '2026-12-21 14:00:00+00'), '>', 0,
  'expired buckets remain after a bounded purge');
do $$
begin
  perform porta_private.rate_limit_hit('join_code', 'user-3', '2026-12-21 14:00:00+00', 3600);
end $$;
select cmp_ok(porta_private.rate_limit_purge('2026-12-21 14:00:00+00', 1000), '>', 0, 'a large purge removes the remaining expired rows');
select is((select count(*)::int from porta_private.rate_limit_buckets where expires_at <= '2026-12-21 14:00:00+00'), 0,
  'no expired bucket remains after the purge');
select is(porta_private.rate_limit_used('join_code', 'user-3', '2026-12-21 14:00:30+00', 3600), 1,
  'a live bucket is never purged');

-- 5. IP subject constructor ---------------------------------------------------------------------------------
select is(porta_private.rate_limit_ip_subject(repeat('AB', 32)), repeat('ab', 32), 'a 64-hex digest is accepted and lower-cased');
select throws_ok($$select porta_private.rate_limit_ip_subject('203.0.113.7')$$, 'P0001', 'rate-limit-invalid', 'a raw IPv4 address is refused');
select throws_ok($$select porta_private.rate_limit_ip_subject('2001:db8::1')$$, 'P0001', 'rate-limit-invalid', 'a raw IPv6 address is refused');
select throws_ok($$select porta_private.rate_limit_ip_subject(repeat('a', 63))$$, 'P0001', 'rate-limit-invalid', 'a digest of 63 characters is refused');
select throws_ok($$select porta_private.rate_limit_ip_subject(null)$$, 'P0001', 'rate-limit-invalid', 'null is refused');

-- 5a. The IP scope accepts only constructor digests (INF #164, RQA-A-02) ---------------------------------------
-- Every helper refuses a raw address or prefix for a scope named ip_*, not only the constructor itself.
select throws_ok($$select porta_private.rate_limit_hit('ip_invalid_link', '203.0.113.7', '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: a raw IPv4 address is refused by rate_limit_hit');
select throws_ok($$select * from porta_private.rate_limit_check('ip_invalid_link', '2001:db8::1', 30, '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: a raw IPv6 address is refused by rate_limit_check');
select throws_ok($$select porta_private.rate_limit_used('ip_invalid_link', '2001:db8:1:2', '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: an IPv6 /64 prefix is refused by rate_limit_used');
select throws_ok($$select porta_private.rate_limit_require('ip_invalid_link', '203.0.113.7', 30, '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: a raw IPv4 address is refused by rate_limit_require');
select throws_ok($$select porta_private.rate_limit_hit('ip_invalid_link', '2001:db8:1:2::/64', '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: a prefix written with a slash is refused');
select throws_ok($$select porta_private.rate_limit_hit('ip_invalid_link', repeat('A', 64), '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: a digest in upper case is refused (the constructor lower-cases it)');
select throws_ok($$select porta_private.rate_limit_hit('ip_invalid_link', repeat('a', 63), '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: 63 hex characters are refused');
select throws_ok($$select porta_private.rate_limit_hit('ip_invalid_link', repeat('a', 65), '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: 65 hex characters are refused');
select throws_ok($$select porta_private.rate_limit_hit('ip_invalid_link', repeat('a', 63) || ':', '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'ip scope: 64 characters that are not all hex are refused');
select throws_ok($$select porta_private.rate_limit_hit('ip_other', '203.0.113.7', '2026-12-21 22:00:00+00', 60, 10)$$,
  'P0001', 'rate-limit-invalid', 'the rule is by prefix: any scope named ip_* takes only digests');
select lives_ok($$select porta_private.rate_limit_hit('join_code', 'user:1', '2026-12-21 22:00:00+00', 3600)$$,
  'other scopes keep the general subject rule (an account key with a colon is accepted)');
select is((select allowed from porta_private.rate_limit_check('ip_invalid_link', porta_private.rate_limit_ip_subject(repeat('C', 64)), 30, '2026-12-21 22:00:00+00', 60, 10)),
  true, 'ip scope: a digest made by the constructor is accepted');
-- The CHECK constraint is the second line of defence for any writer that skips the helpers.
select is((select count(*)::int from pg_constraint
            where conrelid = 'porta_private.rate_limit_buckets'::regclass and conname = 'rate_limit_buckets_ip_subject_digest'),
  1, 'the table has the CHECK that binds ip_* scopes to digests');
select throws_ok($$insert into porta_private.rate_limit_buckets (scope, subject, window_start, hits, expires_at)
  values ('ip_invalid_link', '203.0.113.7', '2026-12-21 22:00:00+00', 1, '2026-12-21 22:10:00+00')$$,
  '23514', null, 'the table refuses a raw IPv4 address for an ip scope');
select throws_ok($$insert into porta_private.rate_limit_buckets (scope, subject, window_start, hits, expires_at)
  values ('ip_invalid_link', repeat('A', 64), '2026-12-21 22:00:00+00', 1, '2026-12-21 22:10:00+00')$$,
  '23514', null, 'the table refuses an upper-case digest for an ip scope');
select is((select count(*)::int from porta_private.rate_limit_buckets
            where scope like 'ip\_%' and subject !~ '^[0-9a-f]{64}$'),
  0, 'no row of an ip scope holds anything but a 64 hex digest');

-- 5b. Purge on the deny path (INF #164, RQA-A-05) -----------------------------------------------------------------
-- 80 expired buckets of another scope; one subject of ip_invalid_link is allowed once (limit 1), then only denied.
insert into porta_private.rate_limit_buckets (scope, subject, window_start, hits, expires_at)
select 'retention2', 'x' || i, '2026-12-22 00:00:00+00', 1, '2026-12-22 00:01:00+00' from generate_series(1, 80) i;
select cmp_ok((select count(*)::int from porta_private.rate_limit_buckets where expires_at <= '2026-12-22 03:00:00+00'), '>', 75,
  'deny path: more than 75 expired buckets wait');
select is((select allowed from porta_private.rate_limit_check('ip_invalid_link', repeat('d', 64), 1, '2026-12-22 03:00:00+00', 60, 1)),
  true, 'deny path: the first call of the subject is allowed (limit 1)');
create temporary table purge_probe (before_count integer) on commit drop;
insert into purge_probe select count(*)::int from porta_private.rate_limit_buckets where expires_at <= '2026-12-22 03:00:00+00';
select is((select allowed from porta_private.rate_limit_check('ip_invalid_link', repeat('d', 64), 1, '2026-12-22 03:00:10+00', 60, 1)),
  false, 'deny path: the second call is denied');
select is((select before_count - (select count(*)::int from porta_private.rate_limit_buckets where expires_at <= '2026-12-22 03:00:00+00')
            from purge_probe),
  25, 'deny path: the denial removed 25 expired buckets (the bound)');
select is(porta_private.rate_limit_used('ip_invalid_link', repeat('d', 64), '2026-12-22 03:00:10+00', 60, 1), 1,
  'deny path: the denial counted nothing');

-- 6. Summary rows (the pattern of CONTRACTS.md 9.6, modelled on a temporary table) ----------------------------
-- One row per window; first denial inserts, each further denial adds one; a minute boundary gives a second
-- row. The temporary table stands in for E-08: no E-08 object exists or is touched.
create temporary table summary_model (window_start timestamptz primary key, attempt_count integer not null) on commit drop;
create function pg_temp.record_denial(p_at timestamptz) returns void language sql as $$
  insert into summary_model (window_start, attempt_count)
  values (porta_private.rate_limit_window_start(p_at, 60), 1)
  on conflict (window_start) do update set attempt_count = summary_model.attempt_count + 1
$$;
-- 30 requests on one invitation in one minute: 10 allowed, 20 denied and summarised; 5 more in the next minute.
do $$
declare
  v_at timestamptz;
  v_check record;
begin
  for i in 1..30 loop
    select * into v_check from porta_private.rate_limit_check('invitation', 'cc33', 10, '2026-12-21 20:00:40+00', 60);
    if not v_check.allowed then
      perform pg_temp.record_denial('2026-12-21 20:00:40+00');
    end if;
  end loop;
  for i in 1..5 loop
    select * into v_check from porta_private.rate_limit_check('invitation', 'cc33', 10, '2026-12-21 20:01:05+00', 60);
    if not v_check.allowed then
      perform pg_temp.record_denial('2026-12-21 20:01:05+00');
    end if;
  end loop;
end $$;
select is((select attempt_count from summary_model where window_start = '2026-12-21 20:00:00+00'), 20,
  'summaries: 30 requests in one minute give 10 allowed and one summary with attemptCount 20');
select is((select count(*)::int from summary_model), 1,
  'summaries: allowed requests in the next minute add no summary row');
select is((select array_agg(hits order by window_start) from porta_private.rate_limit_buckets where scope = 'invitation' and subject = 'cc33'),
  array[10, 5], 'summaries: denials added no hit; the minutes hold the 10 and the 5 allowed (the first minute is kept for the purge grace period)');
do $$
begin
  perform pg_temp.record_denial('2026-12-21 20:00:59+00');
  perform pg_temp.record_denial('2026-12-21 20:01:00+00');
end $$;
select is((select count(*)::int from summary_model), 2,
  'summaries: requests straddling a minute boundary give two summaries');
select is((select attempt_count from summary_model where window_start = '2026-12-21 20:00:00+00'), 21,
  'summaries: the first minute counts only its own denials (21)');

-- 7. Serialisation ---------------------------------------------------------------------------------------------
-- The advisory lock key is hashtextextended('<scope>:<subject>', 0); pg_locks shows it as classid (high 32 bits)
-- and objid (low 32 bits). Transaction-level locks stay until the end of the transaction.
create function pg_temp.holds_lock(p_key text) returns boolean language sql as $$
  select exists (select 1 from pg_locks
                  where locktype = 'advisory' and pid = pg_backend_pid() and granted
                    and ((classid::bigint << 32) | objid::bigint) = pg_catalog.hashtextextended(p_key, 0))
$$;
select is(pg_temp.holds_lock('join_code:user-9'), false, 'no advisory lock is held for a subject nobody checked');
do $$
begin
  perform porta_private.rate_limit_require('join_code', 'user-9', 5, '2026-12-21 21:00:00+00', 3600);
end $$;
select is(pg_temp.holds_lock('join_code:user-9'), true,
  'rate_limit_require holds the advisory lock of its subject to the end of the transaction');
select is(pg_temp.holds_lock('join_code:user-10'), false, 'the lock is per subject');
do $$
begin
  perform * from porta_private.rate_limit_check('join_code', 'user-10', 5, '2026-12-21 21:00:00+00', 3600);
end $$;
select is(pg_temp.holds_lock('join_code:user-10'), true, 'rate_limit_check holds the advisory lock of its subject');

-- 8. Transaction guarantees (INF #168, RQA-B-02, B-08) ------------------------------------------------------------
-- (a) The subject lock taken above is transaction-level: a session-level unlock finds nothing to release
-- (it would return true, and the lock would never end on a pooled connection, for pg_advisory_lock).
select is(pg_advisory_unlock(pg_catalog.hashtextextended('join_code:user-9', 0)), false,
  'the subject lock is transaction-level: a session-level unlock finds no lock to release');
-- (c) A counted event is part of the caller's transaction: a hit followed by a raise is rolled back (CONTRACTS.md 9.3).
do $$
begin
  begin
    perform porta_private.rate_limit_hit('join_code', 'user-rb', '2026-12-21 22:00:00+00', 3600);
    raise exception 'boom';
  exception when others then
    null;
  end;
end $$;
select is(porta_private.rate_limit_used('join_code', 'user-rb', '2026-12-21 22:00:00+00', 3600), 0,
  'a counted hit followed by a raise is rolled back: the failure must be returned as data, not raised');
-- B-08: a purge removes only buckets that expired more than one minute before its p_at (concurrent transactions
-- have different p_at values: the start of each).
select porta_private.rate_limit_hit('purge_grace', 's1', '2026-12-22 08:00:00+00', 60) is not null as hit_made \gset
select is((select count(*)::int from porta_private.rate_limit_buckets where scope = 'purge_grace'), 1, 'purge grace: the bucket exists');
select porta_private.rate_limit_purge('2026-12-22 08:01:30+00', 1000) >= 0 as purged \gset
select is((select count(*)::int from porta_private.rate_limit_buckets where scope = 'purge_grace'), 1,
  'purge grace: 30 s after the bucket expired it is still there (a concurrent transaction with an earlier p_at may count it)');
select porta_private.rate_limit_purge('2026-12-22 08:02:01+00', 1000) >= 0 as purged2 \gset
select is((select count(*)::int from porta_private.rate_limit_buckets where scope = 'purge_grace'), 0,
  'purge grace: more than a minute after it expired the bucket is removed');
-- B-09: check and require validate the isolation level (the two-session script proves the refusal).
select is((select provolatile::text from pg_proc where oid = 'porta_private.rate_limit_validate(text, text, integer, integer, integer, boolean)'::regprocedure),
  's', 'the argument check is STABLE (it reads transaction_isolation)');

-- Client roles cannot call the helpers (privilege refused, 42501) ---------------------------------------------
set local role authenticated;
select throws_ok($$select porta_private.rate_limit_used('join_code', 'abc', now(), 3600)$$, '42501', null,
  'authenticated cannot call rate_limit_used');
select throws_ok($$select * from porta_private.rate_limit_check('join_code', 'abc', 5, now(), 3600)$$, '42501', null,
  'authenticated cannot call rate_limit_check');
reset role;
set local role anon;
select throws_ok($$select porta_private.rate_limit_hit('join_code', 'abc', now(), 3600)$$, '42501', null,
  'anon cannot call rate_limit_hit');
reset role;

select * from finish();

rollback;
