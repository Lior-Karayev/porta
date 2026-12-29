-- P-F02.2 #86: create_one_time_permission(), list_my_permissions(), get_permission() and their helpers
-- (migration 20261229090000_p_f02_one_time_permission_rpcs.sql; PRD P-F02.2 sections 8, 9 and 11).
--
-- Covers the server part of AC-01.1, AC-01.5, AC-01.12, AC-01.13, AC-01.20, AC-01.22 to AC-01.24, AC-01.32,
-- AC-01.34, AC-01.35 and AC-01.38. Two sessions at once (AC-01.33) are in
-- supabase/tests/concurrency/create_permission_concurrency.sh. Every caller state is in 97_.
-- Fixed UUIDs, no real data, everything rolls back. No test prints a token.
begin;

create extension if not exists pgtap with schema extensions;

select plan(84);

-- Fixtures ---------------------------------------------------------------------------------------------------
-- Residents 1 and 2 and administrator 3 in community A; resident 1 is also approved in community B.
create function pg_temp.id(p_tail text) returns uuid language sql immutable as
  $$ select ('41000000-0000-4000-8000-' || lpad(p_tail, 12, '0'))::uuid $$;

insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.id(n::text), 'authenticated', 'authenticated', 'p41-' || n || '@example.test',
       jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 3) n;
insert into public.communities (id, name, time_zone, join_code) values
  (pg_temp.id('a0'), 'Community A', 'Asia/Jerusalem', 'PRPCTESTAA'),
  (pg_temp.id('b0'), 'Community B', 'Asia/Jerusalem', 'PRPCTESTBB');
insert into public.gates (id, community_id, name, is_active) values
  (pg_temp.id('a1'), pg_temp.id('a0'), 'Main gate', true),
  (pg_temp.id('a2'), pg_temp.id('a0'), 'Old gate', false),
  (pg_temp.id('a3'), pg_temp.id('a0'), 'Side gate', true),
  (pg_temp.id('b1'), pg_temp.id('b0'), 'Gate of B', true);
insert into public.community_members (community_id, user_id, role, status, decided_at)
select pg_temp.id(c), pg_temp.id(u), r, 'APPROVED', now()
  from (values ('a0', '1', 'RESIDENT'), ('a0', '2', 'RESIDENT'), ('a0', '3', 'ADMIN'), ('b0', '1', 'RESIDENT')) f(c, u, r);
update public.profiles set active_community_id = pg_temp.id('a0') where id::text like '41000000-%';

create function pg_temp.as_user(p_user text) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.id(p_user), 'role', 'authenticated')::text, true);
$$;

-- Call the create function with a valid request in which the given values are replaced: {"p_max_openings": 21}.
-- A test names only the value it is about. An explicit null is sent as null.
create function pg_temp.call_create(p_change jsonb) returns jsonb language plpgsql as $$
declare
  a jsonb := jsonb_build_object(
    'p_create_request_id', repeat('1', 32), 'p_guest_name', 'Noa', 'p_gate_id', pg_temp.id('a1'),
    'p_valid_from', date_trunc('hour', now()) - interval '1 hour',
    'p_valid_until', date_trunc('hour', now()) + interval '4 hours',
    'p_max_openings', 2, 'p_notify_on_entry', true, 'p_created_via', 'FORM', 'p_from_draft', false) || p_change;
begin
  return public.create_one_time_permission(
    a ->> 'p_create_request_id', a ->> 'p_guest_name', (a ->> 'p_gate_id')::uuid,
    (a ->> 'p_valid_from')::timestamptz, (a ->> 'p_valid_until')::timestamptz, (a ->> 'p_max_openings')::integer,
    (a ->> 'p_notify_on_entry')::boolean, a ->> 'p_created_via', (a ->> 'p_from_draft')::boolean);
end;
$$;
-- The refusal of such a call, or 'ok'. Whatever the call stored is taken back.
create function pg_temp.refusal(p_change jsonb) returns text language plpgsql as $$
begin
  perform pg_temp.call_create(p_change);
  raise exception 'ok';
exception when others then
  return sqlerrm;
end;
$$;
create function pg_temp.rows_of(p_user text) returns integer language sql as
  $$ select count(*)::int from public.permissions where resident_id = pg_temp.id(p_user) $$;

-- Helpers ----------------------------------------------------------------------------------------------------
select is(porta_private.dart_trim(E'\uFEFF\u3000\u00A0\t Noa \u2003\n'), 'Noa', 'dart_trim removes what the app removes');
select is(porta_private.dart_trim(E'Noa\u200B'), E'Noa\u200B', 'dart_trim keeps a zero-width space, as the app does');

