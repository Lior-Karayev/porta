-- P-F05.2 #92: the activity log, its two recording functions and list_my_access_events()
-- (migration 20270104090000_p_f05_access_events.sql; PRD P-F05.2 section 9), and the device_tokens table.
--
-- Covers on the server: AC-06.5 to AC-06.9, AC-06.17 to AC-06.24, AC-06.26, AC-06.61 to AC-06.65 and Q-32.
-- What happens between two sessions is in supabase/tests/concurrency/access_events_concurrency.sh.
-- Fixed UUIDs, no real data, everything rolls back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(103);

-- Helpers ----------------------------------------------------------------------------------------------
create function pg_temp.as_user(p_user text) returns void language sql as $$
  select set_config('request.jwt.claims', case when p_user is null then ''
    else json_build_object('sub', '00000000-0000-4000-8000-0000000045' || p_user, 'role', 'authenticated')::text end, true);
$$;
create function pg_temp.id(p text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000000045' || p)::uuid;
$$;
create function pg_temp.invitation(p text) returns uuid language sql as $$
  select id from public.invitations where permission_id = pg_temp.id(p);
$$;
-- A receipt of a permission; the request key is made from p_key.
create function pg_temp.receipt(p text, p_key text, p_at timestamptz, p_result text default 'GRANTED',
                                p_reason text default null, p_gate uuid default pg_temp.id('d1')) returns uuid language sql as $$
  select porta_private.record_gate_receipt(pg_temp.invitation(p), p_gate, md5(p_key), 'WEB', p_result, p_reason, 1, p_at);
$$;
-- What a caller sees: 'EMPTY', the guest names (or the reason of a summary) in order, or the failure.
create function pg_temp.seen(p_user text, p_permission uuid default null, p_result text default null)
returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user);
  return (select coalesce(string_agg(coalesce(l.guest_name_snapshot, l.reason_code), ',' order by l.n), 'EMPTY')
            from (select x.*, row_number() over () as n from public.list_my_access_events(p_permission, p_result) x) l);
exception when others then
  return sqlstate || ' ' || sqlerrm;
end;
$$;

-- Fixtures ---------------------------------------------------------------------------------------------
-- 01 resident A, 02 resident B, 03 administrator, 04 pending, 05 rejected, 06 removed, 07 no membership row.
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.id('0' || n), 'authenticated', 'authenticated', 'activity' || n || '@example.test',
       jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 7) n;
insert into public.communities (id, name, time_zone, join_code) values
  (pg_temp.id('a0'), 'Community A', 'Asia/Jerusalem', 'ACTVTEST2A'),
  (pg_temp.id('b0'), 'Community B', 'UTC',            'ACTVTEST2B');
insert into public.gates (id, community_id, name) values
  (pg_temp.id('d1'), pg_temp.id('a0'), 'North'), (pg_temp.id('d2'), pg_temp.id('b0'), 'Harbor');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select pg_temp.id('a0'), pg_temp.id(u), r, s, case when s = 'PENDING' then null else now() end
  from (values ('01', 'RESIDENT', 'APPROVED'), ('02', 'RESIDENT', 'APPROVED'), ('03', 'ADMIN', 'APPROVED'),
               ('04', 'RESIDENT', 'PENDING'), ('05', 'RESIDENT', 'REJECTED'), ('06', 'RESIDENT', 'REMOVED')) v(u, r, s);
update public.profiles set active_community_id = pg_temp.id('a0')
 where id in (select user_id from public.community_members where community_id = pg_temp.id('a0'));

-- c1 and c2 belong to A, c3 to B, c4 to c7 to the callers without an approved membership, c8 never gets a
-- row, c9 is A's permission in community B.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                max_openings, created_notify_on_entry, create_request_id)
select pg_temp.id(p), pg_temp.id(u), pg_temp.id(c), pg_temp.id(g), 'Guest ' || p, 'ONE_TIME',
       '2027-01-04 10:00:00+00', '2027-01-04 12:00:00+00', 5, true, md5(p)
  from (values ('c1', '01', 'a0', 'd1'), ('c2', '01', 'a0', 'd1'), ('c3', '02', 'a0', 'd1'), ('c4', '04', 'a0', 'd1'),
               ('c5', '05', 'a0', 'd1'), ('c6', '06', 'a0', 'd1'), ('c7', '07', 'a0', 'd1'), ('c9', '01', 'b0', 'd2')) v(p, u, c, g);
