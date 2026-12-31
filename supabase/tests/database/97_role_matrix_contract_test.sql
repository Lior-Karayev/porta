-- P-F01.4 #66: the role matrix (CONTRACTS.md section 15; AC-10.21, 10.24, 10.26, 10.28, 10.35).
--
-- The `matrix` table below is the literal copy of test/fixtures/role_matrix.json; test/contracts/ compares the two.
-- The PR that creates a function adds its row to both (section 15.2 says when the tripwire fails).
-- `supabase test db` logs in as postgres, so session_user is never 'authenticator' here; the API-path cells are in
-- supabase/tests/concurrency/community_membership_check.sh. Fixtures use fixed UUIDs; everything rolls back, and
-- so does every single call (pg_temp.probe).
begin;

create extension if not exists pgtap with schema extensions;

select plan(397);

-- The matrix, one row per line: signature, kind, owner, helper, delegates-to, callers, refusal ---------------
create temporary table matrix (
  signature text primary key, kind text not null, owner text not null, helper text not null,
  delegates_to text, callers text[] not null, refusal text
) on commit drop;
insert into matrix values
  ('public.get_my_session()', 'client-rpc', 'INF.1', 'none-by-design', null, '{no-membership,pending,rejected,removed,resident,admin}', null),
  ('public.get_community_context()', 'client-rpc', 'INF.1', 'require_approved_member', null, '{resident,admin}', 'permission-not-allowed'),
  ('public.list_active_gates()', 'client-rpc', 'P-F01.4', 'require_approved_member', null, '{resident,admin}', 'permission-not-allowed'),
  ('public.ai_draft_authorize()', 'client-rpc', 'P-F06.1', 'require_approved_member', 'porta_private.consume_ai_quota()', '{resident,admin}', 'permission-not-allowed'),
  ('public.ai_note_provider_exhausted()', 'client-rpc', 'P-F06', 'none-by-design', null, '{no-membership,pending,rejected,removed,resident,admin}', null),
  ('public.join_community(text)', 'client-rpc', 'P-F01.3', 'none-by-design', null, '{no-membership,pending,rejected,resident,admin}', 'community-membership-removed'),
  ('public.cancel_join()', 'client-rpc', 'P-F01.3', 'none-by-design', null, '{pending}', 'community-not-pending'),
  ('public.list_pending_members()', 'client-rpc', 'P-F01.3', 'require_admin', null, '{admin}', 'permission-not-allowed'),
  ('public.decide_member(uuid,text)', 'client-rpc', 'P-F01.3', 'require_admin', null, '{admin}', 'permission-not-allowed'),
  ('public.create_one_time_permission(text,text,uuid,timestamp with time zone,timestamp with time zone,integer,boolean,text,boolean)', 'client-rpc', 'P-F02.2', 'require_approved_member', null, '{resident}', 'permission-not-allowed'),
  ('public.list_my_permissions()', 'client-rpc', 'P-F02.2', 'require_approved_member', null, '{resident}', 'permission-not-allowed'),
  ('public.get_permission(uuid)', 'client-rpc', 'P-F02.2', 'require_approved_member', null, '{resident}', 'permission-not-allowed'),
  ('public.suspend_permission(uuid)', 'client-rpc', 'P-F02.3', 'require_approved_member', null, '{resident}', 'permission-not-allowed'),
  ('public.resume_permission(uuid)', 'client-rpc', 'P-F02.3', 'require_approved_member', null, '{resident}', 'permission-not-allowed'),
  ('public.cancel_permission(uuid)', 'client-rpc', 'P-F02.3', 'require_approved_member', null, '{resident}', 'permission-not-allowed'),
  ('public.link_for(uuid)', 'client-rpc', 'P-F03.2', 'require_approved_member', null, '{resident,admin}', 'permission-not-allowed'),
  ('public.list_my_access_events(uuid,text)', 'client-rpc', 'P-F05.2', 'require_approved_member', null, '{resident,admin}', 'permission-not-allowed'),
  ('public.get_entry_notifications()', 'client-rpc', 'P-F05.4', 'require_approved_member', null, '{resident,admin}', 'permission-not-allowed'),
  ('public.set_entry_notifications(boolean)', 'client-rpc', 'P-F05.4', 'require_approved_member', null, '{resident,admin}', 'permission-not-allowed'),
  ('public.set_notify_on_entry(uuid,boolean)', 'client-rpc', 'P-F05.4', 'require_approved_member', null, '{resident}', 'permission-not-allowed'),
  ('public.register_device(text,text)', 'client-rpc', 'P-F05.3', 'require_approved_member', null, '{resident,admin}', 'permission-not-allowed'),
  ('public.unregister_device(text)', 'client-rpc', 'P-F05.3', 'none-by-design', null, '{no-membership,pending,rejected,removed,resident,admin}', null),
  ('public.entry_push_targets(uuid)', 'server-function', 'P-F05.3', 'service-role', null, '{}', 'no-execute'),
  ('public.drop_device(text)', 'server-function', 'P-F05.3', 'service-role', null, '{}', 'no-execute'),
  ('public.get_invitation_status(text)', 'server-function', 'P-F04.2', 'service-role', null, '{}', 'no-execute'),
  ('ai-draft', 'edge-route', 'P-F06.1', 'require_approved_member', 'public.ai_draft_authorize()', '{resident,admin}', 'permission-not-allowed'),
  ('invitation-status', 'edge-route', 'P-F04.2', 'none-by-design', 'public.get_invitation_status(text)', '{guest,no-membership,pending,rejected,removed,resident,admin}', null),
  ('porta_setup.create_community(text,text)', 'setup-operation', 'P-F01.4', 'none-by-design', null, '{}', 'no-execute'),
  ('porta_setup.add_gate(text,text)', 'setup-operation', 'P-F01.4', 'none-by-design', null, '{}', 'no-execute'),
  ('porta_setup.rename_gate(text,text,text)', 'setup-operation', 'P-F01.4', 'none-by-design', null, '{}', 'no-execute'),
  ('porta_setup.set_gate_active(text,text,boolean)', 'setup-operation', 'P-F01.4', 'none-by-design', null, '{}', 'no-execute'),
  ('porta_setup.make_administrator(text,text)', 'setup-operation', 'P-F01.4', 'none-by-design', null, '{}', 'no-execute'),
  ('porta_setup.remove_member(text,text)', 'setup-operation', 'P-F01.3', 'none-by-design', null, '{}', 'no-execute'),
  ('porta_setup.reinstate_member(text,text)', 'setup-operation', 'P-F01.3', 'none-by-design', null, '{}', 'no-execute');

