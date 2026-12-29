-- P-F05.4 #71, slice 2: set_notify_on_entry(uuid, boolean)
-- (migration 20270125110000_p_f05_permission_notify_switch.sql; PRD P-F05.4 section 9, P-F02 AC-F02.2 and AC-F02.3).
--
-- Covers on the server: AC-06.72. That the push obeys the stored value is in 47_ (AC-06.52); every caller state is
-- also in 97_. Fixed UUIDs, no real data, everything rolls back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(38);

-- Helpers ----------------------------------------------------------------------------------------------
create function pg_temp.id(p text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000000048' || p)::uuid;
$$;
-- The answer of one call as p_user (null: no user), or the failure.
create function pg_temp.answer(p_user text, p_sql text) returns jsonb language plpgsql as $$
declare
  v_answer jsonb;
begin
  perform set_config('request.jwt.claims', case when p_user is null then ''
    else json_build_object('sub', pg_temp.id(p_user), 'role', 'authenticated')::text end, true);
  execute p_sql into v_answer;
  return v_answer;
exception when others then
  return to_jsonb(sqlstate || ' ' || sqlerrm);
end;
$$;
create function pg_temp.switch(p_user text, p_permission text, p_on boolean) returns jsonb language sql as $$
  select pg_temp.answer(p_user, format('select public.set_notify_on_entry(%L, %L)', pg_temp.id(p_permission), p_on));
$$;
create function pg_temp.stored() returns text language sql as $$
  select string_agg(right(id::text, 2) || '=' || notify_on_entry, ' ' order by id)
    from public.permissions where id::text like '00000000-0000-4000-8000-0000000048%';
$$;
create function pg_temp.row_of(p_permission text) returns jsonb language sql as $$
  select to_jsonb(p) from public.permissions p where p.id = pg_temp.id(p_permission);
$$;

-- Fixtures: 01 resident A, 02 resident B, 03 administrator, 04 pending, 05 rejected, 06 removed, 07 no row.
-- Resident A is also approved in the community b0, where permission c6 was created.
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.id('0' || n), 'authenticated', 'authenticated', 'notify' || n || '@example.test',
       jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 7) n;
insert into public.communities (id, name, time_zone, join_code) values
  (pg_temp.id('a0'), 'Community A', 'Asia/Jerusalem', 'NTFYTEST2A'),
  (pg_temp.id('b0'), 'Community B', 'UTC',            'NTFYTEST2B');
insert into public.gates (id, community_id, name) values
  (pg_temp.id('d1'), pg_temp.id('a0'), 'North'), (pg_temp.id('d2'), pg_temp.id('b0'), 'South');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select pg_temp.id(c), pg_temp.id(u), r, s, case when s = 'PENDING' then null else now() end
  from (values ('a0', '01', 'RESIDENT', 'APPROVED'), ('b0', '01', 'RESIDENT', 'APPROVED'),
               ('a0', '02', 'RESIDENT', 'APPROVED'), ('a0', '03', 'ADMIN', 'APPROVED'), ('a0', '04', 'RESIDENT', 'PENDING'),
               ('a0', '05', 'RESIDENT', 'REJECTED'), ('a0', '06', 'RESIDENT', 'REMOVED')) v(c, u, r, s);
update public.profiles p set active_community_id = pg_temp.id('a0')
  from public.community_members m
 where m.user_id = p.id and m.community_id = pg_temp.id('a0');
-- c1 active, c2 suspended, c3 ended, c4 cancelled, c5 of resident B, c6 of A in an earlier community,
-- c7 of the administrator, c8 of the removed member. All start with the switch on.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                max_openings, stored_status, created_notify_on_entry, notify_on_entry, create_request_id,
                                created_at, updated_at)
select pg_temp.id(c), pg_temp.id(u), pg_temp.id(m), pg_temp.id(g), 'Guest ' || c, 'ONE_TIME',
       now() - interval '2 days', now() + e::interval, 5, s, true, true, md5(c),
       now() - interval '2 days', now() - interval '2 days'
  from (values ('c1', '01', 'a0', 'd1', 'ACTIVE',    '1 day'), ('c2', '01', 'a0', 'd1', 'SUSPENDED', '1 day'),
               ('c3', '01', 'a0', 'd1', 'ACTIVE',  '-1 day'), ('c4', '01', 'a0', 'd1', 'CANCELLED', '1 day'),
               ('c5', '02', 'a0', 'd1', 'ACTIVE',    '1 day'), ('c6', '01', 'b0', 'd2', 'ACTIVE',    '1 day'),
               ('c7', '03', 'a0', 'd1', 'ACTIVE',    '1 day'), ('c8', '06', 'a0', 'd1', 'ACTIVE',    '1 day')
       ) v(c, u, m, g, s, e);
-- c9: a recurring permission of A.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, start_date, end_date,
                                max_openings, created_notify_on_entry, create_request_id)
values (pg_temp.id('c9'), pg_temp.id('01'), pg_temp.id('a0'), pg_temp.id('d1'), 'Guest c9', 'RECURRING',
        current_date, current_date + 30, 5, true, md5('c9'));
create temp table before as select id, to_jsonb(p) as r from public.permissions p;

-- Privileges -------------------------------------------------------------------------------------------
select is(has_function_privilege(r, 'public.set_notify_on_entry(uuid,boolean)', 'EXECUTE'), r = 'authenticated', r || ': execute')
  from unnest(array['anon', 'authenticated', 'service_role']) r;

