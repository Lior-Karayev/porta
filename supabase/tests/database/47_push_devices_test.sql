-- P-F05.3 #65: register_device, unregister_device, entry_push_targets and drop_device
-- (migrations 20270125100000_p_f05_push_devices.sql and 20270125120000_p_f05_push_sessions.sql; PRD P-F05.3 section 9).
--
-- Covers on the server: AC-06.13, AC-06.40 (denied, rate-limited), AC-06.41, AC-06.42, AC-06.43, AC-06.44, AC-06.52, AC-06.76.
-- What happens between sessions is in supabase/tests/concurrency/push_devices_concurrency.sh.
-- Every caller state of the two client RPCs is also in 97_. Fixed UUIDs, no real data, everything rolls back.
begin;

create extension if not exists pgtap with schema extensions;

select plan(96);

-- Helpers ----------------------------------------------------------------------------------------------
create function pg_temp.id(p text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000000047' || p)::uuid;
$$;
-- 'ok', or the failure, of one call as p_user (null: no user).
create function pg_temp.answer(p_user text, p_sql text) returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claims', case when p_user is null then ''
    else json_build_object('sub', pg_temp.id(p_user), 'role', 'authenticated', 'session_id', pg_temp.id('5' || right(p_user, 1)))::text end, true);
  execute p_sql;
  return 'ok';
exception when others then
  return sqlstate || ' ' || sqlerrm;
end;
$$;
create function pg_temp.register(p_user text, p_token text) returns text language sql as $$
  select pg_temp.answer(p_user, format('select public.register_device(%L, %L)', p_token, 'ANDROID'));
$$;
create function pg_temp.unregister(p_user text, p_token text) returns text language sql as $$
  select pg_temp.answer(p_user, format('select public.unregister_device(%L)', p_token));
$$;
create function pg_temp.phones() returns text language sql as $$
  select coalesce(string_agg(right(user_id::text, 2) || '=' || push_token, ' ' order by user_id, push_token), 'none')
    from public.device_tokens where user_id::text like '00000000-0000-4000-8000-0000000047%';
$$;
create temporary table events (label text primary key, id uuid not null) on commit drop;
create function pg_temp.targets(p_event text) returns text language sql as $$
  select coalesce(string_agg(push_token, ' ' order by push_token), 'none')
    from public.entry_push_targets((select id from pg_temp.events where label = p_event));
$$;
-- The targets of one event after a change that is taken back.
create function pg_temp.targets_if(p_change text, p_event text) returns text language plpgsql as $$
declare
  v_targets text;
begin
  begin
    execute p_change;
    v_targets := pg_temp.targets(p_event);
    raise exception 'take-back';
  exception when others then
    if sqlerrm <> 'take-back' then
      return sqlstate || ' ' || sqlerrm;
    end if;
  end;
  return v_targets;
end;
$$;

-- Fixtures: 01 resident A, 02 resident B, 03 administrator, 04 pending, 05 rejected, 06 removed, 07 no row.
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.id('0' || n), 'authenticated', 'authenticated', 'push' || n || '@example.test',
       jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 7) n;
-- Session 51 is of resident 01, and so on.
insert into auth.sessions (id, user_id, created_at, updated_at)
select pg_temp.id('5' || n), pg_temp.id('0' || n), now(), now() from generate_series(1, 7) n;
insert into public.communities (id, name, time_zone, join_code) values
  (pg_temp.id('a0'), 'Community A', 'Asia/Jerusalem', 'PUSHTEST2A'),
  (pg_temp.id('b0'), 'Community B', 'UTC',            'PUSHTEST2B');
insert into public.gates (id, community_id, name) values (pg_temp.id('d1'), pg_temp.id('a0'), 'Main');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select pg_temp.id(c), pg_temp.id(u), r, s, case when s = 'PENDING' then null else now() end
  from (values ('a0', '01', 'RESIDENT', 'APPROVED'), ('a0', '02', 'RESIDENT', 'APPROVED'), ('a0', '03', 'ADMIN', 'APPROVED'),
               ('a0', '04', 'RESIDENT', 'PENDING'), ('a0', '05', 'RESIDENT', 'REJECTED'), ('a0', '06', 'RESIDENT', 'REMOVED'),
               ('b0', '01', 'RESIDENT', 'APPROVED')) v(c, u, r, s);
