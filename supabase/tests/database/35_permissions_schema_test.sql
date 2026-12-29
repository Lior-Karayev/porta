-- P-F02 #85: public.permissions and public.recurrence_rules
-- (migration 20261227090000_p_f02_permissions.sql; P-F02 PRD sections 8.1 and 11.1).
--
-- What this file proves: both tables have RLS on, no policy and no privilege for any API role; the database
-- refuses a badly formed permission, whichever server code writes it; a request key is unique per
-- resident; a rule belongs only to a recurring permission; and no parent row can be deleted under a
-- permission. The functions that write the tables have their own tests (#86, #60).
-- Fixed UUIDs, no real data, everything rolls back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(86);

-- Helpers ------------------------------------------------------------------------------------------------
-- Insert one valid permission, with the given columns replaced: {"max_openings": 21}. A test names only
-- the column it is about. Returns the new id.
create function pg_temp.add_permission(p_type text, p_change jsonb default '{}') returns uuid
language plpgsql as $$
declare
  v_row public.permissions;
  v_id  uuid;
begin
  v_row := jsonb_populate_record(null::public.permissions,
    jsonb_build_object(
      'id', gen_random_uuid(),
      'resident_id',  '00000000-0000-4000-8000-000000008501',
      'community_id', '00000000-0000-4000-8000-0000000085a0',
      'gate_id',      '00000000-0000-4000-8000-0000000085f0',
      'guest_name', 'Noa', 'type', p_type, 'max_openings', 2, 'used_openings', 0,
      'stored_status', 'ACTIVE', 'notify_on_entry', true, 'created_notify_on_entry', true,
      'created_via', 'FORM', 'create_request_id', replace(gen_random_uuid()::text, '-', ''),
      'created_at', now(), 'updated_at', now())
    || case p_type
         when 'RECURRING' then '{"start_date": "2027-01-01", "end_date": "2027-12-31"}'::jsonb
         else '{"valid_from": "2027-01-17T08:00:00Z", "valid_until": "2027-01-17T12:00:00Z"}'::jsonb
       end
    || p_change);
  insert into public.permissions select v_row.* returning id into v_id;
  return v_id;
end;
$$;
-- 'ok', or the constraint (or not-null column) that refused the row.
create function pg_temp.result(p_type text, p_change jsonb) returns text language plpgsql as $$
declare
  v_constraint text;
  v_column     text;
begin
  perform pg_temp.add_permission(p_type, p_change);
  return 'ok';
exception when integrity_constraint_violation then
  get stacked diagnostics v_constraint = constraint_name, v_column = column_name;
  return coalesce(nullif(v_constraint, ''), 'not null: ' || v_column);
end;
$$;
create function pg_temp.rule_result(p_permission uuid, p_days smallint[], p_start time, p_end time)
returns text language plpgsql as $$
declare
  v_constraint text;
begin
  insert into public.recurrence_rules (permission_id, days_of_week, start_time, end_time)
  values (p_permission, p_days, p_start, p_end);
  delete from public.recurrence_rules where permission_id = p_permission;
  return 'ok';
exception when integrity_constraint_violation then
  get stacked diagnostics v_constraint = constraint_name;
  return v_constraint;
end;
$$;

-- Fixtures: two residents, one community, one gate ---------------------------------------------------------
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select ('00000000-0000-4000-8000-00000000850' || n)::uuid, 'authenticated', 'authenticated',
       'permission' || n || '@example.test', jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 2) n;
insert into public.communities (id, name, time_zone, join_code) values
  ('00000000-0000-4000-8000-0000000085a0', 'Community P', 'Asia/Jerusalem', 'PERMTESTAA');
insert into public.gates (id, community_id, name) values
  ('00000000-0000-4000-8000-0000000085f0', '00000000-0000-4000-8000-0000000085a0', 'Main gate');

-- Privileges -----------------------------------------------------------------------------------------------
select has_table('public', 'permissions', 'public.permissions exists');
select has_table('public', 'recurrence_rules', 'public.recurrence_rules exists');
select is(array[has_any_column_privilege('service_role', 'public.permissions', 'SELECT, INSERT, UPDATE, REFERENCES'),
                has_any_column_privilege('service_role', 'public.recurrence_rules', 'SELECT, INSERT, UPDATE, REFERENCES')],
  array[false, false], 'service_role: no privilege on a single column either');