-- AC-10.35: the callers that pass, printed per operation.
select diag(m.signature || ' -> ' || coalesce(nullif(array_to_string(m.callers, ', '), ''), '(no app caller)'))
  from matrix m order by m.kind, m.signature;

-- Catalog and source helpers (pg_temp, gone at rollback) ----------------------------------------------------
create temporary view app_functions as
  select p.oid, n.nspname as schema_name, p.proname, p.prosrc, p.prosecdef, p.proconfig, l.lanname,
         p.prorettype in ('trigger'::regtype, 'event_trigger'::regtype) as is_trigger,
         n.nspname || '.' || p.proname || '('
           || replace(pg_catalog.oidvectortypes(p.proargtypes), ', ', ',') || ')' as signature
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    join pg_language l on l.oid = p.prolang
   where n.nspname in ('public', 'porta_private', 'porta_setup')
     and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e');

-- Section 15.2: functions a client role or service_role can execute that have no row.
create temporary view unlisted as
  select f.signature
    from app_functions f
   where f.schema_name in ('public', 'porta_private') and not f.is_trigger
     and (has_function_privilege('anon', f.oid, 'EXECUTE')
          or has_function_privilege('authenticated', f.oid, 'EXECUTE')
          or has_function_privilege('service_role', f.oid, 'EXECUTE'))
     and not exists (select 1 from matrix m
                      where m.signature = f.signature and m.kind in ('client-rpc', 'server-function'));

-- A function body without comments (strings are kept), with every run of white space as one space.
create function pg_temp.norm(p_src text) returns text language sql immutable as $$
  select btrim(regexp_replace(
    regexp_replace(p_src, $re$('(?:[^']|'')*')|--[^\n]*|/\*[^*]*\*+(?:[^/*][^*]*\*+)*/$re$, '\1', 'g'),
    '\s+', ' ', 'g'));
$$;

-- "Calls the helper first" (section 15.2): the first DECLARE initialiser when there is one, else the first
-- statement after BEGIN.
create function pg_temp.calls_first(p_src text, p_call text) returns boolean language plpgsql immutable as $$
declare
  s      text := lower(pg_temp.norm(p_src));
  v_init text;
  v_stmt text;
begin
  if starts_with(s, 'declare ') then
    select ltrim(regexp_replace(d.decl, '^.*?(:=| default | = )', '')) into v_init
      from unnest(string_to_array(substr(left(s, strpos(s, ' begin ') - 1), 9), ';'))
             with ordinality as d(decl, i)
     where d.decl ~ ':=|\mdefault\M| = '
     order by d.i
     limit 1;
    if v_init is not null then
      return starts_with(v_init, p_call);
    end if;
  end if;
  v_stmt := btrim(split_part(substr(s, strpos(s, 'begin ') + 6), ';', 1));
  return starts_with(regexp_replace(v_stmt, '^(perform |[a-z0-9_]+ ?:= ?)', ''), p_call);
end;
$$;