do $$ begin
  perform porta_private.create_invitation(p.id) from public.permissions p where p.id::text like '%45c_';
end $$;

-- Structure and privileges (AC-06.9) -------------------------------------------------------------------
select ok(c.relrowsecurity, c.relname || ': RLS is on') from pg_class c
 where c.oid in ('public.access_events'::regclass, 'public.device_tokens'::regclass) order by c.relname;
select is((select count(*) from pg_policies where tablename in ('access_events', 'device_tokens')), 0::bigint, 'no policy');
select table_privs_are('public', t, r, array[]::text[], r || ': no privilege on ' || t)
  from unnest(array['access_events', 'device_tokens']) t, unnest(array['anon', 'authenticated', 'service_role']) r;
select ok(not has_function_privilege(r, f, 'EXECUTE'), r || ' cannot execute ' || f)
  from unnest(array['anon', 'authenticated', 'service_role']) r,
       unnest(array['porta_private.record_gate_receipt(uuid,uuid,text,text,text,text,integer,timestamptz)',
                    'porta_private.record_rate_limit_summary(uuid,text,timestamptz)',
                    'porta_private.access_events_guard()']) f;
select is(has_function_privilege(r, 'public.list_my_access_events(uuid,text)', 'EXECUTE'), r = 'authenticated',
          r || ': execute on list_my_access_events')
  from unnest(array['anon', 'authenticated', 'service_role']) r;
select is_empty($$select conname from pg_constraint
                   where conrelid = 'public.access_events'::regclass and contype = 'f' and confdeltype <> 'a'$$,
  'no foreign key of the log deletes or changes events');

set local role authenticated;
select throws_ok(q, '42501', null, 'a signed-in client is refused: ' || q)
  from unnest(array['select * from public.access_events', 'insert into public.access_events (kind) values (null)',
                    'update public.access_events set attempt_count = 1', 'delete from public.access_events',
                    'select * from public.device_tokens']) q;
reset role;

-- record_gate_receipt() --------------------------------------------------------------------------------
create temporary table granted on commit drop as
  select porta_private.record_gate_receipt(pg_temp.invitation('c1'), pg_temp.id('d1'),
    'AAAAAAAA-0000-4000-8000-000000000001', 'APP', 'GRANTED', null, 4, '2027-01-04 10:05:00+00') as id;
select results_eq(
  $$select kind, permission_id, community_id, requested_gate_id, request_id, guest_name_snapshot, occurred_at, channel,
           result, reason_code, remaining_after, attempt_count
      from public.access_events where id = (select id from granted)$$,
  $$values ('RECEIPT', pg_temp.id('c1'), pg_temp.id('a0'), pg_temp.id('d1'), 'aaaaaaaa000040008000000000000001', 'Guest c1',
            '2027-01-04 10:05:00+00'::timestamptz, 'APP', 'GRANTED', null::text, 4, null::integer)$$,
  'a receipt takes the community, the permission and the name from the invitation, and a normalised request id');
select throws_ok(
  $$select porta_private.record_gate_receipt(pg_temp.invitation('c1'), pg_temp.id('d1'),
      'aaaaaaaa000040008000000000000001', 'WEB', 'DENIED', 'EXPIRED', null, '2027-01-04 10:06:00+00')$$,
  '23505', null, 'the same request again is a unique violation (AC-06.6)');
select is((select count(*) from public.access_events), 1::bigint, 'and one row exists (AC-06.6)');
select lives_ok($$select porta_private.record_gate_receipt(pg_temp.invitation('c3'), pg_temp.id('d1'),
      'aaaaaaaa000040008000000000000001', 'WEB', 'GRANTED', null, null, '2027-01-04 10:05:00+00')$$,
  'the same request id with another invitation is another request');

