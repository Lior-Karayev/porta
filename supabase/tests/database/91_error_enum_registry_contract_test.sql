-- INF #77 / K11 + K9 registry contract test (SQL side).
--
-- Registry: test/fixtures/error_codes.json and test/fixtures/enums.json (prose: docs/architecture/CONTRACTS.md
-- section 7). The database container cannot read the repository files, so the registry values are repeated
-- below as literals; test/contracts/error_registry_contract_test.dart fails if a value in the fixtures is
-- missing from this file (or the other way round), so the two cannot drift. When a code or an enum value
-- changes, change the fixture, the literals below and CONTRACTS.md section 7 in the same PR.
--
-- What it proves:
--   1. Every `raise` in a function of schema public or porta_private is the registry form
--      `raise exception '<code>' using errcode = 'P0001'` (no format arguments, no other SQLSTATE).
--   2. The set of (code, function) pairs the functions raise equals the fixture rows of status "raised":
--      a new code that is not registered, and a registered code that is no longer raised, both fail.
--   3. The stored CHECK values of community_members.role and .status, of access_events.channel and .result and
--      of permissions.type, .stored_status and .created_via, and the computed permission status, equal enums.json, and
--      get_my_session() can answer NONE.
--   4. The raised codes reach the client as SQLSTATE P0001 with the code as the message.
begin;

create extension if not exists pgtap with schema extensions;

select plan(15);

-- Scanner (pg_temp, gone at rollback). Comments are removed first so a word in a comment is not a raise.
create function pg_temp.raise_sites() returns table (fn text, code text)
language sql as $$
  select n.nspname || '.' || p.proname, m[1]
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  cross join lateral regexp_matches(
    regexp_replace(p.prosrc, '--[^\n]*', '', 'g'),
    'raise\s+exception\s+''([^'']+)''\s+using\s+errcode\s*=\s*''P0001''', 'gi') as m
  where n.nspname in ('public', 'porta_private') and p.prokind = 'f'
$$;

-- Raise statements that are not the registry form: every `raise` except notice/warning/info/log/debug,
-- minus the registry form, per function.
create function pg_temp.raise_offenders() returns setof text
language sql as $$
  select n.nspname || '.' || p.proname
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  cross join lateral (select regexp_replace(p.prosrc, '--[^\n]*', '', 'g') as src) s
  where n.nspname in ('public', 'porta_private') and p.prokind = 'f'
    and (select count(*) from regexp_matches(s.src, '\mraise\M(?!\s+(?:notice|warning|info|log|debug)\M)', 'gi'))
      <> (select count(*) from regexp_matches(
            s.src, 'raise\s+exception\s+''[^'']+''\s+using\s+errcode\s*=\s*''P0001''', 'gi'))
$$;

-- 1. no raise outside the registry form
select is_empty($$select * from pg_temp.raise_offenders()$$,
  'K11: every raise in public / porta_private functions is raise exception ''<code>'' using errcode = ''P0001''');

-- 2. the scanner sees the baseline (a scanner that finds nothing must not read as a pass)
select cmp_ok((select count(*) from pg_temp.raise_sites()), '>=', 3::bigint,
  'K11: the scanner finds the baseline raise sites');

-- 3. the raised (code, function) pairs equal error_codes.json (status "raised", raisedBy)
select set_eq($$select code, fn from pg_temp.raise_sites()$$,
  $$values
    ('permission-not-allowed', 'porta_private.require_approved_member'),
    ('permission-not-allowed', 'porta_private.require_admin'),
    ('permission-not-allowed', 'porta_private.community_members_transition'),
    ('permission-not-allowed', 'public.join_community'),
    ('permission-not-allowed', 'public.cancel_join'),
    ('permission-not-allowed', 'public.decide_member'),
    ('community-membership-removed', 'public.join_community'),
    ('community-not-pending', 'public.cancel_join'),
    ('community-not-pending', 'public.decide_member'),
    ('community-invalid-decision', 'public.decide_member'),
    ('invalid-request-key', 'porta_private.normalise_request_key'),
    ('invalid-time-zone', 'porta_private.communities_validate_time_zone'),
    ('invalid-time-zone', 'porta_private.ai_settings_validate_reset_zone'),
    ('rate-limited', 'porta_private.rate_limit_require'),
    ('rate-limit-invalid', 'porta_private.rate_limit_validate'),
    ('rate-limit-invalid', 'porta_private.rate_limit_window_start'),
    ('rate-limit-invalid', 'porta_private.rate_limit_ip_subject'),
    ('AI_DISABLED', 'public.ai_draft_authorize'),
    ('AI_QUOTA_USER', 'public.ai_draft_authorize'),
    ('AI_QUOTA_GLOBAL', 'public.ai_draft_authorize'),
    ('permission-not-allowed', 'public.create_one_time_permission'),
    ('permission-not-allowed', 'public.list_my_permissions'),
    ('permission-not-allowed', 'public.get_permission'),
    ('permission-invalid', 'public.create_one_time_permission'),
    ('permission-request-reused', 'public.create_one_time_permission'),
    ('permission-not-found', 'public.get_permission'),
    ('permission-not-allowed', 'public.set_notify_on_entry'),
    ('permission-invalid', 'public.set_notify_on_entry'),
    ('permission-not-found', 'public.set_notify_on_entry'),
    ('permission-invalid-transition', 'public.set_notify_on_entry'),
    ('permission-not-allowed', 'porta_private.change_lifecycle'),
    ('permission-not-found', 'porta_private.change_lifecycle'),
    ('permission-invalid-transition', 'porta_private.change_lifecycle'),
    ('invitation-not-owner', 'public.link_for'),
    ('activity-event-invalid', 'porta_private.access_events_guard'),
    ('activity-event-invalid', 'porta_private.record_gate_receipt'),
    ('activity-event-invalid', 'porta_private.record_rate_limit_summary'),
    ('activity-filter-invalid', 'public.list_my_access_events'),
    ('notification-setting-invalid', 'public.set_entry_notifications'),
    ('permission-not-allowed', 'public.unregister_device'),
    ('notification-device-invalid', 'public.register_device'),
    ('notification-device-invalid', 'public.unregister_device')
  $$,
  'K11: raised codes and their functions equal test/fixtures/error_codes.json');