-- permission_status: one row for each branch and each edge (FD-02.08, AC-01.38).
select is(
  porta_private.permission_status(s.stored, '2027-01-17T08:00:00Z', '2027-01-17T12:00:00Z', s.used, 2, s.at::timestamptz),
  s.expected, 'status: ' || s.label)
from (values
  ('ACTIVE',    0, '2027-01-17T07:59:59.999Z', 'SCHEDULED', '1 ms before the start'),
  ('ACTIVE',    0, '2027-01-17T08:00:00Z',     'ACTIVE',    'at the start'),
  ('ACTIVE',    1, '2027-01-17T12:00:00Z',     'ACTIVE',    'at exactly the end (AC-01.38)'),
  ('ACTIVE',    1, '2027-01-17T12:00:00.001Z', 'EXPIRED',   '1 ms after the end (AC-01.38)'),
  ('ACTIVE',    2, '2027-01-17T09:00:00Z',     'EXHAUSTED', 'every opening used'),
  ('ACTIVE',    2, '2027-01-17T13:00:00Z',     'EXPIRED',   'used up and ended: the end wins'),
  ('SUSPENDED', 2, '2027-01-17T13:00:00Z',     'SUSPENDED', 'suspended wins over the end'),
  ('CANCELLED', 0, '2027-01-17T09:00:00Z',     'CANCELLED', 'cancelled')
) s(stored, used, at, expected, label);

-- one_time_input_is_valid: the one-time and name cases of test/fixtures/permission_rule_vectors.json (AC-01.32).
select is(
  porta_private.one_time_input_is_valid('Noa', v.f::timestamp at time zone 'Asia/Jerusalem',
    v.u::timestamp at time zone 'Asia/Jerusalem', 2, '2027-01-01T00:00:00Z'),
  v.expected, 'vector: ' || v.id)
from (values
  ('AC-01.6 exactly 168 h, no clock change', '2027-01-17T10:00', '2027-01-24T10:00', true),
  ('AC-01.7 autumn, 169 h',                  '2027-10-24T10:00', '2027-10-31T10:00', false),
  ('AC-01.7 autumn, exactly 168 h',          '2027-10-24T10:00', '2027-10-31T09:00', true),
  ('AC-01.7 spring, 167 h',                  '2027-03-23T10:00', '2027-03-30T10:00', true),
  ('AC-01.2 end equal to start',             '2027-01-17T10:00', '2027-01-17T10:00', false)
) v(id, f, u, expected);
select is(
  porta_private.one_time_input_is_valid(v.name, '2027-01-17T08:00:00Z', '2027-01-17T12:00:00Z', 2, '2027-01-01T00:00:00Z'),
  v.expected, 'vector: ' || v.id)
from (values
  ('60 plain letters', repeat('a', 60), true),
  ('61 plain letters', repeat('a', 61), false),
  ('Hebrew with niqqud: each mark counts', 'נֹעָה', true),
  ('an emoji is one code point', 'Noa 🎉', true),
  ('spaces only', '   ', false)
) v(id, name, expected);
select is(
  array[
    porta_private.one_time_input_is_valid(repeat('🎉', 60), '2027-01-17T08:00:00Z', '2027-01-17T12:00:00Z', 2, '2027-01-01T00:00:00Z'),
    porta_private.one_time_input_is_valid(repeat('🎉', 61), '2027-01-17T08:00:00Z', '2027-01-17T12:00:00Z', 2, '2027-01-01T00:00:00Z')],
  array[true, false],
  'the name limit counts code points, not bytes');
select is(
  array[
    porta_private.one_time_input_is_valid('Noa', '2027-01-17T08:00:00Z', '2027-01-17T12:00:00Z', 2, '2027-01-17T11:59:59.999Z'),
    porta_private.one_time_input_is_valid('Noa', '2027-01-17T08:00:00Z', '2027-01-17T12:00:00Z', 2, '2027-01-17T12:00:00Z'),
    porta_private.one_time_input_is_valid('Noa', '2029-12-31T08:00:00Z', '2030-01-01T00:00:00Z', 2, '2027-01-01T00:00:00Z'),
    porta_private.one_time_input_is_valid('Noa', '2029-12-31T08:00:00Z', '2030-01-01T00:00:01Z', 2, '2027-01-01T00:00:00Z')],
  array[true, false, true, false],
  'the end is later than now (AC-01.21), and at most 1096 days away');