-- AC-06.23: impossible events
select throws_ok(
  format('select porta_private.record_gate_receipt(%L, %L, md5(%L), %L, %L, %L, %L::integer, %L::timestamptz)',
         inv, gate, label, channel, result, reason, remaining, at),
  'P0001', 'activity-event-invalid', 'refused: ' || label)
  from (values
    ('granted with a reason',      pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'GRANTED', 'EXPIRED',           null, '2027-01-04 10:00+00'),
    ('denied without a reason',    pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'DENIED',  null,                null, '2027-01-04 10:00+00'),
    ('receipt: RATE_LIMITED',      pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'DENIED',  'RATE_LIMITED',      null, '2027-01-04 10:00+00'),
    ('receipt: INVALID_LINK',      pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'DENIED',  'INVALID_LINK',      null, '2027-01-04 10:00+00'),
    ('receipt: DUPLICATE_REQUEST', pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'DENIED',  'DUPLICATE_REQUEST', null, '2027-01-04 10:00+00'),
    ('unknown reason',             pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'DENIED',  'BORED',             null, '2027-01-04 10:00+00'),
    ('unknown result',             pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'MAYBE',   null,                null, '2027-01-04 10:00+00'),
    ('no result',                  pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', null,      null,                null, '2027-01-04 10:00+00'),
    ('unknown channel',            pg_temp.invitation('c1'), pg_temp.id('d1'), 'SMS', 'GRANTED', null,                null, '2027-01-04 10:00+00'),
    ('no channel',                 pg_temp.invitation('c1'), pg_temp.id('d1'), null,  'GRANTED', null,                null, '2027-01-04 10:00+00'),
    ('negative remaining',         pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'GRANTED', null,                '-1', '2027-01-04 10:00+00'),
    ('no gate',                    pg_temp.invitation('c1'), null,             'WEB', 'GRANTED', null,                null, '2027-01-04 10:00+00'),
    ('no time',                    pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'GRANTED', null,                null, null),
    ('endless time',               pg_temp.invitation('c1'), pg_temp.id('d1'), 'WEB', 'GRANTED', null,                null, 'infinity'),
    ('unknown invitation',         pg_temp.id('ff'),         pg_temp.id('d1'), 'WEB', 'GRANTED', null,                null, '2027-01-04 10:00+00'),
    ('no invitation',              null,                     pg_temp.id('d1'), 'WEB', 'GRANTED', null,                null, '2027-01-04 10:00+00')
  ) v(label, inv, gate, channel, result, reason, remaining, at);
select throws_ok($$select porta_private.record_gate_receipt(pg_temp.invitation('c1'), pg_temp.id('d1'), 'nope', 'WEB', 'GRANTED', null, 1, now())$$,
  'P0001', 'invalid-request-key', 'a malformed request id is refused');
select is((select count(*) from public.access_events), 2::bigint, 'none of them stored anything (AC-06.23)');

-- AC-06.22: the caller's rollback takes the event back
do $$ begin
  begin
    perform pg_temp.receipt('c1', 'rolled back', '2027-01-04 10:10:00+00');
    raise exception 'the opening failed';
  exception when raise_exception then null;
  end;
end $$;
select is((select count(*) from public.access_events where request_id = md5('rolled back')), 0::bigint,
  'an event of a rolled-back opening is gone (AC-06.22)');

-- record_rate_limit_summary() (AC-06.7, AC-06.8) -------------------------------------------------------
do $$ begin
  for n in 1..30 loop
    perform porta_private.record_rate_limit_summary(pg_temp.invitation('c2'), case when n = 1 then 'APP' else 'WEB' end, '2027-01-04 10:20:00+00');
  end loop;
  perform porta_private.record_rate_limit_summary(pg_temp.invitation('c2'), 'WEB', '2027-01-04 10:21:00+00');
  for n in 1..3 loop
    perform porta_private.record_rate_limit_summary(null, 'WEB', '2027-01-04 10:20:00+00');
  end loop;
  perform porta_private.record_rate_limit_summary(null, 'WEB', '2027-01-04 10:21:00+00');
end $$;
select results_eq(
  $$select permission_id, community_id, requested_gate_id, occurred_at, channel, attempt_count from public.access_events
     where kind = 'RATE_LIMIT_SUMMARY' and invitation_id is not null order by occurred_at$$,
  $$values (pg_temp.id('c2'), pg_temp.id('a0'), pg_temp.id('d1'), '2027-01-04 10:20:00+00'::timestamptz, 'APP', 30),
           (pg_temp.id('c2'), pg_temp.id('a0'), pg_temp.id('d1'), '2027-01-04 10:21:00+00'::timestamptz, 'WEB', 1)$$,
  '30 calls in one minute are one row with count 30 and the first channel; the next minute is a second row (AC-06.8)');
select results_eq(
  $$select num_nonnulls(invitation_id, permission_id, community_id, requested_gate_id, request_id, guest_name_snapshot), attempt_count
      from public.access_events where kind = 'RATE_LIMIT_SUMMARY' and invitation_id is null order by occurred_at$$,
  $$values (0, 3), (0, 1)$$, 'invalid links share one row a minute that points at nothing (AC-06.7)');
select throws_ok(q, 'P0001', 'activity-event-invalid', 'refused: ' || q)
  from unnest(array[$$select porta_private.record_rate_limit_summary(pg_temp.id('ff'), 'WEB', '2027-01-04 10:20+00')$$,
                    $$select porta_private.record_rate_limit_summary(null, 'SMS', '2027-01-04 10:20+00')$$,
                    $$select porta_private.record_rate_limit_summary(null, null, '2027-01-04 10:20+00')$$,
                    $$select porta_private.record_rate_limit_summary(null, 'WEB', null)$$,
                    $$select porta_private.record_rate_limit_summary(null, 'WEB', '2027-01-04 10:20:01+00')$$,
                    $$select porta_private.record_rate_limit_summary(pg_temp.invitation('c2'), 'WEB', '2027-01-04 10:20:00.5+00')$$]) q;

-- The three row shapes, also for the table owner ---------------------------------------------------------
select throws_ok(q, '23514', null, 'the table refuses: ' || q)
  from unnest(array[
    $$insert into public.access_events (kind, occurred_at, channel, result) values ('RECEIPT', now(), 'WEB', 'GRANTED')$$,
    $$insert into public.access_events (kind, occurred_at, channel, result, reason_code) values ('RATE_LIMIT_SUMMARY', date_trunc('minute', now()), 'WEB', 'DENIED', 'RATE_LIMITED')$$,
    $$insert into public.access_events (kind, occurred_at, channel, result, reason_code, attempt_count) values ('RATE_LIMIT_SUMMARY', date_trunc('minute', now()), 'WEB', 'DENIED', null, 1)$$,
    $$insert into public.access_events (kind, permission_id, occurred_at, channel, result, reason_code, attempt_count) values ('RATE_LIMIT_SUMMARY', pg_temp.id('c1'), date_trunc('minute', now()), 'WEB', 'DENIED', 'RATE_LIMITED', 1)$$,
    $$insert into public.access_events (kind, occurred_at, channel, result, reason_code, attempt_count, guest_name_snapshot) values ('RATE_LIMIT_SUMMARY', date_trunc('minute', now()), 'WEB', 'DENIED', 'RATE_LIMITED', 1, 'Dana')$$]) q;

-- Append-only, tested as the table owner (AC-06.21, AC-06.61) --------------------------------------------
-- A row of today, so that the plain delete below is refused in every year.
select pg_temp.receipt('c7', 'today', porta_private.porta_now());
select throws_ok(q, 'P0001', 'activity-event-invalid', 'the log refuses: ' || q)
  from unnest(array[
    $$update public.access_events set attempt_count = attempt_count + 2 where kind = 'RATE_LIMIT_SUMMARY'$$,
    $$update public.access_events set attempt_count = attempt_count - 1 where attempt_count = 30$$,
    $$update public.access_events set attempt_count = attempt_count + 1, occurred_at = occurred_at - interval '1 day' where kind = 'RATE_LIMIT_SUMMARY'$$,
    $$update public.access_events set guest_name_snapshot = 'Someone else' where kind = 'RECEIPT'$$,
    $$update public.access_events set guest_name_snapshot = 'deleted', result = 'DENIED', reason_code = 'EXPIRED' where kind = 'RECEIPT'$$,
    $$update public.access_events set remaining_after = 9 where kind = 'RECEIPT'$$,
    $$update public.access_events set id = gen_random_uuid()$$,
    $$delete from public.access_events$$,
    $$truncate public.access_events$$,
    $$truncate public.access_events cascade$$]) q;
savepoint changes;
select lives_ok($$update public.access_events set attempt_count = attempt_count + 1 where kind = 'RATE_LIMIT_SUMMARY'$$,
  'the count of a summary may go up by 1');
select lives_ok($$update public.access_events set guest_name_snapshot = 'deleted' where kind = 'RECEIPT'$$,
  'the guest name of a receipt may become deleted (NFR-10)');
rollback to savepoint changes;

select pg_temp.receipt('c1', 'old', porta_private.porta_now() - interval '12 months');
select pg_temp.receipt('c1', 'almost old', porta_private.porta_now() - interval '12 months' + interval '1 minute');
select throws_ok($$delete from public.access_events where request_id = md5('almost old')$$, 'P0001', 'activity-event-invalid',
  'an event one minute younger than 12 months stays');
select lives_ok($$delete from public.access_events where request_id = md5('old')$$, 'an event of exactly 12 months can be removed');
select is((select count(*) from public.access_events where request_id = md5('old')), 0::bigint, 'and it is gone');
select throws_ok($$delete from public.permissions where id = pg_temp.id('c1')$$, '23503', null,
  'a permission with a history cannot be deleted');

-- list_my_access_events(): who sees what (AC-06.7, AC-06.17 to AC-06.19, AC-06.62) ---------------------------
select pg_temp.receipt('c' || n, 'no access ' || n, '2027-01-04 10:00:00+00') from generate_series(4, 7) n;
select pg_temp.receipt('c9', 'other community', '2027-01-04 11:59:00+00', p_gate => pg_temp.id('d2'));
select is(pg_temp.seen('01'), 'RATE_LIMITED,RATE_LIMITED,Guest c1,Guest c1',
  'A sees the events of both own permissions, newest first, and no row of an invalid link');
select is(pg_temp.seen('02'), 'Guest c3', 'B sees only their own event (AC-06.17)');
select is(pg_temp.seen('03'), 'EMPTY', 'an administrator who owns no permission sees nothing (AC-06.17)');
select is(pg_temp.seen('01', pg_temp.id('c3')), 'EMPTY', 'filtering by a permission of B gives an empty list (AC-06.18)');
select is(pg_temp.seen('01', pg_temp.id('c8')), 'EMPTY', 'and so does an unknown permission (AC-06.18)');
select is(pg_temp.seen(u), 'P0001 permission-not-allowed', 'refused: a caller who is ' || l || ' (AC-06.19)')
  from (values ('04', 'pending'), ('05', 'rejected'), ('06', 'removed'), ('07', 'without a membership'), (null, 'nobody')) v(u, l);
select throws_ok('set local role anon; select * from public.list_my_access_events()', '42501', null, 'anon is refused (AC-06.19)');

savepoint moved;
insert into public.community_members (community_id, user_id, role, status, decided_at)
values (pg_temp.id('b0'), pg_temp.id('01'), 'RESIDENT', 'APPROVED', now());
update public.profiles set active_community_id = pg_temp.id('b0') where id = pg_temp.id('01');
select is(pg_temp.seen('01'), 'Guest c9', 'after a move to B, only the events of B are returned (AC-06.62)');
select is(pg_temp.seen('01', pg_temp.id('c1')), 'EMPTY', 'also when the filter names a permission of A (AC-06.62)');
rollback to savepoint moved;

-- Filters, order and names (AC-06.5, AC-06.20, AC-06.24, AC-06.26, AC-06.63, AC-06.64) ------------------------
select pg_temp.receipt('c1', 'cancelled', '2027-01-04 10:30:00+00', 'DENIED', 'CANCELLED');
select pg_temp.receipt('c1', 'crafted gate', '2027-01-04 10:31:00+00', 'DENIED', 'GATE_NOT_ALLOWED', pg_temp.id('ee'));
select pg_temp.receipt('c1', 'gate of B', '2027-01-04 10:32:00+00', 'DENIED', 'GATE_NOT_ALLOWED', pg_temp.id('d2'));
select pg_temp.receipt('c1', 'same time ' || n, '2027-01-04 10:33:00+00', 'DENIED', 'EXPIRED') from generate_series(1, 5) n;
update public.permissions set guest_name = 'Renamed' where id = pg_temp.id('c1');
update public.gates set is_active = false where id = pg_temp.id('d1');
select pg_temp.as_user('01');
select results_eq(
  $$select reason_code, requested_gate_id, requested_gate_name, guest_name_snapshot
      from public.list_my_access_events(pg_temp.id('c1'), 'DENIED') where reason_code <> 'EXPIRED'$$,
  $$values ('GATE_NOT_ALLOWED', pg_temp.id('d2'), null::text, 'Guest c1'),
           ('GATE_NOT_ALLOWED', pg_temp.id('ee'), null,       'Guest c1'),
           ('CANCELLED',        pg_temp.id('d1'), 'North',    'Guest c1')$$,
  'denied events of one permission: the name of an inactive gate, none for an unknown or foreign gate, and the guest''s earlier name');
select is((select count(*) from public.list_my_access_events(pg_temp.id('c1'), 'DENIED')), 8::bigint, 'both filters apply together (AC-06.20)');
select is((select array_agg(distinct result) from public.list_my_access_events(null, 'GRANTED')), array['GRANTED'], 'the result filter alone (AC-06.20)');
select results_eq(
  $$select id from public.list_my_access_events(null, 'DENIED') where reason_code = 'EXPIRED'$$,
  $$select id from public.access_events where reason_code = 'EXPIRED' order by id desc$$,
  'events of the same time are ordered by id (AC-06.20)');
select is(pg_temp.seen('01', null, f), 'P0001 activity-filter-invalid', 'the filter "' || f || '" is refused (AC-06.64)')
  from unnest(array['granted', 'RATE_LIMITED', '']) f;

-- AC-06.65: 501 events of B, from the oldest to the newest
update public.gates set is_active = true where id = pg_temp.id('d1');
select count(pg_temp.receipt('c3', 'many ' || n, '2027-01-05 00:00:00+00'::timestamptz + n * interval '1 second'))
  from generate_series(1, 501) n;
select pg_temp.as_user('02');
select is((select array[count(*)::text, min(occurred_at)::text, max(occurred_at)::text] from public.list_my_access_events()),
  array['500', '2027-01-05 00:00:02+00'::timestamptz::text, '2027-01-05 00:08:21+00'::timestamptz::text],
  'of 501 matching events the newest 500 are returned (AC-06.65)');

-- device_tokens ------------------------------------------------------------------------------------------
insert into public.device_tokens (user_id, platform, push_token) values (pg_temp.id('07'), 'ANDROID', 'fid-45');
select throws_ok($$insert into public.device_tokens (user_id, platform, push_token) values (pg_temp.id('01'), 'ANDROID', 'fid-45')$$,
  '23505', null, 'a phone belongs to one account');
select throws_ok($$insert into public.device_tokens (user_id, platform, push_token) values (pg_temp.id('01'), 'IOS', 'fid-46')$$,
  '23514', null, 'Android only (D-36)');
insert into auth.users (id, aud, role, email, raw_user_meta_data)
values (pg_temp.id('08'), 'authenticated', 'authenticated', 'activity8@example.test', '{"full_name": "Test User 8"}');
insert into public.device_tokens (user_id, platform, push_token) values (pg_temp.id('08'), 'ANDROID', 'fid-48');
delete from auth.users where id = pg_temp.id('08');
select is((select count(*) from public.device_tokens where push_token = 'fid-48'), 0::bigint,
  'deleting an account without permissions deletes its phones; the others are deleted by #151 (Q-32)');

select * from finish();
rollback;
