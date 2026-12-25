-- Local seed (INF.1 #76; CONTRACTS.md K9, C1). Idempotent: running it twice changes nothing and creates no
-- duplicates. `supabase start`, `supabase db start` (fresh volume) and `supabase db reset` run it after the
-- migrations, on the LOCAL stack only. It is NOT a hosted seed: the hosted project gets one community, one
-- gate and one administrator from the setup script with Lior's approval (SUPABASE_SETUP_DECISIONS section 4,
-- proposal section 5.2 step 5). Never apply this file to the hosted project: the accounts below share a
-- published, test-only password.
--
-- Fixed ids (a contract with the app and every feature owner's tests; table in supabase/README.md):
--   community  5eed0001-0000-4000-8000-000000000001
--   gates      5eed0002-0000-4000-8000-00000000000N   (N = 1 Main gate, 2 Parking gate, 3 Service gate, closed)
--   users      5eed0003-0000-4000-8000-00000000000N   (N = 1 resident, 2 administrator, 3 pending, 4 none)
-- The ids do not collide with the pgTAP fixtures (00000000-0000-4000-8000-0000000000NN).
--
-- Accounts are created the way the app creates them: an auth.users row (plus its email identity, so the
-- password login works), and the sign-up trigger (porta_private.handle_new_user) writes the profiles row from
-- raw_user_meta_data.full_name. Memberships are written by this script, which the proposal allows for the
-- seeded administrator and first members (section 3 step 5): decided_at is set on every non-PENDING row, and
-- decided_by is null for the administrator (the script decided).
-- No real person, address or key appears here.

-- Community and gates (re-asserted on every run) -------------------------------------------------------
insert into public.communities (id, name, time_zone, join_code)
values ('5eed0001-0000-4000-8000-000000000001', 'Porta Demo Community', 'Asia/Jerusalem', 'DEMOJOIN001')
on conflict (id) do update
  set name = excluded.name, time_zone = excluded.time_zone, join_code = excluded.join_code;

insert into public.gates (id, community_id, name, is_active)
values ('5eed0002-0000-4000-8000-000000000001', '5eed0001-0000-4000-8000-000000000001', 'Main gate', true),
       ('5eed0002-0000-4000-8000-000000000002', '5eed0001-0000-4000-8000-000000000001', 'Parking gate', true),
       ('5eed0002-0000-4000-8000-000000000003', '5eed0001-0000-4000-8000-000000000001', 'Service gate (closed)', false)
on conflict (id) do update
  set community_id = excluded.community_id, name = excluded.name, is_active = excluded.is_active;

-- Accounts (created once; an existing row is left as it is) ------------------------------------------
-- Password for all four, test-only and local-only: Porta-Demo-2026!
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
)
select '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
       extensions.crypt('Porta-Demo-2026!', extensions.gen_salt('bf')), now(),
       '{"provider": "email", "providers": ["email"]}'::jsonb,
       jsonb_build_object('full_name', u.full_name),
       now(), now(), '', '', '', ''
from (values
  ('5eed0003-0000-4000-8000-000000000001'::uuid, 'resident@demo.porta.test', 'Demo Resident'),
  ('5eed0003-0000-4000-8000-000000000002'::uuid, 'admin@demo.porta.test',    'Demo Admin'),
  ('5eed0003-0000-4000-8000-000000000003'::uuid, 'pending@demo.porta.test',  'Demo Pending'),
  ('5eed0003-0000-4000-8000-000000000004'::uuid, 'none@demo.porta.test',     'Demo Newcomer')
) as u (id, email, full_name)
on conflict (id) do nothing;

insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), u.id, u.id::text, 'email',
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true, 'phone_verified', false),
       now(), now(), now()
from auth.users u
where u.id in ('5eed0003-0000-4000-8000-000000000001', '5eed0003-0000-4000-8000-000000000002',
               '5eed0003-0000-4000-8000-000000000003', '5eed0003-0000-4000-8000-000000000004')
on conflict (provider_id, provider) do nothing;

-- A demo membership that a local session changed is deleted before it is seeded again: the transition trigger
-- (#56) refuses some changes back, such as APPROVED to PENDING, for every writer. Only the three demo members
-- of the demo community, and only when role or status differ; the pointer is set again below.
delete from public.community_members m
 using (values
   ('5eed0003-0000-4000-8000-000000000001'::uuid, 'RESIDENT', 'APPROVED'),
   ('5eed0003-0000-4000-8000-000000000002'::uuid, 'ADMIN', 'APPROVED'),
   ('5eed0003-0000-4000-8000-000000000003'::uuid, 'RESIDENT', 'PENDING')
 ) as seeded (user_id, role, status)
 where m.community_id = '5eed0001-0000-4000-8000-000000000001'
   and m.user_id = seeded.user_id
   and (m.role, m.status) is distinct from (seeded.role, seeded.status);

-- Memberships: administrator first (the resident's decided_by points at them) -------------------------
-- The administrator's decided_at is kept across runs; a PENDING row never carries decided_at or decided_by.
insert into public.community_members (community_id, user_id, role, status, decided_by, decided_at)
values
  ('5eed0001-0000-4000-8000-000000000001', '5eed0003-0000-4000-8000-000000000002', 'ADMIN', 'APPROVED',
   null, porta_private.porta_now()),
  ('5eed0001-0000-4000-8000-000000000001', '5eed0003-0000-4000-8000-000000000001', 'RESIDENT', 'APPROVED',
   '5eed0003-0000-4000-8000-000000000002', porta_private.porta_now()),
  ('5eed0001-0000-4000-8000-000000000001', '5eed0003-0000-4000-8000-000000000003', 'RESIDENT', 'PENDING',
   null, null)
on conflict (community_id, user_id) do update
  set role = excluded.role,
      status = excluded.status,
      decided_by = excluded.decided_by,
      decided_at = case when excluded.status = 'PENDING' then null
                        else coalesce(public.community_members.decided_at, excluded.decided_at) end;

-- The newcomer has NO membership by design (CONTRACTS.md 5.8). A local session may have joined a community with
-- this account, so a re-run takes the pointer and any membership of the newcomer away again (INF #168, RQA-B-10).
-- Memberships of the three members above are reset to the seeded state by the delete and upsert above: a PENDING
-- row that was approved by hand goes back to PENDING. Rows of other accounts are never touched.
update public.profiles set active_community_id = null where id = '5eed0003-0000-4000-8000-000000000004';
delete from public.community_members where user_id = '5eed0003-0000-4000-8000-000000000004';

-- Active community pointer (SB-17): the three members point at the demo community; the newcomer has none.
update public.profiles
   set active_community_id = '5eed0001-0000-4000-8000-000000000001'
 where id in ('5eed0003-0000-4000-8000-000000000001', '5eed0003-0000-4000-8000-000000000002',
              '5eed0003-0000-4000-8000-000000000003')
   and active_community_id is distinct from '5eed0001-0000-4000-8000-000000000001';

-- AI kill switch (INF #112): ON for local development and demos, so a draft needs no manual step (the
-- Edge Function ai-draft and the app tests of #113 and #114). The migration ships the switch OFF and this
-- file never reaches the hosted project, which keeps it OFF until Lior turns it on after the #111 check.
update porta_private.ai_settings
   set ai_enabled = true, updated_at = porta_private.porta_now()
 where ai_enabled is distinct from true;