-- Create (AC-01.1, AC-01.22) ---------------------------------------------------------------------------------
select pg_temp.as_user('1');
create temporary table made on commit drop as
  select pg_temp.call_create(jsonb_build_object(
    'p_create_request_id', 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA', 'p_guest_name', E' Noa\u3000',
    'p_notify_on_entry', false, 'p_created_via', 'AI_DRAFT')) as v;
select results_eq(
  $$select guest_name, type, gate_id, max_openings, used_openings, stored_status, notify_on_entry, created_notify_on_entry,
           created_via, create_request_id, resident_id, community_id
      from public.permissions where resident_id = pg_temp.id('1')$$,
  $$values ('Noa', 'ONE_TIME', pg_temp.id('a1'), 2, 0, 'ACTIVE', false, false, 'AI_DRAFT',
            'aaaaaaaaaaaa4aaa8aaaaaaaaaaaaaaa', pg_temp.id('1'), pg_temp.id('a0'))$$,
  'the stored row: trimmed name, normalised key, notification and source as sent, owner and community from the session');
select is((select count(*)::int from public.invitations i join public.permissions p on p.id = i.permission_id
            where p.resident_id = pg_temp.id('1')), 1, 'the invitation exists too (FD-02.18)');
select ok((select public.link_for((v ->> 'id')::uuid) ~ '^[A-Za-z0-9_-]{43}$' from made), 'and its owner can read the link');
select set_eq($$select jsonb_object_keys(v) from made$$,
  $$select column_name::text from information_schema.columns
     where table_schema = 'public' and table_name = 'permissions'
       and column_name not in ('created_notify_on_entry', 'start_date', 'end_date')
    union all values ('status'), ('next_window_start'), ('next_window_end'), ('remaining_openings'), ('server_time')$$,
  'the view has every column but created_notify_on_entry and the recurring dates, and the five computed values');
select is((select array[v ->> 'status', v ->> 'remaining_openings', v ->> 'next_window_end'] from made),
  (select array['ACTIVE', '2', v ->> 'valid_until'] from made), 'the computed values');
select ok((select (v ->> 'server_time')::timestamptz between now() and clock_timestamp()
              and v ->> 'server_time' = v ->> 'created_at' from made), 'one server instant for the whole answer (NFR-12)');

-- Repeats (AC-01.5, AC-01.34, D-66) --------------------------------------------------------------------------
create function pg_temp.again(p_change jsonb) returns text language sql as $$
  select pg_temp.call_create(jsonb_build_object(
    'p_create_request_id', repeat('a', 12) || '4aaa8' || repeat('a', 15), 'p_notify_on_entry', false,
    'p_created_via', 'AI_DRAFT') || p_change) ->> 'id';
$$;
select is(pg_temp.again('{}'), (select v ->> 'id' from made), 'the same request again returns the first permission');
update public.permissions set notify_on_entry = true where resident_id = pg_temp.id('1');
select is(pg_temp.again('{}'), (select v ->> 'id' from made), 'also after the notification was changed (AC-01.34)');
update public.gates set is_active = false where id = pg_temp.id('a1');
select is(pg_temp.again('{}'), (select v ->> 'id' from made), 'also after the gate was turned off');
update public.gates set is_active = true where id = pg_temp.id('a1');
select throws_ok(format('select pg_temp.again(%L)', c.change), 'P0001', 'permission-request-reused',
  'the same key with another ' || c.label)
from (values
  ('name', '{"p_guest_name": "Dan"}'), ('gate', jsonb_build_object('p_gate_id', pg_temp.id('a3'))::text),
  ('start', '{"p_valid_from": "2020-01-17T08:00:00Z"}'), ('end', '{"p_valid_until": "2020-01-17T08:00:00Z"}'),
  ('limit', '{"p_max_openings": 3}'), ('notification', '{"p_notify_on_entry": true}'),
  ('source', '{"p_created_via": "FORM"}'), ('name: none at all', '{"p_guest_name": null}')) c(label, change);
select is(pg_temp.again('{"p_guest_name": "Dan", "p_max_openings": 9, "p_from_draft": true}'), (select v ->> 'id' from made),
  'a draft is converted once: the first permission is returned whatever the values (PD-F02-12)');
select is(array[pg_temp.rows_of('1'), (select count(*)::int from public.invitations i
            join public.permissions p on p.id = i.permission_id where p.resident_id = pg_temp.id('1'))], array[1, 1],
  'after all of that there is one permission and one invitation');
select pg_temp.as_user('2');
select isnt(pg_temp.again('{}'), (select v ->> 'id' from made), 'the same key of another resident is another permission');