-- The owner changes the value (AC-06.72, AC-F02.2) ------------------------------------------------------------
select is(pg_temp.switch('01', 'c1', false) ->> 'notify_on_entry', 'false', 'the answer has the new value');
select is(pg_temp.stored(), 'c1=false c2=true c3=true c4=true c5=true c6=true c7=true c8=true c9=true', 'only this permission changed');
select is(pg_temp.answer('01', format('select public.get_permission(%L)', pg_temp.id('c1'))) ->> 'notify_on_entry', 'false',
  'the details, also on another phone, show it');
select is((select v ->> 'notify_on_entry' from jsonb_array_elements(pg_temp.answer('01', 'select public.list_my_permissions()')) v
            where v ->> 'id' = pg_temp.id('c1')::text), 'false', 'and so does the list');
select is(pg_temp.row_of('c1') - 'notify_on_entry' - 'updated_at',
  (select r - 'notify_on_entry' - 'updated_at' from before where id = pg_temp.id('c1')),
  'no other column changed: a preference, not an edit (FD-02.13), and the value of the create request stays (D-66)');
select ok((pg_temp.row_of('c1') ->> 'updated_at')::timestamptz > now() - interval '1 day', 'updated_at moved');
select set_eq($$select jsonb_object_keys(pg_temp.switch('01', 'c1', false))$$,
  $$select jsonb_object_keys(pg_temp.answer('01', format('select public.get_permission(%L)', pg_temp.id('c1'))))$$,
  'the answer is the same permission view as get_permission()');
select is(pg_temp.switch('01', 'c1', true) ->> 'notify_on_entry', 'true', 'and on again');

-- The same value again changes nothing ------------------------------------------------------------------------
select is(pg_temp.switch('01', 'c2', true) ->> 'notify_on_entry', 'true', 'the value it already has succeeds');
select is(pg_temp.row_of('c2'), (select r from before where id = pg_temp.id('c2')), 'and the row is untouched, updated_at included');

-- Every status except cancelled (FD-02.13) ----------------------------------------------------------------------
select is(pg_temp.switch('01', c, false) ->> 'status', s, 'allowed for ' || s || ', which it stays')
  from (values ('c1', 'ACTIVE'), ('c2', 'SUSPENDED'), ('c3', 'EXPIRED')) v(c, s);
select is(pg_temp.switch('01', 'c4', on_entry), '"P0001 permission-invalid-transition"', 'refused for a cancelled one: ' || on_entry)
  from unnest(array[true, false]) on_entry;

select is(pg_temp.switch('01', 'c9', false), '"P0001 permission-not-found"', 'a recurring one is not found until P-F02.4');
select is(pg_temp.row_of('c9'), (select r from before where id = pg_temp.id('c9')), 'and its row is untouched');

-- A repeated create request still gets its first permission after the switch changed (D-66) ----------------------
create function pg_temp.create_again() returns jsonb language sql as $$
  select pg_temp.answer('01', format(
    'select public.create_one_time_permission(%L, %L, %L, %L, %L, 5, true, %L, false)',
    md5('again'), 'Noa', pg_temp.id('d1'), date_trunc('day', now()) + interval '2 days',
    date_trunc('day', now()) + interval '3 days', 'FORM'));
$$;
create temp table created as select pg_temp.create_again() ->> 'id' as id;
select is(pg_temp.answer('01', format('select public.set_notify_on_entry(%L, false)', (select id from created))) ->> 'notify_on_entry',
  'false', 'a permission made by create_one_time_permission() is turned off');
select is(pg_temp.create_again() - 'server_time' - 'updated_at' ->> 'id', (select id from created), 'the repeat is recognised');
select is(pg_temp.create_again() ->> 'notify_on_entry', 'false', 'and answers with the current value');

-- Refusals (AC-06.72, AC-F02.3) ----------------------------------------------------------------------------------
create temp table refused_before as select id, to_jsonb(p) as r from public.permissions p;
select is(pg_temp.switch('01', c, false), '"P0001 permission-not-found"', l)
  from (values ('c5', 'of another resident'), ('c6', 'of an earlier community'), ('ff', 'an ID that does not exist')) v(c, l);
select is(pg_temp.answer('01', 'select public.set_notify_on_entry(null, false)'), '"P0001 permission-not-found"', 'no ID');
select is(pg_temp.switch('01', 'c1', null), '"P0001 permission-invalid"', 'no value');
select is(pg_temp.switch('01', 'c5', null), '"P0001 permission-invalid"', 'no value says nothing about the permission');
select is(pg_temp.switch('03', 'c7', false), '"P0001 permission-not-allowed"', 'an administrator, as in get_permission()');
select is(pg_temp.switch(u, 'c8', false), '"P0001 permission-not-allowed"', l)
  from (values ('04', 'pending'), ('05', 'rejected'), ('06', 'removed, their own permission'), ('07', 'no membership'),
               (null, 'nobody')) v(u, l);
select is(pg_temp.switch('04', 'c8', null), '"P0001 permission-not-allowed"', 'the caller is checked before the value');
select is_empty($$select p.id from public.permissions p join refused_before b using (id) where to_jsonb(p) <> b.r$$,
  'no refused call changed a row');

-- The other way in is closed ---------------------------------------------------------------------------------
set local role authenticated;
select throws_ok(format('update public.permissions set notify_on_entry = true where id = %L', '00000000-0000-4000-8000-0000000048c1'),
  '42501', null, 'a direct change of the table is refused');
reset role;

select * from finish();

rollback;