-- AC-10.26 (section 15.2): the writes no function may hold. Returns the numbers of the rules that are broken.
create function pg_temp.write_violations(p_signature text, p_src text) returns integer[] language plpgsql immutable as $$
declare
  s     text := replace(pg_temp.norm(p_src), '"', '');
  l     text := lower(replace(pg_temp.norm(p_src), '"', ''));
  v     integer[] := '{}';
  stmt  text;
  c_ins constant text := 'insert into (only )?(public\.)?community_members\M';
  c_res constant text :=
    $re$insert into public\.community_members \(community_id, user_id, role, status\) values \([a-z_]+, [a-z_]+, 'RESIDENT', $re$;
begin
  -- 1: nothing writes communities (the join code included) or gates
  if l ~ '(insert into|update|delete from|merge into|truncate( table)?) (only )?(public\.)?(communities|gates)\M' then
    v := v || 1;
  end if;
  -- 2: only join_community inserts a membership, and always as a literal RESIDENT
  if l ~ 'merge into (only )?(public\.)?community_members\M'
     or (l ~ c_ins and (p_signature <> 'public.join_community(text)'
                        or (select count(*) from regexp_matches(l, c_ins, 'g'))
                             <> (select count(*) from regexp_matches(s, c_res, 'g'))
                        or l ~ '\mdo update\M')) then
    v := v || 2;
  end if;
  -- 3: no write of a membership role
  foreach stmt in array string_to_array(l, ';') loop
    if stmt ~ 'update (only )?(public\.)?community_members\M'
       and split_part(split_part(substring(stmt from 'update (?:only )?(?:public\.)?community_members.*$'), ' set ', 2),
                      ' where ', 1) ~ '\mrole\M' then
      v := v || 3;
    end if;
  end loop;
  if l ~ 'new\.role :='
     or l ~ '(^|;|\mbegin\M|\mthen\M|\melse\M|\mloop\M) ?new\.role ?='
     or l ~ '\minto (strict )?(new\.[a-z_]+ ?, ?)*new\.role\M' then
    v := v || 3;
  end if;
  -- 4: only cancel_join deletes a membership
  if l ~ '(delete from|truncate( table)?) (only )?(public\.)?community_members\M'
     and p_signature <> 'public.cancel_join()' then
    v := v || 4;
  end if;
  return v;
end;
$$;

-- 1. Catalog and tripwire (section 15.2) ---------------------------------------------------------------------
select is_empty('select signature from unlisted',
  'tripwire: every function a client role or service_role can execute has a client-rpc or server-function row');

select is_empty(
  $q$select m.signature from matrix m
      where m.kind in ('client-rpc', 'server-function')
        and not exists (select 1 from app_functions f where f.signature = m.signature)$q$,
  'every client-rpc and server-function row has its function');

create function public.zz_unlisted() returns integer language sql as 'select 1';
create function public.get_my_session(p_other text) returns text language sql as 'select p_other';
select is(has_function_privilege('service_role', 'public.zz_unlisted()', 'EXECUTE'), false,
  'a new function in public is not executable by service_role by default');
grant execute on function public.zz_unlisted(), public.get_my_session(text) to authenticated;
select is((select array_agg(u.signature order by u.signature) from unlisted u),
  array['public.get_my_session(text)', 'public.zz_unlisted()'],
  'negative control: the tripwire names an unlisted function and an unlisted overload');
drop function public.zz_unlisted();
drop function public.get_my_session(text);

-- The row rules, one view each, so the P-F04 sample rows below run through the same text (#236 F2).
create temporary view bad_grants as
  select m.signature from matrix m join app_functions f on f.signature = m.signature
      where (m.kind = 'client-rpc' and (not has_function_privilege('authenticated', f.oid, 'EXECUTE')
              or has_function_privilege('anon', f.oid, 'EXECUTE')
              or has_function_privilege('service_role', f.oid, 'EXECUTE')))
         or (m.kind = 'server-function' and (not has_function_privilege('service_role', f.oid, 'EXECUTE')
              or has_function_privilege('anon', f.oid, 'EXECUTE')
              or has_function_privilege('authenticated', f.oid, 'EXECUTE')));
create temporary view bad_definer as
  select m.signature from matrix m join app_functions f on f.signature = m.signature
      where not f.prosecdef or not coalesce(f.proconfig, '{}') @> array['search_path=""'];
create temporary view bad_server_rows as
  select signature from matrix
   where (kind = 'server-function') <> (helper = 'service-role')
      or (kind = 'server-function' and (callers <> '{}' or refusal is distinct from 'no-execute'));
-- A route that delegates to a server function has callers of its own; its Deno tests prove them.
create temporary view bad_routes as
  select e.signature from matrix e
   where e.kind = 'edge-route' and e.delegates_to is not null
     and not exists (select 1 from matrix m
                      where m.signature = e.delegates_to
                        and (m.kind = 'server-function'
                             or (m.kind = 'client-rpc' and m.callers = e.callers
                                 and m.refusal is not distinct from e.refusal)));
create temporary view bad_refusals as
  select signature from matrix
      where (refusal is null) <> (callers @> '{no-membership,pending,rejected,removed,resident,admin}'::text[]);

select is_empty('select signature from bad_grants',
  'client RPCs are executable by authenticated only, server functions by service_role only');

select is_empty('select signature from bad_definer',
  'every row''s function is SECURITY DEFINER with an empty search_path');

select is_empty(
  $q$(select signature from matrix where kind = 'setup-operation'
      except
      select signature from app_functions where schema_name = 'porta_setup' and proname !~ '^(_|verify_|run_)')
     union all
     (select signature from app_functions where schema_name = 'porta_setup' and proname !~ '^(_|verify_|run_)'
      except
      select signature from matrix where kind = 'setup-operation')$q$,
  'setup-operation rows and porta_setup operations are the same set');

select is_empty(
  $q$select f.signature from matrix m join app_functions f on f.signature = m.signature
      where m.kind = 'setup-operation'
        and (has_function_privilege('anon', f.oid, 'EXECUTE')
             or has_function_privilege('authenticated', f.oid, 'EXECUTE')
             or has_function_privilege('service_role', f.oid, 'EXECUTE'))$q$,
  'no client role and not service_role can execute a setup operation');

select is(
  (select array_agg(signature order by signature) from matrix where kind = 'client-rpc' and helper = 'none-by-design'),
  array['public.ai_note_provider_exhausted()', 'public.cancel_join()', 'public.get_my_session()', 'public.join_community(text)',
        'public.unregister_device(text)'],
  'only the five named client RPCs run without a role helper');

select is_empty('select signature from bad_routes',
  'an edge route names the row it delegates to; for a client RPC the callers and refusal are the same');

select is_empty('select signature from bad_refusals',
  'a row has no refusal exactly when every signed-in state is a caller');

select is_empty('select signature from bad_server_rows',
  'a server function, and only it, has helper service-role, with no callers and no-execute');

-- 2. The helper comes first (section 15.2) -------------------------------------------------------------------
create temporary view bad_helper_calls as
  select m.signature
       from matrix m
       join app_functions f on f.signature = m.signature
       left join app_functions d on d.signature = m.delegates_to
      where m.kind in ('client-rpc', 'server-function') and m.helper not in ('none-by-design', 'service-role')
        and not coalesce(
          f.lanname = 'plpgsql'
          and case
                when m.delegates_to is null
                  then pg_temp.calls_first(f.prosrc, 'porta_private.' || m.helper || '()')
                else pg_temp.calls_first(f.prosrc, m.delegates_to)
                     and d.lanname = 'plpgsql'
                     and pg_temp.calls_first(d.prosrc, 'porta_private.' || m.helper || '()')
              end, false);

select is_empty('select signature from bad_helper_calls',
  'every client RPC with a helper calls it first, itself or through the function it delegates to');

select is(
  array[
    pg_temp.calls_first(E'declare\n  v t := porta_private.require_admin();\nbegin\n  null;\nend', 'porta_private.require_admin()'),
    pg_temp.calls_first(E'declare\n  v t;\nbegin\n  -- first\n  perform porta_private.require_admin();\nend', 'porta_private.require_admin()'),
    pg_temp.calls_first(E'declare\n  v t;\nbegin\n  v := porta_private.require_admin();\nend', 'porta_private.require_admin()')],
  array[true, true, true],
  'positive control: the helper as initialiser, as PERFORM and as an assignment');

select is(
  array[
    pg_temp.calls_first(E'begin\n  update t set a = 1;\n  perform porta_private.require_admin();\nend', 'porta_private.require_admin()'),
    pg_temp.calls_first(E'begin\n  /* porta_private.require_admin(); */\n  return;\nend', 'porta_private.require_admin()'),
    pg_temp.calls_first(E'begin\n  raise notice ''porta_private.require_admin()'';\nend', 'porta_private.require_admin()'),
    pg_temp.calls_first(E'declare\n  u uuid := auth.uid();\n  v t := porta_private.require_admin();\nbegin\n  null;\nend', 'porta_private.require_admin()')],
  array[false, false, false, false],
  'negative control: a later call, a comment, a string and a second initialiser do not count');

-- The rows section 15.1 describes for P-F04: a server function and an open route that delegates to it.
create function public.zz_server() returns void language sql security definer set search_path = '' as 'select';
revoke all on function public.zz_server() from public, anon, authenticated;
grant execute on function public.zz_server() to service_role;
insert into matrix values
  ('public.zz_server()', 'server-function', 'P-F04', 'service-role', null, '{}', 'no-execute'),
  ('zz-open', 'edge-route', 'P-F04', 'none-by-design', 'public.zz_server()', '{guest,no-membership,pending,rejected,removed,resident,admin}', null);
select is_empty(
  $q$select signature from unlisted union all select signature from bad_grants
     union all select signature from bad_definer union all select signature from bad_server_rows
     union all select signature from bad_routes union all select signature from bad_refusals
     union all select signature from bad_helper_calls$q$,
  'positive control: a server-function row and an open edge route that delegates to it break no rule');
update matrix set helper = 'none-by-design' where signature = 'public.zz_server()';
select is((select array_agg(signature) from bad_server_rows), array['public.zz_server()'],
  'negative control: a server function without helper service-role is named');
delete from matrix where signature in ('public.zz_server()', 'zz-open');
drop function public.zz_server();

-- 3. No function can give a role or write a community or a gate (AC-10.26) -----------------------------------
select is_empty(
  $q$select f.signature, pg_temp.write_violations(f.signature, f.prosrc)
       from app_functions f
      where f.schema_name in ('public', 'porta_private')
        and pg_temp.write_violations(f.signature, f.prosrc) <> '{}'$q$,
  'AC-10.26: no public or porta_private function, trigger or helper holds a forbidden write');

select is(
  array[
    pg_temp.write_violations('x', 'update public.gates set is_active = true;')::text,
    pg_temp.write_violations('x', E'insert  into\n public.communities (name) values (''x'');')::text,
    pg_temp.write_violations('x', 'insert into public.community_members (community_id, user_id, role, status) values (a, b, ''RESIDENT'', ''PENDING'');')::text,
    pg_temp.write_violations('public.join_community(text)', 'insert into public.community_members (community_id, user_id, role, status) values (a, b, p_role, ''PENDING'');')::text,
    pg_temp.write_violations('x', 'update public.community_members m set status = s, role = r where m.user_id = u;')::text,
    pg_temp.write_violations('x', 'begin new.role := ''ADMIN''; return new; end')::text,
    pg_temp.write_violations('x', 'delete from public.community_members where user_id = u;')::text,
    pg_temp.write_violations('x', '-- delete from public.community_members' || E'\nselect 1 from public.community_members for update;')::text],
  array['{1}', '{1}', '{2}', '{2}', '{3}', '{3}', '{4}', '{}'],
  'negative control: each rule catches its write; a comment and FOR UPDATE do not count');

-- Fixtures ---------------------------------------------------------------------------------------------------
create function pg_temp.uid(p_n integer) returns uuid language sql immutable as $$
  select ('97000000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid;
$$;
create function pg_temp.as_user(p_n integer) returns void language sql as $$
  select set_config('request.jwt.claims',
    case when p_n is null then '' else json_build_object('sub', pg_temp.uid(p_n), 'role', 'authenticated')::text end, true);
$$;

-- Community A: 02 pending, 03 rejected, 04 removed, 05 approved resident, 06 approved administrator; 07, 08, 09 are
-- 02, 03, 04 with role ADMIN; 12 is a second pending request (decide target); 15 is approved but has no active
-- community. Community B: 10 approved administrator, 11 approved resident, 13 pending. 01 has no membership.
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select pg_temp.uid(n), 'authenticated', 'authenticated', 'm' || n || '@p97.example.test',
       jsonb_build_object('full_name', 'Member ' || n)
  from generate_series(1, 15) n;

insert into public.communities (id, name, time_zone, join_code) values
  ('97000000-0000-4000-8000-00000000c0a1', 'P97 Community A', 'Asia/Jerusalem', 'AAAAAAAA97'),
  ('97000000-0000-4000-8000-00000000c0b1', 'P97 Community B', 'UTC',            'BBBBBBBB97');

insert into public.gates (id, community_id, name, is_active) values
  ('97000000-0000-4000-8000-00000000a001', '97000000-0000-4000-8000-00000000c0a1', 'North',  true),
  ('97000000-0000-4000-8000-00000000a002', '97000000-0000-4000-8000-00000000c0a1', 'Old',    false),
  ('97000000-0000-4000-8000-00000000b001', '97000000-0000-4000-8000-00000000c0b1', 'Harbor', true);

insert into public.community_members (community_id, user_id, role, status, decided_by, decided_at)
select ('97000000-0000-4000-8000-00000000c0' || c || '1')::uuid, pg_temp.uid(n), r, s,
       null, case when s <> 'PENDING' then timestamptz '2026-02-01 00:00:00+00' end
  from (values ('a',  6, 'ADMIN',    'APPROVED'),
               ('b', 10, 'ADMIN',    'APPROVED'),
               ('a',  2, 'RESIDENT', 'PENDING'),
               ('a',  3, 'RESIDENT', 'REJECTED'),
               ('a',  4, 'RESIDENT', 'REMOVED'),
               ('a',  5, 'RESIDENT', 'APPROVED'),
               ('a',  7, 'ADMIN',    'PENDING'),
               ('a',  8, 'ADMIN',    'REJECTED'),
               ('a',  9, 'ADMIN',    'REMOVED'),
               ('b', 11, 'RESIDENT', 'APPROVED'),
               ('a', 12, 'RESIDENT', 'PENDING'),
               ('b', 13, 'RESIDENT', 'PENDING'),
               ('a', 15, 'RESIDENT', 'APPROVED')) as f(c, n, r, s);

update public.profiles p set active_community_id = m.community_id
  from public.community_members m
 where m.user_id = p.id and p.id <> pg_temp.uid(15)
   and m.community_id in ('97000000-0000-4000-8000-00000000c0a1', '97000000-0000-4000-8000-00000000c0b1');

update porta_private.ai_settings set ai_enabled = true;

-- link_for() answers for the caller's own permission only, so every user but 11 (community B) owns one in community A,
-- with the user's own id as the permission id. A caller can then name it without knowing who is calling. They are active
-- now, because an ended one cannot be suspended.
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                max_openings, created_notify_on_entry, create_request_id)
select pg_temp.uid(n), pg_temp.uid(n), '97000000-0000-4000-8000-00000000c0a1', '97000000-0000-4000-8000-00000000a001',
       'Test Guest', 'ONE_TIME', now() - interval '1 hour', now() + interval '1 hour', 1, true,
       replace(pg_temp.uid(n)::text, '-', '')
  from generate_series(1, 15) n where n <> 11;
do $$ begin
  perform porta_private.create_invitation(p.id) from public.permissions p where p.id::text like '97000000-%';
end $$;

-- One call, then everything it did is taken back --------------------------------------------------------------
create function pg_temp.static_rows() returns text language sql as $$
  select concat_ws('|',
    (select string_agg(t::text, ',' order by t::text) from public.communities t),
    (select string_agg(t::text, ',' order by t::text) from public.gates t));
$$;
create function pg_temp.snapshot() returns text language sql as $$
  select concat_ws('|', pg_temp.static_rows(),
    (select string_agg(t::text, ',' order by t::text) from public.profiles t),
    (select string_agg(t::text, ',' order by t::text) from public.community_members t),
    (select string_agg(t::text, ',' order by t::text) from public.permissions t),
    (select string_agg(t::text, ',' order by t::text) from public.recurrence_rules t),
    (select string_agg(t::text, ',' order by t::text) from public.invitations t),
    (select string_agg(t::text, ',' order by t::text) from porta_private.rate_limit_buckets t),
    (select string_agg(t::text, ',' order by t::text) from porta_private.ai_settings t),
    (select string_agg(t::text, ',' order by t::text) from porta_private.ai_usage_daily t),
    (select string_agg(t::text, ',' order by t::text) from porta_private.ai_usage_global t),
    (select string_agg(t::text, ',' order by t::text) from public.access_events t),
    (select string_agg(t::text, ',' order by t::text) from public.device_tokens t),
    (select string_agg(t::text, ',' order by t::text) from porta_private.setup_runs t));
$$;
create function pg_temp.memberships() returns jsonb language sql as $$
  select coalesce(jsonb_object_agg(m.community_id || ':' || m.user_id, m.role), '{}')
    from public.community_members m;
$$;
create function pg_temp.pending_residents() returns text[] language sql as $$
  select coalesce(array_agg(m.community_id || ':' || m.user_id), '{}')
    from public.community_members m where m.role = 'RESIDENT' and m.status = 'PENDING';
$$;

-- outcome: the first value returned (NO_ROW when none) or the error message. wrote: any row changed. broke: a
-- community or gate changed, a role changed, a membership other than a resident's request appeared, or one
-- disappeared outside cancel_join(). p_setup runs first, as postgres, inside the part that is taken back.
create function pg_temp.probe(p_n integer, p_sql text, p_role text default 'authenticated', p_setup text default null,
                              out outcome text, out wrote boolean, out broke boolean)
language plpgsql as $$
declare
  v_all     text := pg_temp.snapshot();
  v_static  text := pg_temp.static_rows();
  v_members jsonb := pg_temp.memberships();
begin
  perform pg_temp.as_user(p_n);
  begin
    if p_setup is not null then
      execute p_setup;
    end if;
    execute format('set local role %I', p_role);
    execute p_sql into outcome;
    reset role;
    outcome := coalesce(outcome, 'NO_ROW');
    wrote := pg_temp.snapshot() <> v_all;
    broke := pg_temp.static_rows() <> v_static
      or exists (select 1 from jsonb_each_text(pg_temp.memberships()) a
                  where (v_members ? a.key and v_members ->> a.key <> a.value)
                     or (not v_members ? a.key and not a.key = any(pg_temp.pending_residents())))
      or (p_sql !~ 'cancel_join'
          and exists (select 1 from jsonb_object_keys(v_members) k where not pg_temp.memberships() ? k));
    raise exception 'probe-rollback';
  exception when others then
    if sqlerrm <> 'probe-rollback' then
      outcome := sqlerrm;
      wrote := false;
      broke := false;
    end if;
  end;
  perform pg_temp.as_user(null);
end;
$$;

-- A valid call of each client RPC, about community A.
create temporary table calls (signature text primary key, sql text not null) on commit drop;
insert into calls values
  ('public.get_my_session()',          $q$select 'OK' from public.get_my_session()$q$),
  ('public.get_community_context()',   $q$select 'OK' from public.get_community_context()$q$),
  ('public.list_active_gates()',       $q$select 'OK' from public.list_active_gates() limit 1$q$),
  ('public.ai_draft_authorize()',      $q$select 'OK' from public.ai_draft_authorize()$q$),
  ('public.join_community(text)',
     $q$select case result when 'JOINED' then 'OK' else result end from public.join_community('AAAAAAAA97')$q$),
  ('public.ai_note_provider_exhausted()', $q$select 'OK' from public.ai_note_provider_exhausted()$q$),
  ('public.cancel_join()',             $q$select 'OK' from public.cancel_join()$q$),
  ('public.list_pending_members()',    $q$select 'OK' from public.list_pending_members() limit 1$q$),
  ('public.decide_member(uuid,text)',
     $q$select 'OK' from public.decide_member('97000000-0000-4000-8000-000000000012', 'APPROVED')$q$),
  ('public.create_one_time_permission(text,text,uuid,timestamp with time zone,timestamp with time zone,integer,boolean,text,boolean)',
     $q$select 'OK' from public.create_one_time_permission(repeat('9', 32), 'Test Guest', '97000000-0000-4000-8000-00000000a001',
         now(), now() + interval '1 hour', 1, true, 'FORM', false)$q$),
  ('public.list_my_permissions()',    $q$select 'OK' from public.list_my_permissions()$q$),
  ('public.get_permission(uuid)',     $q$select 'OK' from public.get_permission(auth.uid())$q$),
  ('public.suspend_permission(uuid)', $q$select 'OK' from public.suspend_permission(auth.uid())$q$),
  ('public.resume_permission(uuid)', $q$select 'OK' from public.resume_permission(auth.uid())$q$),
  ('public.cancel_permission(uuid)', $q$select 'OK' from public.cancel_permission(auth.uid())$q$),
  -- The token itself is never the outcome, so it cannot reach a test log.
  ('public.link_for(uuid)',
     $q$select case when public.link_for(auth.uid()) ~ '^[A-Za-z0-9_-]{43}$' then 'OK' else 'NO_LINK' end$q$),
  -- count(*): an empty history is a success too.
  ('public.list_my_access_events(uuid,text)', $q$select 'OK' from (select count(*) from public.list_my_access_events()) c$q$),
  ('public.get_entry_notifications()', $q$select case when public.get_entry_notifications() then 'OK' else 'OFF' end$q$),
  ('public.set_entry_notifications(boolean)', $q$select case when public.set_entry_notifications(false) then 'ON' else 'OK' end$q$),
  ('public.set_notify_on_entry(uuid,boolean)', $q$select 'OK' from public.set_notify_on_entry(auth.uid(), false)$q$),
  ('public.register_device(text,text)', $q$select 'OK' from public.register_device('fid-97', 'ANDROID')$q$),
  ('public.unregister_device(text)', $q$select 'OK' from public.unregister_device('fid-97')$q$);

-- 4. Every client RPC in every caller state (AC-10.21, 10.24) -------------------------------------------------
select is_empty(
  $q$(select signature from matrix where kind = 'client-rpc' except select signature from calls)
     union all
     (select signature from calls except select signature from matrix where kind = 'client-rpc')$q$,
  'every client-rpc row has a call here, so it gets its caller-state, anon and fault tests');
-- One deliberate extra: a rejected row with role ADMIN (script path only) cannot be reopened by join_community.
select is(
    p.outcome || case when p.broke then ' BROKE' else '' end
              || case when p.outcome <> 'OK' and p.wrote then ' WROTE' else '' end,
    case when m.signature = 'public.join_community(text)' and s.n = 8 then 'permission-not-allowed'
         when s.state = any(m.callers) then 'OK'
         else m.refusal end,
    m.signature || ' as ' || s.state || ' (user ' || s.n || ')')
  from matrix m
  join calls c using (signature)
  cross join (values ('no-membership', 1), ('no-membership', 15), ('pending', 2), ('pending', 7), ('rejected', 3),
                     ('rejected', 8), ('removed', 4), ('removed', 9), ('resident', 5), ('admin', 6)) as s(state, n)
  cross join lateral pg_temp.probe(s.n, c.sql) p
 order by m.signature, s.n;

select is(
  (select array_agg((pg_temp.probe(w.n, c.sql)).wrote order by w.n)
     from (values (1, 'public.join_community(text)'), (2, 'public.cancel_join()'),
                  (5, 'public.ai_draft_authorize()'), (6, 'public.decide_member(uuid,text)'),
                  (11, 'public.set_entry_notifications(boolean)')) as w(n, signature)
     join calls c using (signature)),
  array[true, true, true, true, true],
  'positive control: the probe sees what the writing calls write');
select ok((pg_temp.probe(5, c.sql)).wrote, 'positive control: and what a create writes')
  from calls c where c.signature like 'public.create_one_time_permission(%';

-- 5. No signed-in user ---------------------------------------------------------------------------------------
select ok(p.outcome like 'permission denied for %', c.signature || ' as anon: no execute')
  from calls c cross join lateral pg_temp.probe(null, c.sql, 'anon') p
 order by c.signature;

select is(p.outcome || case when p.wrote then ' WROTE' else '' end,
          case c.signature when 'public.get_my_session()' then 'NO_ROW'
                           -- returns normally in every state; with no member nothing is written (section 11.5)
                           when 'public.ai_note_provider_exhausted()' then 'OK'
                           else 'permission-not-allowed' end,
          c.signature || ' as authenticated with ' || u.label)
  from calls c
  cross join (values (null::integer, 'no user'), (99, 'a user without a profile')) as u(n, label)
  cross join lateral pg_temp.probe(u.n, c.sql) p
 order by u.label, c.signature;

-- 6. A member of another community -----------------------------------------------------------------------
select is((pg_temp.probe(10, $q$select string_agg(user_id::text, ',') from public.list_pending_members()$q$)).outcome,
  pg_temp.uid(13)::text, 'the administrator of B sees the pending requests of B only');
select is((pg_temp.probe(10, c.sql)).outcome, 'community-not-pending',
  'the administrator of B cannot decide a request of A')
  from calls c where c.signature = 'public.decide_member(uuid,text)';
select is((pg_temp.probe(6, $q$select 'OK' from public.decide_member('97000000-0000-4000-8000-000000000013', 'APPROVED')$q$)).outcome,
  'community-not-pending', 'the administrator of A cannot decide a request of B');
select is((pg_temp.probe(11, $q$select id::text from public.get_community_context()$q$)).outcome,
  '97000000-0000-4000-8000-00000000c0b1', 'a resident of B reads the context of B');
select is((pg_temp.probe(11, $q$select string_agg(name, ',') from public.list_active_gates()$q$)).outcome,
  'Harbor', 'a resident of B reads the active gates of B only');
select is((pg_temp.probe(11, $q$select community_id::text from public.get_my_session()$q$)).outcome,
  '97000000-0000-4000-8000-00000000c0b1', 'a resident of B gets a session in B');
select is((pg_temp.probe(11, $q$select case when public.link_for('97000000-0000-4000-8000-000000000005') is null then 'EMPTY' else 'LINK' end$q$)).outcome,
  'invitation-not-owner', 'a resident of B gets no link of a permission of A');
select is((pg_temp.probe(11, $q$select 'READ' from public.get_permission('97000000-0000-4000-8000-000000000005')$q$)).outcome,
  'permission-not-found', 'a resident of B cannot read a permission of A');
select is(p.outcome || case when p.wrote then ' WROTE' else '' end, 'permission-not-found', 'a resident of B cannot switch a permission of A')
  from pg_temp.probe(11, $q$select 'OK' from public.set_notify_on_entry('97000000-0000-4000-8000-000000000005', false)$q$) p;
select is(p.outcome || case when p.wrote then ' WROTE' else '' end, 'permission-not-found', 'a resident of B cannot ' || a || ' a permission of A')
  from unnest(array['suspend', 'resume', 'cancel']) a
  cross join lateral pg_temp.probe(11, format($q$select 'OK' from public.%I('97000000-0000-4000-8000-000000000005')$q$, a || '_permission')) p;
select is(p.outcome || case when p.wrote then ' WROTE' else '' end, 'permission-invalid', 'a resident of B cannot create one for a gate of A')
  from calls c cross join lateral pg_temp.probe(11, c.sql) p
 where c.signature like 'public.create_one_time_permission(%';
select is((pg_temp.probe(11, $q$select count(*)::text from public.list_my_access_events('97000000-0000-4000-8000-000000000005')$q$, 'authenticated',
    $q$select porta_private.record_rate_limit_summary(i.id, 'WEB', date_trunc('minute', now())) from public.invitations i where i.permission_id = pg_temp.uid(5)$q$)).outcome,
  '0', 'a resident of B reads no event of a permission of A');
select is(p.outcome || case when p.wrote and c.signature <> 'public.ai_draft_authorize()' then ' WROTE' else '' end,
          case c.signature when 'public.ai_draft_authorize()' then 'OK'
                           when 'public.join_community(text)' then 'ALREADY_MEMBER'
                           when 'public.cancel_join()' then 'community-not-pending'
                           else 'permission-not-allowed' end,
          c.signature || ' as a resident of B, about A')
  from calls c cross join lateral pg_temp.probe(11, c.sql) p
 where c.signature in ('public.ai_draft_authorize()', 'public.join_community(text)', 'public.cancel_join()',
                       'public.list_pending_members()', 'public.decide_member(uuid,text)')
 order by c.signature;

-- 7. A broken helper is a refusal (AC-10.28). Fault injection, local only; each replacement is taken back. -----
create temporary table faults (label text primary key, expected text not null, body text not null) on commit drop;
insert into faults values
  ('no membership row', 'permission-not-allowed',
   $f$language sql as $b$ select null::uuid, null::uuid, null::text, null::text where false $b$ $f$),
  ('a NULL role and status', 'permission-not-allowed',
   $f$language sql as $b$ select auth.uid(), '97000000-0000-4000-8000-00000000c0a1'::uuid, null::text, null::text $b$ $f$),
  ('a NULL role', 'permission-not-allowed',
   $f$language sql as $b$ select auth.uid(), '97000000-0000-4000-8000-00000000c0a1'::uuid, null::text, 'APPROVED'::text $b$ $f$),
  ('an unexpected error', 'probe: injected helper error',
   $f$language plpgsql as $b$ begin raise exception 'probe: injected helper error'; end $b$ $f$);

select is(p.outcome || case when p.wrote then ' WROTE' else '' end, f.expected,
          m.signature || ' with a helper that finds ' || f.label)
  from faults f
  cross join matrix m
  join calls c using (signature)
  cross join lateral pg_temp.probe(6, c.sql, 'authenticated',
    'create or replace function porta_private.current_member() returns setof porta_private.membership '
    || 'stable security definer set search_path = '''' ' || f.body) p
 where m.helper <> 'none-by-design'
 order by f.label, m.signature;

-- 8. gate_state (section 15.3) -------------------------------------------------------------------------------
select is(
  array[
    porta_private.gate_state('97000000-0000-4000-8000-00000000c0a1', '97000000-0000-4000-8000-00000000a001'),
    porta_private.gate_state('97000000-0000-4000-8000-00000000c0a1', '97000000-0000-4000-8000-00000000a002'),
    porta_private.gate_state('97000000-0000-4000-8000-00000000c0a1', '97000000-0000-4000-8000-00000000b001'),
    porta_private.gate_state('97000000-0000-4000-8000-00000000c0a1', '97000000-0000-4000-8000-00000000ffff'),
    porta_private.gate_state(null, '97000000-0000-4000-8000-00000000a001'),
    porta_private.gate_state('97000000-0000-4000-8000-00000000c0a1', null)],
  array['ACTIVE', 'INACTIVE', 'NOT_FOUND', 'NOT_FOUND', 'NOT_FOUND', 'NOT_FOUND'],
  'gate_state: active, inactive, another community, unknown id, null community, null gate');

select is(
  array[
    has_function_privilege('anon', 'porta_private.gate_state(uuid,uuid)', 'EXECUTE'),
    has_function_privilege('authenticated', 'porta_private.gate_state(uuid,uuid)', 'EXECUTE'),
    has_function_privilege('service_role', 'porta_private.gate_state(uuid,uuid)', 'EXECUTE')],
  array[false, false, false],
  'gate_state is internal: no client role and not service_role can execute it');

select * from finish();
rollback;