update public.profiles p set active_community_id = pg_temp.id('a0')
  from public.community_members m
 where m.user_id = p.id and m.community_id = pg_temp.id('a0');
-- c1 of A, c2 of B.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                max_openings, created_notify_on_entry, create_request_id)
select pg_temp.id(c), pg_temp.id(u), pg_temp.id('a0'), pg_temp.id('d1'), g, 'ONE_TIME',
       now(), now() + interval '1 day', 5, true, md5(c)
  from (values ('c1', '01', 'Noa'), ('c2', '02', 'Dan')) v(c, u, g);
do $$ begin
  perform porta_private.create_invitation(p.id) from public.permissions p where p.id in (pg_temp.id('c1'), pg_temp.id('c2'));
end $$;
insert into events
select v.label, porta_private.record_gate_receipt(i.id, pg_temp.id('d1'), md5(v.label), 'WEB', v.result, v.reason, 4, now())
  from (values ('granted A', 'c1', 'GRANTED', null), ('denied A', 'c1', 'DENIED', 'SUSPENDED'),
               ('granted B', 'c2', 'GRANTED', null)) v(label, c, result, reason)
  join public.invitations i on i.permission_id = pg_temp.id(v.c);
do $$ begin
  perform porta_private.record_rate_limit_summary(i.id, 'WEB', date_trunc('minute', now()))
     from public.invitations i where i.permission_id = pg_temp.id('c1');
end $$;
insert into events
select 'rate-limited A', e.id from public.access_events e
 where e.permission_id = pg_temp.id('c1') and e.kind = 'RATE_LIMIT_SUMMARY';

-- Privileges (AC-06.43) ----------------------------------------------------------------------------------
select is(has_function_privilege(r, f, 'EXECUTE'), r = v.caller, r || ': execute on ' || f || ' (AC-06.43)')
  from (values ('public.register_device(text,text)', 'authenticated'), ('public.unregister_device(text)', 'authenticated'),
               ('public.entry_push_targets(uuid)', 'service_role'), ('public.drop_device(text)', 'service_role')) v(f, caller),
       unnest(array['anon', 'authenticated', 'service_role']) r;
select is(has_table_privilege(r, 'public.device_tokens', p), false, r || ' has no ' || p || ' on device_tokens (AC-06.43)')
  from unnest(array['anon', 'authenticated', 'service_role']) r, unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) p;

-- Registering (AC-06.13, AC-06.44) ------------------------------------------------------------------------
select is(pg_temp.register('01', 'phone-1'), 'ok', 'A registers a phone');
select is(pg_temp.register('01', 'phone-1'), 'ok', 'and the same phone again');
select is(pg_temp.phones(), '01=phone-1', 'one row for the phone (AC-06.13)');
select is(pg_temp.register('03', 'phone-3'), 'ok', 'an administrator registers their own');
select is(pg_temp.register('02', 'phone-1'), 'ok', 'B signs in on the phone of A');
select is(pg_temp.phones(), '02=phone-1 03=phone-3', 'the phone belongs to B only (AC-06.44)');
select is(pg_temp.unregister('01', 'phone-1'), 'ok', 'A gets no hint that the phone is somebody else''s');
select is(pg_temp.phones(), '02=phone-1 03=phone-3', 'and cannot remove it');
select is(pg_temp.register('04', 'phone-1'), 'P0001 permission-not-allowed', 'a pending user signs in on the phone of B');
select is(pg_temp.phones(), '02=phone-1 03=phone-3', 'the refusal does not move the phone; the app then unregisters it at Firebase');
select is(pg_temp.unregister('02', 'phone-1'), 'ok', 'B signs out');
select is(pg_temp.phones(), '03=phone-3', 'the row is deleted (AC-06.13)');
select is(pg_temp.unregister('02', 'phone-1'), 'ok', 'a second time is the same');

-- The limit of 10 -----------------------------------------------------------------------------------------
insert into public.device_tokens (user_id, platform, push_token, updated_at)
select pg_temp.id('01'), 'ANDROID', 'old-' || lpad(n::text, 2, '0'), now() - make_interval(days => 20 - n) from generate_series(1, 10) n;
select is(pg_temp.register('01', 'old-01'), 'ok', 'the oldest of 10 phones registers again');
select is((select count(*) from public.device_tokens where user_id = pg_temp.id('01')), 10::bigint, 'nothing is removed');
select is(pg_temp.register('01', 'new'), 'ok', 'an 11th phone registers');
select is((select string_agg(push_token, ' ' order by push_token) from public.device_tokens where user_id = pg_temp.id('01')),
  'new old-01 old-03 old-04 old-05 old-06 old-07 old-08 old-09 old-10', 'the one that registered longest ago is replaced');