select ok((select relrowsecurity from pg_class where oid = 'public.permissions'::regclass), 'RLS is on for permissions');
select ok((select relrowsecurity from pg_class where oid = 'public.recurrence_rules'::regclass), 'RLS is on for recurrence_rules');
select is((select count(*)::int from pg_policies where tablename in ('permissions', 'recurrence_rules')), 0,
  'neither table has a policy: access is refused by default');
select table_privs_are('public', t, r, array[]::text[], r || ': no privilege on ' || t)
  from unnest(array['permissions', 'recurrence_rules']) t,
       unnest(array['anon', 'authenticated', 'service_role']) r;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000008501","role":"authenticated"}', true);
select throws_ok('select * from public.permissions', '42501', null, 'a resident cannot read the table directly');
select throws_ok('insert into public.permissions (guest_name) values (''Noa'')', '42501', null, 'a resident cannot insert');
select throws_ok('update public.permissions set used_openings = 0', '42501', null, 'a resident cannot write the counter (AC-01.14)');
select throws_ok('update public.permissions set stored_status = ''ACTIVE''', '42501', null, 'a resident cannot write the status (AC-01.14)');
select throws_ok('delete from public.permissions', '42501', null, 'a resident cannot delete');
select throws_ok('select * from public.recurrence_rules', '42501', null, 'a resident cannot read the rules directly');
reset role;

-- One-time permissions (FR-06) -------------------------------------------------------------------------------
select is(pg_temp.result('ONE_TIME', '{}'), 'ok', 'a valid one-time permission is stored');
select is(pg_temp.result('ONE_TIME', '{"valid_from": null}'), 'permissions_one_time_shape', 'one-time needs a start');
select is(pg_temp.result('ONE_TIME', '{"valid_until": null}'), 'permissions_one_time_shape', 'one-time needs an end');
select is(pg_temp.result('ONE_TIME', '{"start_date": "2027-01-17"}'), 'permissions_one_time_shape', 'one-time has no first date');
select is(pg_temp.result('ONE_TIME', '{"end_date": "2027-01-17"}'), 'permissions_one_time_shape', 'one-time has no last date');
select is(pg_temp.result('ONE_TIME', '{"valid_until": "2027-01-17T08:00:00Z"}'), 'permissions_one_time_shape', 'the end is after the start (AC-01.2)');
select is(pg_temp.result('ONE_TIME', '{"valid_until": "2027-01-24T08:00:00Z"}'), 'ok', 'exactly 168 hours is allowed (AC-01.6)');
select is(pg_temp.result('ONE_TIME', '{"valid_until": "2027-01-24T08:00:00.001Z"}'), 'permissions_one_time_shape', '168 hours and 1 ms is not (AC-01.6)');
-- The same week on the clock, with and without the extra autumn hour. The session zone must not matter.
set local time zone 'Asia/Jerusalem';
select is(pg_temp.result('ONE_TIME', '{"valid_from": "2027-10-24T10:00:00+03:00", "valid_until": "2027-10-31T10:00:00+02:00"}'),
  'permissions_one_time_shape', 'a week with the autumn change is 169 hours (AC-01.7)');
select is(pg_temp.result('ONE_TIME', '{"valid_from": "2027-10-24T10:00:00+03:00", "valid_until": "2027-10-31T09:00:00+02:00"}'),
  'ok', 'one hour less is exactly 168 (AC-01.7)');
reset time zone;
select is(pg_temp.result('ONE_TIME', '{"valid_until": "infinity"}'), 'permissions_one_time_shape', 'one-time cannot last forever');
select is(pg_temp.result('ONE_TIME', '{"max_openings": 0}'), 'permissions_one_time_shape', 'one-time: 0 openings is refused');
select is(pg_temp.result('ONE_TIME', '{"max_openings": 1}'), 'ok', 'one-time: 1 opening');
select is(pg_temp.result('ONE_TIME', '{"max_openings": 20}'), 'ok', 'one-time: 20 openings');
select is(pg_temp.result('ONE_TIME', '{"max_openings": 21}'), 'permissions_one_time_shape', 'one-time: 21 openings is refused (AC-01.10)');