-- Refusals (AC-01.24, AC-01.32) ------------------------------------------------------------------------------
select is(pg_temp.refusal('{}'), 'ok', 'control: the unchanged request passes');
select is(pg_temp.refusal(c.change::jsonb), c.expected, 'refused: ' || c.label)
from (values
  ('no name',                    '{"p_guest_name": null}',                 'permission-invalid'),
  ('a name of U+3000 and U+FEFF', jsonb_build_object('p_guest_name', E'\u3000\uFEFF')::text, 'permission-invalid'),
  ('no gate',                    '{"p_gate_id": null}',                    'permission-invalid'),
  ('an unknown gate',            jsonb_build_object('p_gate_id', pg_temp.id('ff'))::text, 'permission-invalid'),
  ('an inactive gate',           jsonb_build_object('p_gate_id', pg_temp.id('a2'))::text, 'permission-invalid'),
  ('a gate of another community', jsonb_build_object('p_gate_id', pg_temp.id('b1'))::text, 'permission-invalid'),
  ('no start',                   '{"p_valid_from": null}',                 'permission-invalid'),
  ('no end',                     '{"p_valid_until": null}',                'permission-invalid'),
  ('a start without a beginning', '{"p_valid_from": "-infinity"}',         'permission-invalid'),
  ('an endless period',          '{"p_valid_until": "infinity"}',          'permission-invalid'),
  ('a period in the past',       '{"p_valid_from": "2020-01-01T08:00Z", "p_valid_until": "2020-01-01T09:00Z"}', 'permission-invalid'),
  ('the most extreme dates',     '{"p_valid_from": "4713-01-01 BC", "p_valid_until": "294276-12-31"}', 'permission-invalid'),
  ('no limit',                   '{"p_max_openings": null}',               'permission-invalid'),
  ('0 openings',                 '{"p_max_openings": 0}',                  'permission-invalid'),
  ('21 openings (AC-01.10)',     '{"p_max_openings": 21}',                 'permission-invalid'),
  ('no notification choice',     '{"p_notify_on_entry": null}',            'permission-invalid'),
  ('no source',                  '{"p_created_via": null}',                'permission-invalid'),
  ('an unknown source',          '{"p_created_via": "MANUAL"}',            'permission-invalid'),
  ('no request key',             '{"p_create_request_id": null}',          'invalid-request-key'),
  ('a badly formed request key', '{"p_create_request_id": "123"}',         'invalid-request-key')) c(label, change, expected);
select is(pg_temp.rows_of('2'), 1, 'no refusal stored anything');

-- The invitation fails (AC-01.20). The replacement is taken back with the savepoint.
savepoint broken_invitation;
create or replace function porta_private.create_invitation(p_permission_id uuid) returns void
language plpgsql set search_path = '' as $$ begin raise exception 'probe: no invitation'; end; $$;
select throws_ok($$select pg_temp.call_create('{}')$$, 'P0001', 'probe: no invitation', 'a failed invitation fails the create');
select is(pg_temp.rows_of('2'), 1, 'and leaves no permission behind');
rollback to savepoint broken_invitation;
select isnt(pg_temp.call_create('{}') ->> 'id', null, 'the retry with the same key works');
select is(array[pg_temp.rows_of('2'), (select count(*)::int from public.invitations i
            join public.permissions p on p.id = i.permission_id where p.resident_id = pg_temp.id('2'))], array[2, 2],
  'and makes exactly one permission with one invitation');

-- List and details (AC-01.12, AC-01.13, AC-01.35) ------------------------------------------------------------
-- Resident 1 gets three more rows with chosen times; the last two share created_at, so the id decides.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
  max_openings, used_openings, stored_status, created_notify_on_entry, create_request_id, created_at)
select pg_temp.id(f.id), pg_temp.id('1'), pg_temp.id('a0'), pg_temp.id('a1'), f.id, 'ONE_TIME',
       '2020-01-01T08:00Z', '2020-01-01T12:00Z', 2, f.used, f.stored, true, md5(f.id), f.created::timestamptz
  from (values ('c1', 1, 'ACTIVE', '2020-01-01T00:00Z'), ('c2', 0, 'SUSPENDED', '2020-01-02T00:00Z'),
               ('c3', 0, 'CANCELLED', '2020-01-02T00:00Z')) f(id, used, stored, created);
select pg_temp.as_user('1');
select is((select array_agg(e ->> 'guest_name' order by n) from jsonb_array_elements(public.list_my_permissions()) with ordinality l(e, n)),
  array['Noa', 'c3', 'c2', 'c1'], 'the list: own permissions, newest first, then by id (FD-02.12)');
