-- P-F02.3 #60, slice 1: suspend_permission(), resume_permission(), cancel_permission() and their helpers
-- (migration 20270112090000_p_f02_permission_lifecycle.sql; PRD P-F02.3 sections 8, 9 and 11).
--
-- Covers the server part of AC-01.12, AC-03.1, AC-03.3 to AC-03.7, AC-04.2, AC-03.12, AC-03.13 and AC-04.6. Two
-- sessions at once (AC-03.11) are in supabase/tests/concurrency/permission_lifecycle_concurrency.sh. Every caller
-- state is in 97_. Fixed UUIDs, no real data, everything rolls back. No test prints a token.
begin;

create extension if not exists pgtap with schema extensions;

select plan(97);

-- A fixed clock for this transaction only, so that the exact end can be tested (CONTRACTS.md section 5.3).
create or replace function porta_private.porta_now() returns timestamptz language sql volatile set search_path = '' as
  $$ select coalesce(nullif(pg_catalog.current_setting('p42.now', true), ''), '2027-01-17T12:00:00Z')::timestamptz $$;

-- Fixtures ---------------------------------------------------------------------------------------------------
-- Residents 1 and 2 and administrator 3 in community A; resident 1 is also approved in community B.
create function pg_temp.id(p_tail text) returns uuid language sql immutable as
  $$ select ('42000000-0000-4000-8000-' || lpad(p_tail, 12, '0'))::uuid $$;
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.id(n::text), 'authenticated', 'authenticated', 'p42-' || n || '@example.test',
       jsonb_build_object('full_name', 'Test User ' || n)
  from generate_series(1, 3) n;
insert into public.communities (id, name, time_zone, join_code) values
  (pg_temp.id('a0'), 'Community A', 'Asia/Jerusalem', 'LIFETESTAA'),
  (pg_temp.id('b0'), 'Community B', 'UTC',            'LIFETESTBB');
insert into public.gates (id, community_id, name) values
  (pg_temp.id('a1'), pg_temp.id('a0'), 'Main gate'), (pg_temp.id('b1'), pg_temp.id('b0'), 'Gate of B');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select pg_temp.id(c), pg_temp.id(u), r, 'APPROVED', now()
  from (values ('a0', '1', 'RESIDENT'), ('a0', '2', 'RESIDENT'), ('a0', '3', 'ADMIN'), ('b0', '1', 'RESIDENT')) f(c, u, r);
update public.profiles set active_community_id = pg_temp.id('a0') where id::text like '42000000-%';

-- The shared transition cases of test/fixtures/permission_rule_vectors.json. `expect` is the status in the answer.
create temporary table cases (n integer generated always as identity, name text, action text, stored text, period text,
                              all_used boolean, expect text, changes boolean) on commit drop;
insert into cases (name, action, stored, period, all_used, expect, changes) values
  ('suspend: active', 'suspend', 'ACTIVE', 'inside', false, 'SUSPENDED', true),
  ('resume: active', 'resume', 'ACTIVE', 'inside', false, 'ACTIVE', false),
  ('cancel: active', 'cancel', 'ACTIVE', 'inside', false, 'CANCELLED', true),
  ('suspend: scheduled', 'suspend', 'ACTIVE', 'before', false, 'SUSPENDED', true),
  ('resume: scheduled', 'resume', 'ACTIVE', 'before', false, 'SCHEDULED', false),
  ('cancel: scheduled', 'cancel', 'ACTIVE', 'before', false, 'CANCELLED', true),
  ('suspend: suspended', 'suspend', 'SUSPENDED', 'inside', false, 'SUSPENDED', false),
  ('resume: suspended', 'resume', 'SUSPENDED', 'inside', false, 'ACTIVE', true),
  ('cancel: suspended', 'cancel', 'SUSPENDED', 'inside', false, 'CANCELLED', true),
  ('suspend: suspended before the start', 'suspend', 'SUSPENDED', 'before', false, 'SUSPENDED', false),
  ('resume: suspended before the start', 'resume', 'SUSPENDED', 'before', false, 'SCHEDULED', true),
  ('cancel: suspended before the start', 'cancel', 'SUSPENDED', 'before', false, 'CANCELLED', true),
  ('suspend: suspended, the end has passed', 'suspend', 'SUSPENDED', 'after', false, 'SUSPENDED', false),
  ('resume: suspended, the end has passed', 'resume', 'SUSPENDED', 'after', false, 'EXPIRED', true),
  ('cancel: suspended, the end has passed', 'cancel', 'SUSPENDED', 'after', false, 'CANCELLED', true),
  ('suspend: suspended, every opening used', 'suspend', 'SUSPENDED', 'inside', true, 'SUSPENDED', false),
  ('resume: suspended, every opening used', 'resume', 'SUSPENDED', 'inside', true, 'EXHAUSTED', true),
  ('cancel: suspended, every opening used', 'cancel', 'SUSPENDED', 'inside', true, 'CANCELLED', true),
  ('suspend: expired', 'suspend', 'ACTIVE', 'after', false, 'refused', false),
  ('resume: expired', 'resume', 'ACTIVE', 'after', false, 'EXPIRED', false),
  ('cancel: expired', 'cancel', 'ACTIVE', 'after', false, 'CANCELLED', true),
  ('suspend: exhausted', 'suspend', 'ACTIVE', 'inside', true, 'refused', false),
  ('resume: exhausted', 'resume', 'ACTIVE', 'inside', true, 'EXHAUSTED', false),
  ('cancel: exhausted', 'cancel', 'ACTIVE', 'inside', true, 'CANCELLED', true),
  ('suspend: cancelled', 'suspend', 'CANCELLED', 'inside', false, 'refused', false),
  ('resume: cancelled', 'resume', 'CANCELLED', 'inside', false, 'refused', false),
  ('cancel: cancelled', 'cancel', 'CANCELLED', 'inside', false, 'CANCELLED', false);

