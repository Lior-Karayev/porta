-- INF #194: profiles.notifications_enabled (D-66, CONTRACTS 5.1).
-- Migration 20261221120000_profiles_notifications_enabled.sql. What this file proves: the column exists as
-- boolean not null default true, every existing profile has it on, and NO client role holds any privilege on it
-- (select, insert, update), so only a function owned by the table owner (Avishag's P-F05 writer) can change it.
begin;

create extension if not exists pgtap with schema extensions;

select plan(15);

select has_column('public', 'profiles', 'notifications_enabled', 'profiles.notifications_enabled exists');
select col_type_is('public', 'profiles', 'notifications_enabled', 'boolean', 'notifications_enabled is boolean');
select col_not_null('public', 'profiles', 'notifications_enabled', 'notifications_enabled is not null');
select is(
  (select column_default from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles' and column_name = 'notifications_enabled'),
  'true', 'notifications_enabled defaults to true (the switch is on)');
select is((select count(*)::int from public.profiles where notifications_enabled is not true), 0,
  'every existing profile has the switch on');
select isnt(col_description('public.profiles'::regclass,
    (select attnum from pg_attribute where attrelid = 'public.profiles'::regclass and attname = 'notifications_enabled')),
  null, 'the column is documented');

-- No client privilege on the column, for either client role, of any kind.
select is(has_column_privilege('authenticated', 'public.profiles', 'notifications_enabled', 'SELECT'), false,
  'authenticated: no SELECT on notifications_enabled');
select is(has_column_privilege('authenticated', 'public.profiles', 'notifications_enabled', 'INSERT'), false,
  'authenticated: no INSERT on notifications_enabled');
select is(has_column_privilege('authenticated', 'public.profiles', 'notifications_enabled', 'UPDATE'), false,
  'authenticated: no UPDATE on notifications_enabled');
select is(has_column_privilege('anon', 'public.profiles', 'notifications_enabled', 'SELECT'), false,
  'anon: no SELECT on notifications_enabled');
select is(has_column_privilege('anon', 'public.profiles', 'notifications_enabled', 'UPDATE'), false,
  'anon: no UPDATE on notifications_enabled');

-- Behaviour: a client cannot change or read the switch, with or without a session.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);
select throws_ok($$update public.profiles set notifications_enabled = false$$,
  '42501', null, 'authenticated cannot switch notifications off');
select throws_ok($$update public.profiles set notifications_enabled = false where id = auth.uid()$$,
  '42501', null, 'authenticated cannot switch its own notifications off');
select throws_ok($$select notifications_enabled from public.profiles$$,
  '42501', null, 'authenticated cannot read the switch (the push function reads it server-side)');
reset role;

set local role anon;
select throws_ok($$update public.profiles set notifications_enabled = false$$,
  '42501', null, 'anon cannot switch notifications off');
reset role;

select * from finish();

rollback;