-- Recurring permissions (FR-07) ------------------------------------------------------------------------------
select is(pg_temp.result('RECURRING', '{}'), 'ok', 'a range of 365 dates is stored');
select is(pg_temp.result('RECURRING', '{"end_date": "2028-01-01"}'), 'permissions_recurring_shape', '366 dates is refused');
select is(pg_temp.result('RECURRING', '{"end_date": "2027-01-01"}'), 'ok', 'a single date is a range');
select is(pg_temp.result('RECURRING', '{"end_date": "2026-12-31"}'), 'permissions_recurring_shape', 'the last date is not before the first');
select is(pg_temp.result('RECURRING', '{"start_date": null}'), 'permissions_recurring_shape', 'recurring needs a first date');
select is(pg_temp.result('RECURRING', '{"end_date": null}'), 'permissions_recurring_shape', 'recurring needs a last date');
select is(pg_temp.result('RECURRING', '{"valid_until": "2027-01-17T12:00:00Z"}'), 'permissions_recurring_shape', 'recurring has no end instant');
select is(pg_temp.result('RECURRING', '{"valid_from": "2027-01-17T12:00:00Z"}'), 'permissions_recurring_shape', 'recurring has no start instant');
select is(pg_temp.result('RECURRING', '{"end_date": "infinity"}'), 'permissions_recurring_shape', 'recurring cannot last forever');
select is(pg_temp.result('RECURRING', '{"max_openings": 0}'), 'permissions_recurring_shape', 'recurring: 0 openings is refused');
select is(pg_temp.result('RECURRING', '{"max_openings": 500}'), 'ok', 'recurring: 500 openings');
select is(pg_temp.result('RECURRING', '{"max_openings": 501}'), 'permissions_recurring_shape', 'recurring: 501 openings is refused');

-- Columns of both types --------------------------------------------------------------------------------------
select is(pg_temp.result('ONE_TIME', '{"type": "WEEKLY"}'), 'permissions_type_check', 'an unknown type is refused');
select is(pg_temp.result('ONE_TIME', '{"stored_status": "EXPIRED"}'), 'permissions_stored_status_check', 'a derived status cannot be stored');
select is(pg_temp.result('ONE_TIME', '{"created_via": "MANUAL"}'), 'permissions_created_via_check', 'an unknown source is refused');
select is(pg_temp.result('ONE_TIME', '{"used_openings": 3}'), 'permissions_openings_range', 'the counter cannot pass the limit');
select is(pg_temp.result('ONE_TIME', '{"used_openings": -1}'), 'permissions_openings_range', 'the counter cannot be negative');
select is(pg_temp.result('ONE_TIME', '{"guest_name": ""}'), 'permissions_guest_name_check', 'the guest has a name');
select is(pg_temp.result('ONE_TIME', '{"guest_name": " Noa"}'), 'permissions_guest_name_check', 'the name is stored trimmed');
select is(pg_temp.result('ONE_TIME', jsonb_build_object('guest_name', E'\u00A0')), 'permissions_guest_name_check', 'a no-break space is not a name (D-71)');
select is(pg_temp.result('ONE_TIME', jsonb_build_object('guest_name', E'Noa\t')), 'permissions_guest_name_check', 'a tab is trimmed too (D-71)');
select is(pg_temp.result('ONE_TIME', jsonb_build_object('guest_name', E'\u3000')), 'permissions_guest_name_check', 'an ideographic space is not a name (D-71)');
select is(pg_temp.result('ONE_TIME', jsonb_build_object('guest_name', E'\uFEFFNoa')), 'permissions_guest_name_check', 'a byte order mark is trimmed too (D-71)');
select is(pg_temp.result('ONE_TIME', jsonb_build_object('guest_name', E'Noa\u200B')), 'ok', 'U+200B stays, as in Dart (D-71)');
select is(pg_temp.result('ONE_TIME', jsonb_build_object('guest_name', repeat('🎉', 60))), 'ok', '60 code points, not bytes');
select is(pg_temp.result('ONE_TIME', jsonb_build_object('guest_name', repeat('נ', 61))), 'permissions_guest_name_check', '61 code points is refused');
select is(pg_temp.result('ONE_TIME', '{"gate_id": null}'), 'not null: gate_id', 'a permission has a gate');
select is(pg_temp.result('ONE_TIME', '{"gate_id": "00000000-0000-4000-8000-0000000085ff"}'), 'permissions_gate_id_fkey', 'the gate exists');

-- Request key (FD-02.16, D-66) -------------------------------------------------------------------------------
select is(pg_temp.result('ONE_TIME', '{"create_request_id": "0123456789ABCDEF0123456789ABCDEF"}'),
  'permissions_create_request_id_check', 'only a normalised request key is stored');
select is(pg_temp.result('ONE_TIME', '{"create_request_id": "0123456789abcdef0123456789abcdef"}'), 'ok', 'the first use of a key');
select is(pg_temp.result('RECURRING', '{"create_request_id": "0123456789abcdef0123456789abcdef"}'),
  'permissions_request_key_uq', 'the same resident cannot use it twice');