-- One permission of resident 1 for each case: c01, c02, ... The clock stands at 12:00.
create function pg_temp.add(p_tail text, p_owner text, p_community text, p_stored text, p_period text, p_used integer)
returns void language sql as $$
  insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                  max_openings, used_openings, stored_status, created_notify_on_entry, create_request_id,
                                  created_at, updated_at)
  select pg_temp.id(p_tail), pg_temp.id(p_owner), pg_temp.id(p_community || '0'), pg_temp.id(p_community || '1'),
         'Noa', 'ONE_TIME', v.f, v.u, 3, p_used, p_stored, true, md5(p_tail), '2027-01-16T08:00:00Z', '2027-01-16T08:00:00Z'
    from (values ('before', timestamptz '2027-01-17T13:00:00Z', timestamptz '2027-01-17T15:00:00Z'),
                 ('inside', '2027-01-17T10:00:00Z', '2027-01-17T15:00:00Z'),
                 ('after',  '2027-01-17T08:00:00Z', '2027-01-17T11:00:00Z')) v(period, f, u)
   where v.period = p_period;
$$;
select count(pg_temp.add('c' || lpad(n::text, 2, '0'), '1', 'a', stored, period, case when all_used then 3 else 1 end)) as made
  from cases \gset
create temporary table before on commit drop as select id, to_jsonb(p) as r from public.permissions p;
create function pg_temp.row_of(p_tail text) returns jsonb language sql as
  $$ select to_jsonb(p) from public.permissions p where p.id = pg_temp.id(p_tail) $$;

-- The answer of one action as a user (null: nobody), or the failure as a JSON string.
create function pg_temp.act(p_user text, p_action text, p_id uuid) returns jsonb language plpgsql as $$
declare
  v_answer jsonb;
begin
  perform set_config('request.jwt.claims', case when p_user is null then ''
    else json_build_object('sub', pg_temp.id(p_user), 'role', 'authenticated')::text end, true);
  execute format('select public.%I($1)', p_action || '_permission') into v_answer using p_id;
  return v_answer;
exception when others then
  return to_jsonb(sqlstate || ' ' || sqlerrm);
end;
$$;
create temporary table actions (action text) on commit drop;
insert into actions values ('suspend'), ('resume'), ('cancel');

-- 1. Who may call ----------------------------------------------------------------------------------------------
select is((select array_agg(r order by r) from unnest(array['anon', 'authenticated', 'service_role']) r
            where has_function_privilege(r, format('public.%s_permission(uuid)', action), 'EXECUTE')),
  array['authenticated'], action || '_permission: authenticated only')
  from actions;
select ok(not has_function_privilege(r, f, 'EXECUTE'), r || ' cannot execute ' || f)
  from unnest(array['anon', 'authenticated', 'service_role']) r,
       unnest(array['porta_private.lifecycle_target(text,text,text)',
                    'porta_private.change_lifecycle(porta_private.membership,uuid,text)']) f;

-- 2. Every cell of the table (FD-02.10; AC-03.1, 03.3 to 03.7, 04.2) and what is written (AC-03.13) ---------------
create temporary table answers on commit drop as
  select c.*, pg_temp.act('1', c.action, pg_temp.id('c' || lpad(c.n::text, 2, '0'))) as a from cases c;