-- 4. codes are the registry style (hyphenated lower case)
select is_empty($$select code from pg_temp.raise_sites()
                   where code !~ '^[a-z]+(-[a-z]+)+$' and code !~ '^AI_[A-Z]+(_[A-Z]+)*$'$$,
  'K11: every raised code is hyphenated lower case, except the AI_ family D-75 fixed in UPPER_SNAKE');

-- 5. the codes reach the client as P0001 with the code as the message
select throws_ok($$select porta_private.normalise_request_key('not-a-key')$$,
  'P0001', 'invalid-request-key', 'K11: invalid-request-key is P0001 with the code as message');
select throws_ok($$select * from porta_private.require_approved_member()$$,
  'P0001', 'permission-not-allowed', 'K11: permission-not-allowed is P0001 with the code as message');

-- 6. enums: stored CHECK values equal enums.json
select set_eq(
  $$select m[1] from pg_constraint c
      cross join lateral regexp_matches(pg_get_constraintdef(c.oid), '''([A-Z_]+)''', 'g') as m
     where c.conrelid = 'public.community_members'::regclass and c.contype = 'c'
       and pg_get_constraintdef(c.oid) ~ '\mrole\M'$$,
  $$values ('RESIDENT'), ('ADMIN')$$,
  'K9: community_members.role values equal test/fixtures/enums.json (membership_role)');
select set_eq(
  $$select m[1] from pg_constraint c
      cross join lateral regexp_matches(pg_get_constraintdef(c.oid), '''([A-Z_]+)''', 'g') as m
     where c.conrelid = 'public.community_members'::regclass and c.contype = 'c'
       and pg_get_constraintdef(c.oid) ~ '\mstatus\M'$$,
  $$values ('PENDING'), ('APPROVED'), ('REJECTED'), ('REMOVED')$$,
  'K9: community_members.status values equal test/fixtures/enums.json (membership_status)');

select set_eq(
  $$select m[1] from pg_constraint c
      cross join lateral regexp_matches(pg_get_constraintdef(c.oid), '''([A-Z_]+)''', 'g') as m
     where c.conrelid = 'public.access_events'::regclass and c.conname = 'access_events_channel_check'$$,
  $$values ('WEB'), ('APP')$$,
  'K9: access_events.channel values equal test/fixtures/enums.json (access_event_channel)');
select set_eq(
  $$select m[1] from pg_constraint c
      cross join lateral regexp_matches(pg_get_constraintdef(c.oid), '''([A-Z_]+)''', 'g') as m
     where c.conrelid = 'public.access_events'::regclass and c.conname = 'access_events_result_check'$$,
  $$values ('GRANTED'), ('DENIED')$$,
  'K9: access_events.result values equal test/fixtures/enums.json (access_event_result)');

select set_eq(
  $$select m[1] from pg_constraint c
      cross join lateral regexp_matches(pg_get_constraintdef(c.oid), '''([A-Z_]+)''', 'g') as m
     where c.conrelid = 'public.permissions'::regclass and c.conname = 'permissions_type_check'$$,
  $$values ('ONE_TIME'), ('RECURRING')$$,
  'K9: permissions.type values equal test/fixtures/enums.json (permission_type)');
select set_eq(
  $$select m[1] from pg_constraint c
      cross join lateral regexp_matches(pg_get_constraintdef(c.oid), '''([A-Z_]+)''', 'g') as m
     where c.conrelid = 'public.permissions'::regclass and c.conname = 'permissions_stored_status_check'$$,
  $$values ('ACTIVE'), ('SUSPENDED'), ('CANCELLED')$$,
  'K9: permissions.stored_status values equal test/fixtures/enums.json (permission_stored_status)');
select set_eq(
  $$select m[1] from pg_constraint c
      cross join lateral regexp_matches(pg_get_constraintdef(c.oid), '''([A-Z_]+)''', 'g') as m
     where c.conrelid = 'public.permissions'::regclass and c.conname = 'permissions_created_via_check'$$,
  $$values ('FORM'), ('AI_DRAFT')$$,
  'K9: permissions.created_via values equal test/fixtures/enums.json (permission_created_via)');
select set_eq(
  $$select porta_private.permission_status(s, '2027-01-02', '2027-01-04', used, 1, at)
      from unnest(array['ACTIVE', 'SUSPENDED', 'CANCELLED']) s, generate_series(0, 1) used,
           unnest(array['2027-01-01', '2027-01-03', '2027-01-05']::timestamptz[]) at$$,
  $$values ('ACTIVE'), ('SCHEDULED'), ('SUSPENDED'), ('EXPIRED'), ('EXHAUSTED'), ('CANCELLED')$$,
  'K9: the computed permission status values equal test/fixtures/enums.json (permission_status)');

-- 7. the session-only value NONE (enums.json session_membership_status)
select ok((select position('''NONE''' in prosrc) > 0 from pg_proc
            where oid = 'public.get_my_session()'::regprocedure),
  'K9: get_my_session() can answer membership_status NONE');

select * from finish();
rollback;
