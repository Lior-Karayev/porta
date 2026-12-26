-- P-F05.4 #71, slice 1: get_entry_notifications() and set_entry_notifications(boolean)
-- (migration 20270125090000_p_f05_notification_switch.sql; PRD P-F05.4 section 9).
--
-- Covers on the server: AC-06.53, AC-06.54, AC-06.55 and the switch side of AC-06.11 and AC-06.60. That a client
-- cannot reach the column itself is in 94_; every caller state is also in 97_.
-- Fixed UUIDs, no real data, everything rolls back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(32);

-- Helpers ----------------------------------------------------------------------------------------------
create function pg_temp.id(p text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000000046' || p)::uuid;
$$;
-- The answer of one call as p_user (null: no user), or the failure.
create function pg_temp.answer(p_user text, p_sql text) returns text language plpgsql as $$
declare
  v_answer text;
begin
  perform set_config('request.jwt.claims', case when p_user is null then ''
    else json_build_object('sub', pg_temp.id(p_user), 'role', 'authenticated')::text end, true);
  execute p_sql into v_answer;
  return v_answer;
exception when others then
  return sqlstate || ' ' || sqlerrm;
end;
$$;
create function pg_temp.stored() returns text language sql as $$
  select string_agg(right(id::text, 2) || '=' || notifications_enabled, ' ' order by id)
    from public.profiles where id::text like '00000000-0000-4000-8000-0000000046%';
$$;

-- Fixtures: 01 resident A, 02 resident B, 03 administrator, 04 pending, 05 rejected, 06 removed, 07 no row. ------
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.id('0' || n), 'authenticated', 'authenticated', 'switch' || n || '@example.test',
       jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 7) n;
insert into public.communities (id, name, time_zone, join_code) values
  (pg_temp.id('a0'), 'Community A', 'Asia/Jerusalem', 'SWTCTEST2A');
insert into public.gates (id, community_id, name) values (pg_temp.id('d1'), pg_temp.id('a0'), 'North');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select pg_temp.id('a0'), pg_temp.id(u), r, s, case when s = 'PENDING' then null else now() end
  from (values ('01', 'RESIDENT', 'APPROVED'), ('02', 'RESIDENT', 'APPROVED'), ('03', 'ADMIN', 'APPROVED'),
               ('04', 'RESIDENT', 'PENDING'), ('05', 'RESIDENT', 'REJECTED'), ('06', 'RESIDENT', 'REMOVED')) v(u, r, s);
update public.profiles set active_community_id = pg_temp.id('a0')
 where id in (select user_id from public.community_members where community_id = pg_temp.id('a0'));
-- One permission of A with its own switch on, one with it off.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                max_openings, created_notify_on_entry, notify_on_entry, create_request_id)
select pg_temp.id(c), pg_temp.id('01'), pg_temp.id('a0'), pg_temp.id('d1'), 'Guest ' || c, 'ONE_TIME',
       now(), now() + interval '1 day', 5, on_entry, on_entry, md5(c)
  from (values ('c1', true), ('c2', false)) v(c, on_entry);

-- Privileges -------------------------------------------------------------------------------------------
select is(has_function_privilege(r, f, 'EXECUTE'), r = 'authenticated', r || ': execute on ' || f)
  from unnest(array['public.get_entry_notifications()', 'public.set_entry_notifications(boolean)']) f,
       unnest(array['anon', 'authenticated', 'service_role']) r;

-- The value (AC-06.53, AC-06.54, AC-06.60) ----------------------------------------------------------------
select is(pg_temp.answer(u, 'select public.get_entry_notifications()'), 'true', 'on for a new user: ' || u || ' (AC-06.60)')
  from unnest(array['01', '02', '03']) u;
select is(pg_temp.answer('01', 'select public.set_entry_notifications(false)'), 'false', 'A turns it off and gets the stored value');
select is(pg_temp.answer('01', 'select public.get_entry_notifications()'), 'false', 'the next read, also from another phone, is off (AC-06.53)');
select is(pg_temp.answer('01', 'select public.set_entry_notifications(false)'), 'false', 'turning it off twice is the same');
select is(pg_temp.answer('02', 'select public.get_entry_notifications()'), 'true', 'B still reads on (AC-06.54)');
select is(pg_temp.stored(), '01=false 02=true 03=true 04=true 05=true 06=true 07=true', 'only the row of A changed (AC-06.54)');
select is(pg_temp.answer('03', 'select public.set_entry_notifications(false)'), 'false', 'an administrator changes their own');
select is(pg_temp.stored(), '01=false 02=true 03=false 04=true 05=true 06=true 07=true', 'and nobody else''s');
select is((select string_agg(notify_on_entry::text, ',' order by id) from public.permissions where resident_id = pg_temp.id('01')),
  'true,false', 'the switches of the permissions keep their values (AC-06.11)');
select is(pg_temp.answer('01', 'select public.set_entry_notifications(true)'), 'true', 'A turns it on again');
select is((select string_agg(notify_on_entry::text, ',' order by id) from public.permissions where resident_id = pg_temp.id('01')),
  'true,false', 'and each permission is as before (AC-06.11)');

-- Refusals (AC-06.55) ----------------------------------------------------------------------------------
select is(pg_temp.answer('01', 'select public.set_entry_notifications(null)'), 'P0001 notification-setting-invalid', 'an empty value is refused');
select is(pg_temp.answer(u, 'select public.get_entry_notifications()'), 'P0001 permission-not-allowed', 'read refused: ' || l || ' (AC-06.55)')
  from (values ('04', 'pending'), ('05', 'rejected'), ('06', 'removed'), ('07', 'no membership'), (null, 'nobody')) v(u, l);
select is(pg_temp.answer(u, 'select public.set_entry_notifications(false)'), 'P0001 permission-not-allowed', 'change refused: ' || l || ' (AC-06.55)')
  from (values ('04', 'pending'), ('05', 'rejected'), ('06', 'removed'), ('07', 'no membership'), (null, 'nobody')) v(u, l);
select is(pg_temp.answer('04', 'select public.set_entry_notifications(null)'), 'P0001 permission-not-allowed', 'the caller is checked before the value');
select is(pg_temp.stored(), '01=true 02=true 03=false 04=true 05=true 06=true 07=true', 'a refused call changes nothing');

select * from finish();

rollback;