select is(coalesce(a ->> 'status', a #>> '{}'),
  case expect when 'refused' then 'P0001 permission-invalid-transition' else expect end, 'vector: ' || name)
  from answers order by n;
select is(pg_temp.row_of('c' || lpad(v.n::text, 2, '0')),
  case when v.changes then b.r || jsonb_build_object('updated_at', timestamptz '2027-01-17T12:00:00Z',
         'stored_status', case v.action when 'suspend' then 'SUSPENDED' when 'resume' then 'ACTIVE' else 'CANCELLED' end)
       else b.r end,
  case when v.changes then 'only the stored status and updated_at changed: ' else 'no column changed: ' end || v.name)
  from answers v join before b on b.id = pg_temp.id('c' || lpad(v.n::text, 2, '0')) order by v.n;

-- 3. The answer ------------------------------------------------------------------------------------------------
select pg_temp.add('d1', '1', 'a', 'ACTIVE', 'inside', 1) is null as made \gset
-- The details are read in a later statement, as the app would.
create function pg_temp.act_and_read(p_action text, out answer jsonb, out details jsonb) language plpgsql as $$
begin
  answer := pg_temp.act('1', p_action, pg_temp.id('d1'));
  details := public.get_permission(pg_temp.id('d1'));
end;
$$;
select is(r.answer, r.details, action || ' answers with the same view as get_permission()')
  from (values (1, 'suspend'), (2, 'resume'), (3, 'cancel')) v(i, action)
  cross join lateral pg_temp.act_and_read(action) r order by i;
select is(pg_temp.act('1', 'cancel', pg_temp.id('d1')) ->> 'used_openings', '1', 'the counter stays (FD-02.11)');

-- The end is inclusive (PD-F02-6): one instant decides, and the answer belongs to the same instant.
select count(pg_temp.add(t, '1', 'a', 'ACTIVE', 'inside', 0)) as made from unnest(array['d2', 'd3']) t \gset
select set_config('p42.now', '2027-01-17T15:00:00Z', true) as clock \gset
select is(pg_temp.act('1', 'suspend', pg_temp.id('d2')) ->> 'status', 'SUSPENDED', 'at exactly the end, suspend still works');
select set_config('p42.now', '2027-01-17T15:00:00.000001Z', true) as clock \gset
select is(pg_temp.act('1', 'suspend', pg_temp.id('d3')) #>> '{}', 'P0001 permission-invalid-transition',
  'one microsecond later it is refused');
select is(pg_temp.act('1', 'resume', pg_temp.id('d2')) ->> 'status', 'EXPIRED', 'and a resume shows EXPIRED');
select set_config('p42.now', '', true) as clock \gset

-- 4. Refusals (AC-01.12, AC-03.12) -------------------------------------------------------------------------------
select pg_temp.add('e1', '2', 'a', 'ACTIVE', 'inside', 0) is null as made \gset
select pg_temp.add('e2', '1', 'b', 'ACTIVE', 'inside', 0) is null as made \gset
select pg_temp.add('e4', '3', 'a', 'ACTIVE', 'inside', 0) is null as made \gset
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, start_date, end_date,
                                max_openings, created_notify_on_entry, create_request_id)
values (pg_temp.id('e3'), pg_temp.id('1'), pg_temp.id('a0'), pg_temp.id('a1'), 'Noa', 'RECURRING',
        '2027-01-10', '2027-02-10', 5, true, md5('e3'));
create temporary table refused_before on commit drop as select id, to_jsonb(p) as r from public.permissions p;
select is(pg_temp.act('1', a.action, v.id) #>> '{}', 'P0001 permission-not-found', a.action || ': ' || v.label)
  from actions a, (values (pg_temp.id('e1'), 'of another resident'), (pg_temp.id('e2'), 'of an earlier community'),
                          (pg_temp.id('e3'), 'a recurring one, until P-F02.4'), (pg_temp.id('ff'), 'an unknown ID'),
                          (null, 'no ID')) v(id, label);
select is(pg_temp.act('3', action, pg_temp.id('e4')) #>> '{}', 'P0001 permission-not-allowed',
  action || ': an administrator, for a permission of their own') from actions;
select is(pg_temp.act(null, action, pg_temp.id('e1')) #>> '{}', 'P0001 permission-not-allowed', action || ': nobody signed in')
  from actions;
select is_empty($$select p.id from public.permissions p join refused_before b using (id) where to_jsonb(p) <> b.r$$,
  'no refused call changed a row');
set local role authenticated;
select throws_ok($$ update public.permissions set stored_status = 'ACTIVE' $$, '42501', null,
  'a direct change of the table is refused (AC-01.12)');
reset role;

-- 5. What the guest's link shows (AC-04.6) -------------------------------------------------------------------------
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.id('1'), 'role', 'authenticated')::text, true) as claims \gset
create temporary table shared on commit drop as
  select public.create_one_time_permission(repeat('4', 32), 'Noa', pg_temp.id('a1'), '2027-01-17T10:00:00Z',
    '2027-01-17T15:00:00Z', 2, true, 'FORM', false) ->> 'id' as id;
create function pg_temp.link_state() returns text language sql as $$
  select public.get_invitation_status(i.token_digest) ->> 'state'
    from public.invitations i join shared s on s.id::uuid = i.permission_id
$$;
select is(pg_temp.link_state(), 'READY', 'AC-04.6 before any action');
select is(array[pg_temp.act('1', action, (select id::uuid from shared)) ->> 'status', pg_temp.link_state()],
  array[status, state], 'AC-04.6 after ' || action || ' the link says ' || state)
  from (values (1, 'suspend', 'SUSPENDED', 'SUSPENDED'), (2, 'resume', 'ACTIVE', 'READY'),
               (3, 'cancel', 'CANCELLED', 'CANCELLED')) v(i, action, status, state) order by i;

select * from finish();
rollback;