select is((select array_agg(e ->> 'status' order by n) from jsonb_array_elements(public.list_my_permissions()) with ordinality l(e, n)),
  array['ACTIVE', 'CANCELLED', 'SUSPENDED', 'EXPIRED'], 'with the status of each');
select is((select count(distinct e ->> 'server_time')::int from jsonb_array_elements(public.list_my_permissions()) e), 1,
  'and one server instant for the whole list');
select is((select array[g ->> 'status', g ->> 'remaining_openings', g ->> 'next_window_start'] from public.get_permission(pg_temp.id('c1')) g),
  array['EXPIRED', '1', null], 'the details of an ended permission: no window');
select is((select array_agg(g ->> 'next_window_start') from unnest(array['c2', 'c3']) i, public.get_permission(pg_temp.id(i)) g),
  array[null, null], 'nor have a suspended and a cancelled one');

-- Every value of a view, for a permission that has not started and whose notification was changed later.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
  max_openings, used_openings, created_via, notify_on_entry, created_notify_on_entry, create_request_id, created_at, updated_at)
values (pg_temp.id('c4'), pg_temp.id('1'), pg_temp.id('a0'), pg_temp.id('a3'), 'Later', 'ONE_TIME',
  '2100-01-17T08:00Z', '2100-01-17T12:00Z', 5, 2, 'AI_DRAFT', false, true, md5('c4'), '2019-01-01T00:00Z', '2019-01-02T00:00Z');
set local time zone 'UTC';
select is(public.get_permission(pg_temp.id('c4')) - 'server_time', jsonb_build_object(
  'id', pg_temp.id('c4'), 'resident_id', pg_temp.id('1'), 'community_id', pg_temp.id('a0'), 'gate_id', pg_temp.id('a3'),
  'guest_name', 'Later', 'type', 'ONE_TIME', 'valid_from', '2100-01-17T08:00:00+00:00', 'valid_until', '2100-01-17T12:00:00+00:00',
  'max_openings', 5, 'used_openings', 2, 'stored_status', 'ACTIVE', 'notify_on_entry', false, 'created_via', 'AI_DRAFT',
  'create_request_id', md5('c4'), 'created_at', '2019-01-01T00:00:00+00:00', 'updated_at', '2019-01-02T00:00:00+00:00',
  'status', 'SCHEDULED', 'next_window_start', '2100-01-17T08:00:00+00:00', 'next_window_end', '2100-01-17T12:00:00+00:00',
  'remaining_openings', 3), 'every value of the view of a scheduled permission');
select is((select v ->> 'updated_at' = v ->> 'created_at' from made), true, 'a new permission was last changed when it was created');

-- A recurring permission is not shown until P-F02.4 gives it a status.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, start_date, end_date,
  max_openings, created_notify_on_entry, create_request_id)
values (pg_temp.id('c5'), pg_temp.id('1'), pg_temp.id('a0'), pg_temp.id('a1'), 'Weekly', 'RECURRING', '2026-12-01', '2027-03-31',
  20, true, repeat('5', 32));
select is((select count(*)::int from jsonb_array_elements(public.list_my_permissions()) e where e ->> 'type' = 'RECURRING'), 0,
  'a recurring permission is not listed');
select throws_ok($$select public.get_permission(pg_temp.id('c5'))$$, 'P0001', 'permission-not-found', 'nor found');
select is(pg_temp.refusal(jsonb_build_object('p_create_request_id', repeat('5', 32), 'p_from_draft', true)),
  'permission-request-reused', 'nor returned for a repeat of its key, even of a draft');

select throws_ok($$select public.get_permission(null)$$, 'P0001', 'permission-not-found', 'no id is not found');
select throws_ok($$select public.get_permission(pg_temp.id('ee'))$$, 'P0001', 'permission-not-found', 'an unknown id is not found');
select pg_temp.as_user('2');
select throws_ok($$select public.get_permission(pg_temp.id('c1'))$$, 'P0001', 'permission-not-found',
  'a permission of another resident gets the same answer (AC-01.13)');

update public.profiles set active_community_id = pg_temp.id('b0') where id = pg_temp.id('1');
select pg_temp.as_user('1');
select is(public.list_my_permissions(), '[]'::jsonb, 'in another community the earlier permissions are not listed (AC-01.35)');
select throws_ok($$select public.get_permission(pg_temp.id('c1'))$$, 'P0001', 'permission-not-found', 'nor found (AC-01.35)');
select throws_ok($$select pg_temp.again('{"p_from_draft": true}')$$, 'P0001', 'permission-request-reused',
  'and a repeat, even of a draft, does not return a permission of the earlier community');

select * from finish();
rollback;