select is((select count(*) from public.device_tokens where user_id = pg_temp.id('03')), 1::bigint, 'nobody else loses a phone');
delete from public.device_tokens where user_id = pg_temp.id('01');

-- Refusals ------------------------------------------------------------------------------------------------
select is(pg_temp.answer('01', q), 'P0001 notification-device-invalid', l)
  from (values ($q$select public.register_device(null, 'ANDROID')$q$, 'register: no ID'),
               ($q$select public.register_device('', 'ANDROID')$q$, 'register: an empty ID'),
               ($q$select public.register_device(repeat('x', 2049), 'ANDROID')$q$, 'register: an ID that is too long'),
               ($q$select public.register_device(repeat('א', 1025), 'ANDROID')$q$, 'register: too long in bytes'),
               ($q$select public.register_device('x', 'IOS')$q$, 'register: another platform'),
               ($q$select public.register_device('x', null)$q$, 'register: no platform'),
               ($q$select public.unregister_device(null)$q$, 'unregister: no ID'),
               ($q$select public.unregister_device('')$q$, 'unregister: an empty ID')) v(q, l);
select is(pg_temp.register(u, 'x'), 'P0001 permission-not-allowed', 'register refused: ' || l)
  from (values ('04', 'pending'), ('05', 'rejected'), ('06', 'removed'), ('07', 'no membership'), (null, 'nobody')) v(u, l);
insert into public.device_tokens (user_id, platform, push_token) values (pg_temp.id('06'), 'ANDROID', 'phone-6');
select is(pg_temp.unregister('06', 'phone-6'), 'ok', 'a removed resident can still sign out');
select is(pg_temp.phones(), '03=phone-3', 'and their phone is gone');
select is(pg_temp.unregister(null, 'phone-3'), 'P0001 permission-not-allowed', 'unregister refused: nobody');

-- Who gets a push (rule 3) --------------------------------------------------------------------------------
select is(pg_temp.register(u, t), 'ok', t || ' is registered') from (values ('01', 'a-1'), ('01', 'a-2'), ('02', 'b-1')) v(u, t);
select is(pg_temp.targets('granted A'), 'a-1 a-2', 'both phones of A, and only of A (AC-06.41)');
select is(pg_temp.targets('granted B'), 'b-1', 'the phone of B for the guest of B (AC-06.41)');
select results_eq(
  $$select guest_name, gate_name, permission_id from public.entry_push_targets((select id from pg_temp.events where label = 'granted B'))$$,
  $$values ('Dan', 'Main', pg_temp.id('c2'))$$, 'the names and the permission of the push');
select is(pg_temp.targets('denied A'), 'none', 'a denied entry sends nothing (AC-06.40)');
select is(pg_temp.targets('rate-limited A'), 'none', 'a rate-limited one neither (AC-06.40)');
select is((select count(*) from public.entry_push_targets(null)) + (select count(*) from public.entry_push_targets(pg_temp.id('ff'))),
  0::bigint, 'no event, or an unknown one');