select is(pg_temp.result('ONE_TIME', '{"create_request_id": "0123456789abcdef0123456789abcdef", "resident_id": "00000000-0000-4000-8000-000000008502"}'),
  'ok', 'another resident can');

-- Defaults ---------------------------------------------------------------------------------------------------
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until, max_openings, created_notify_on_entry, create_request_id)
values ('00000000-0000-4000-8000-0000000085c1', '00000000-0000-4000-8000-000000008501', '00000000-0000-4000-8000-0000000085a0',
        '00000000-0000-4000-8000-0000000085f0', 'Noa', 'ONE_TIME', '2027-01-17T08:00:00Z', '2027-01-17T12:00:00Z', 2, true, repeat('c', 32));
select results_eq(
  $$select used_openings, stored_status, notify_on_entry, created_via
      from public.permissions where id = '00000000-0000-4000-8000-0000000085c1'$$,
  $$values (0, 'ACTIVE', true, 'FORM')$$, 'a new permission is active, unused, and notifies on entry');
select is(pg_temp.result('ONE_TIME', '{"created_notify_on_entry": null}'), 'not null: created_notify_on_entry',
  'a create that forgets the original notification value fails (D-66)');
select is(array[pg_temp.result('ONE_TIME', '{"stored_status": "SUSPENDED"}'), pg_temp.result('ONE_TIME', '{"stored_status": "CANCELLED"}')],
  array['ok', 'ok'], 'a permission can be suspended and cancelled');
select is(pg_temp.result('ONE_TIME', '{"created_via": "AI_DRAFT"}'), 'ok', 'a permission can come from a draft');
select col_hasnt_default('public', 'permissions', 'created_notify_on_entry', 'and no default hides it');
select is(pg_temp.result('ONE_TIME', '{"notify_on_entry": true, "created_notify_on_entry": false}'), 'ok',
  'the current value can differ from the original one');

-- Weekly rule (E-06) -----------------------------------------------------------------------------------------
do $$ begin perform pg_temp.add_permission('RECURRING', '{"id": "00000000-0000-4000-8000-0000000085c2"}'); end $$;
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{1,3,7}', '08:00', '12:00'), 'ok', 'a weekly rule is stored');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{5}', '20:00', '24:00'), 'ok', 'a window may end at 24:00 (PD-F02-14)');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c1', '{1}', '08:00', '12:00'),
  'recurrence_rules_permission_fk', 'a one-time permission cannot have a rule');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{}', '08:00', '12:00'), 'recurrence_rules_days_of_week_check', 'at least one day');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{0}', '08:00', '12:00'), 'recurrence_rules_days_of_week_check', 'day 0 (dow Sunday) is refused');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{8}', '08:00', '12:00'), 'recurrence_rules_days_of_week_check', 'day 8 is refused');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{1,null}', '08:00', '12:00'), 'recurrence_rules_days_of_week_check', 'no null day');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{1}', '12:00', '12:00'), 'recurrence_rules_window', 'the window ends after it starts');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{1}', '22:00', '02:00'), 'recurrence_rules_window', 'no overnight window (Q-08)');
select is(pg_temp.rule_result('00000000-0000-4000-8000-0000000085c2', '{1}', '08:00:30', '12:00'), 'recurrence_rules_whole_minutes', 'whole minutes only');

-- Deletes ----------------------------------------------------------------------------------------------------
select throws_ok($$delete from public.gates where id = '00000000-0000-4000-8000-0000000085f0'$$, '23503', null,
  'a gate with permissions cannot be deleted');
select throws_ok($$delete from auth.users where id = '00000000-0000-4000-8000-000000008501'$$, '23503', null,
  'nor through auth.users, which deletes the profile');
select is((select count(*)::int from pg_constraint where conrelid = 'public.permissions'::regclass and contype = 'f' and confdeltype = 'r'), 3,
  'resident, community and gate all refuse the delete');
select throws_ok($$delete from public.profiles where id = '00000000-0000-4000-8000-000000008501'$$, '23503', null,
  'an account with permissions cannot be deleted silently (NFR-10)');

insert into public.recurrence_rules (permission_id, days_of_week, start_time, end_time)
values ('00000000-0000-4000-8000-0000000085c2', '{1}', '08:00', '12:00');
delete from public.permissions where id = '00000000-0000-4000-8000-0000000085c2';
select is((select count(*)::int from public.recurrence_rules where permission_id = '00000000-0000-4000-8000-0000000085c2'), 0, 'a rule goes with its permission');

select * from finish();
rollback;