select is(pg_temp.targets_if(format('update public.profiles set notifications_enabled = %L where id = pg_temp.id(''01'');
    update public.permissions set notify_on_entry = %L where id = pg_temp.id(''c1'')', g, p), 'granted A'),
  case when g and p then 'a-1 a-2' else 'none' end, 'global switch ' || g || ', permission switch ' || p || ' (AC-06.52)')
  from unnest(array[true, false]) g, unnest(array[true, false]) p;
select is(pg_temp.targets_if(q, 'granted A'), 'none', l || ' (AC-06.42)')
  from (values
    ($q$update public.community_members set status = 'REMOVED' where user_id = pg_temp.id('01') and community_id = pg_temp.id('a0')$q$,
     'the owner was removed'),
    ($q$update public.profiles set active_community_id = pg_temp.id('b0') where id = pg_temp.id('01')$q$,
     'the owner is active in another community'),
    ($q$delete from public.community_members where user_id = pg_temp.id('01') and community_id = pg_temp.id('a0')$q$,
     'the owner has no membership row')) v(q, l);

-- A phone that was left without a sign-out (rule 8) --------------------------------------------------------
select is(pg_temp.targets_if(q, 'granted A'), w, l || ' (AC-06.76)')
  from (values
    ($q$delete from auth.sessions where id = pg_temp.id('51')$q$, 'none', 'the session of the phones ended'),
    ($q$insert into auth.sessions (id, user_id) values (pg_temp.id('58'), pg_temp.id('01'));
        update public.device_tokens set session_id = pg_temp.id('58') where push_token = 'a-2';
        delete from auth.sessions where id = pg_temp.id('51')$q$, 'a-2', 'a phone of another session of A stays'),
    ($q$update public.device_tokens set session_id = pg_temp.id('52') where push_token = 'a-1'$q$, 'a-2', 'the session of somebody else'),
    ($q$update public.device_tokens set session_id = null where push_token = 'a-1'$q$, 'a-2', 'a registration without a session'),
    ($q$update public.device_tokens set updated_at = porta_private.porta_now() - interval '30 days' where push_token = 'a-1'$q$,
     'a-2', 'not registered for 30 days'),
    ($q$update public.device_tokens set updated_at = porta_private.porta_now() - interval '29 days' where push_token = 'a-1'$q$,
     'a-1 a-2', 'registered 29 days ago')) v(q, w, l);
-- The next registration takes the new session, also on the same phone.
delete from auth.sessions where id = pg_temp.id('51');
insert into auth.sessions (id, user_id) values (pg_temp.id('51'), pg_temp.id('01'));
update public.device_tokens set session_id = null, updated_at = porta_private.porta_now() - interval '40 days' where push_token = 'a-1';
select is(pg_temp.register('01', 'a-1'), 'ok', 'the app starts again and registers');
select is(pg_temp.targets('granted A'), 'a-1 a-2', 'the phone gets pushes again (AC-06.76)');

-- A registration belongs to the session that made it last.
select is((select session_id from public.device_tokens where push_token = 'a-1'), pg_temp.id('51'), 'it has the session of the call');
delete from auth.sessions where id = pg_temp.id('51');
insert into auth.sessions (id, user_id) values (pg_temp.id('59'), pg_temp.id('01'));
do $$ begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.id('01'), 'role', 'authenticated', 'session_id', pg_temp.id('59'))::text, true);
  perform public.register_device('a-1', 'ANDROID');
end $$;
select is(pg_temp.targets('granted A'), 'a-1', 'a new sign-in takes over from an ended session, only for its own phone');
do $$ begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.id('01'), 'role', 'authenticated')::text, true);
  perform public.register_device('a-1', 'ANDROID');
end $$;
select is(pg_temp.targets('granted A'), 'none', 'a call without a session registers a phone that does not count');
insert into auth.sessions (id, user_id) values (pg_temp.id('51'), pg_temp.id('01'));
select is(pg_temp.register('01', 'a-1') || pg_temp.register('01', 'a-2') || pg_temp.register('02', 'a-2'), 'okokok', 'a-2 moves from A to B');
select is(pg_temp.targets('granted A') || ', ' || pg_temp.targets('granted B'), 'a-1, a-2 b-1', 'and gets only the pushes of B');
select is(pg_temp.register('01', 'a-2'), 'ok', 'and back to A');
update public.device_tokens set updated_at = porta_private.porta_now() - interval '30 days' where push_token in ('a-2', 'b-1');
select is(pg_temp.register('01', 'a-1'), 'ok', 'A registers when another phone of A is past the 30 days');
select is(pg_temp.phones(), '01=a-1 02=b-1 03=phone-3', 'that phone is deleted, and nobody else''s');
insert into public.device_tokens (user_id, platform, push_token) values (pg_temp.id('01'), 'ANDROID', 'a-2');

-- A dead registration (rule 5) ----------------------------------------------------------------------------
select lives_ok($$select public.drop_device('a-1')$$, 'the server drops a dead registration');
select is(pg_temp.phones(), '01=a-2 02=b-1 03=phone-3', 'only that one is gone');
select lives_ok($$select public.drop_device('a-1'), public.drop_device(null)$$, 'an unknown one changes nothing');

select * from finish();

rollback;
