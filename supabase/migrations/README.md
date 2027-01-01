# Migrations

Notes on the shared migrations. The first one listed must stay the earliest:

- `20260101000000_porta_private_invitation_token_helpers.sql` (SB-11, LIO-152): the shared invitation
  token/digest helpers in `porta_private` (D-64). P-F03's `create_invitation` and P-F04's lookup
  **call** them and never re-implement them. Every other migration must have a later timestamp, so
  it runs after the helpers exist. A pgTAP test (`10_porta_private_token_helpers_test.sql`) fails if
  an earlier migration appears.

- `20261221034247_baseline_shared_schema.sql` (INF.1 #75; D-67 SB-16..SB-20): the default-privilege baseline (issue #123), `porta_private.porta_now()` and `normalise_request_key()`, the four shared tables `profiles`, `communities`, `community_members` and `gates` (RLS enabled, no policy, no client privilege), the sign-up trigger, the membership helpers `current_member()`, `require_approved_member()` and `require_admin()`, and the read RPCs `get_my_session()`, `get_community_context()` and `list_active_gates()`. Its tests are `20_baseline_privileges_test.sql` and `21_baseline_membership_test.sql`; the names are the contract rows of `docs/architecture/CONTRACTS.md`. Not in it, on purpose: `join_community`, `cancel_join`, `list_pending_members`, `decide_member` and the membership transition trigger (proposal section 3 and step 6, SB-23 open), the seed (#76) and the error-code registry (#77).

- `20261221051500_rate_limiting_infrastructure.sql` (INF #108; CONTRACTS.md section 9, K15; D-68): the rate-limiting infrastructure in `porta_private` only: the server-only `rate_limit_buckets` counters (RLS on, no client privilege), the fixed-window helpers `rate_limit_window_start`, `rate_limit_used`, `rate_limit_hit`, `rate_limit_check` and `rate_limit_require`, the keyed IP-digest subject `rate_limit_ip_subject`, and the registry codes `rate-limited` and `rate-limit-invalid`. Its test is `92_rate_limiting_test.sql`. Not in it, on purpose: any E-08 row or table (P-F04 and P-F05 own those) and the trusted client-IP header name (D-68, #146), so per-IP limits stay off until that is known.

- `20261227090000_p_f02_permissions.sql` (P-F02 #85; CONTRACTS.md section 16): the tables `public.permissions` and `public.recurrence_rules` (RLS on, no policy, no privilege for any API role). No function. Its test is `35_permissions_schema_test.sql`. The invitations (#94) and the activity log (#92) reference it, so their timestamps must be later.

- `20261228100000_p_f03_invitations.sql` (P-F03.2 #94; CONTRACTS.md section 17): the table `public.invitations` (RLS on, no policy, no client privilege), `porta_private.create_invitation(uuid)`, which the create RPCs of P-F02 call in their own transaction, and the client RPC `public.link_for(uuid)`. The token is kept in Supabase Vault only (D-65). Its test is `40_invitations_test.sql`. The create RPCs (#86) and the activity log (#92) use it, so their timestamps must be later.

- `20261228110000_p_f03_invitations_rpc_only.sql` (P-F03.2 #94): takes the last right on `public.invitations` from `service_role`, so the table is reached through functions only.

- `20261229090000_p_f02_one_time_permission_rpcs.sql` (P-F02.2 #86; CONTRACTS.md section 16.4): the client RPCs `public.create_one_time_permission`, `public.list_my_permissions()` and `public.get_permission(uuid)`, with their helpers in `porta_private`. No table, column or trigger. It uses nothing of a later-dated migration, so it can be released before the week-4 ones. It is **not released without** `20261228100000` and `20261228110000`: create calls `create_invitation`, and without it every create fails. Its tests are `41_one_time_permission_rpcs_test.sql` and `supabase/tests/concurrency/create_permission_concurrency.sh`.

- `20270104090000_p_f05_access_events.sql` (P-F05.2 #92; CONTRACTS.md section 18): the append-only activity log `public.access_events`, its only two writers `porta_private.record_gate_receipt` and `porta_private.record_rate_limit_summary` (called by P-F04 in its own transaction), the client RPC `public.list_my_access_events(uuid, text)`, and the table `public.device_tokens`. Its tests are `45_access_events_test.sql` and `supabase/tests/concurrency/access_events_concurrency.sh`. It is a week-3 migration. Its trigger **refuses** `TRUNCATE`; since #271 `destructive-scan.py` does not count the `TRUNCATE` event of a `CREATE TRIGGER` as destructive.

- `20270105090000_p_f04_invitation_status.sql` (P-F04.2 #59; CONTRACTS.md section 19): `public.get_invitation_status(text)`, for the Edge Function `invitation-status` only, and the decision `porta_private.guest_access_state`. No table, column or trigger. It uses `20261228100000` and `20261229090000`. Its test is `50_invitation_status_test.sql`. It is a week-3 migration.

- `20270111090000_community_membership.sql` (P-F01.3 #56; CONTRACTS.md section 14): `join_community`, `cancel_join`, `list_pending_members`, `decide_member`, the `community_members_transition` trigger (the only allowed membership moves; SB-23) and `porta_private.follow_active_community`, which the setup scripts now use too. Its tests are `95_community_membership_test.sql` (script path) and `supabase/tests/concurrency/community_membership_check.sh` (the app's login path and two sessions, which pgTAP cannot reach). It is a week-4 migration, so its timestamp is later than those of the week 2 and week 3 migrations (D-86): a release without this file must leave out every later-timestamped migration, and it cannot be added after a later-timestamped migration has been deployed.

- `20270111100000_role_gate_state.sql` (P-F01.4 #66; CONTRACTS.md section 15): `porta_private.gate_state`, no `service_role` EXECUTE on the four client RPCs or by default on new `public` functions, and `require_approved_member()` refuses a membership without a role. Its test is `97_role_matrix_contract_test.sql`. It is a week-4 migration. Its SQL does not use `20270111090000`, but its matrix rows and tests do; a release that includes it and leaves out `20270111090000` cannot add that one later, because the older timestamp stops the deploy plan.

- `20270112090000_p_f02_permission_lifecycle.sql` (P-F02.3 #60; CONTRACTS.md section 16.5): the client RPCs `public.suspend_permission(uuid)`, `public.resume_permission(uuid)` and `public.cancel_permission(uuid)`, with their helpers in `porta_private`. No table, column or trigger. It uses `permission_status()` and `permission_view()` of `20261229090000`. Its tests are `42_permission_lifecycle_test.sql` and `supabase/tests/concurrency/permission_lifecycle_concurrency.sh`. It is a week-4 migration.

- `20270118090000_ai_provider_pause.sql` (P-F06.3 #70; CONTRACTS.md section 11.5): the provider switch-off. When the provider's daily quota is used up, `ai_draft_authorize()` raises `AI_DISABLED` until it resets; the `ai-draft` function reports that through the client RPC `public.ai_note_provider_exhausted()`. Its test is `98_ai_provider_pause_test.sql`. It ships in the same release as, or a later one than, `20270111090000` and `20270111100000`: its timestamp is later than both, so a release that carries it carries them too.

- `20270125090000_p_f05_notification_switch.sql` (P-F05.4 #71; CONTRACTS.md section 18.6): the client RPCs `public.get_entry_notifications()` and `public.set_entry_notifications(boolean)`, the app's only access to `profiles.notifications_enabled`. No table, column or trigger. Its test is `46_notification_switch_test.sql`. P-F05.4 is a reserve feature without a submission week, so its timestamp is later than every merged migration.

- `20270125100000_p_f05_push_devices.sql` (P-F05.3 #65; CONTRACTS.md section 18.7): the only access to `public.device_tokens`. The client RPCs `public.register_device(text, text)` and `public.unregister_device(text)`, and the first two functions for `service_role` only, `public.entry_push_targets(uuid)` and `public.drop_device(text)`, which `supabase/functions/_shared/entry_push.ts` calls. No table, column or trigger. Its test is `47_push_devices_test.sql`. It is due in week 5, but its timestamp follows `20270125090000`, which is already merged, so a release that carries it carries that one too.

- `20270125110000_p_f05_permission_notify_switch.sql` (P-F05.4 #71; CONTRACTS.md section 18.8): the client RPC `public.set_notify_on_entry(uuid, boolean)`, the only way to change `permissions.notify_on_entry` after the permission is created. No table, column or trigger. It uses `permission_view()` of `20261229090000`. Its test is `48_permission_notify_switch_test.sql`. The app part and this migration belong to the same release, and the migration is deployed before the app reaches users. A release that leaves it out sets `PermissionFeatureSet.oneTimeOnly.entryNotification` to false and leaves out the call in `SupabasePermissionRepository`. It is not deployed before `20270125100000`, because the older timestamp would then stop the deploy plan.

- `20270125120000_p_f05_push_sessions.sql` (P-F05.3 #65; CONTRACTS.md section 18.7): adds `device_tokens.session_id` and replaces the bodies of `register_device()` and `entry_push_targets()` of `20270125100000`, so that a phone left without a sign-out stops getting pushes. Same signatures and grants. Its test is `47_push_devices_test.sql`. Every release that enables push needs it (release condition RC2, #65).

**A selective release that leaves out `20270111100000`** (CONTRACTS.md section 15.2): do not carry `97_`, `test/fixtures/role_matrix.json` or `role_matrix_contract_test.dart`. On the release branch, add every client RPC that the release adds to the `authenticated` allow-lists of `20_` and `22_`, in the cherry-pick that brings the RPC or in a commit listed under Backports. Keep only the released rows of `91_`, `error_codes.json`, `enums.json` and `dart_registry_contract_test.dart` (step 3 there). The release that later carries `20270111100000` takes `develop`'s version of these tests and fixtures, without the rows of any migration it still leaves out.

**Rules for every new function.** Do not rely on default privileges: revoke `execute` from `public`, `anon`, `authenticated` and `service_role` explicitly. The default `service_role` grant on a new function in `public` is removed only from `20270111100000` on, so a function that an earlier-dated migration creates still gets it. Then add an explicit `grant execute` to the role that calls it (`authenticated` for client RPCs, `service_role` for server-only RPCs) and nothing for `public` or `anon` unless a contract names it; a function in `porta_private` gets no grant at all and is called only from definer functions; `SECURITY DEFINER` functions pin `set search_path = ''`. A new function also adds its row to the role matrix (`test/fixtures/role_matrix.json` and `97_role_matrix_contract_test.sql`, CONTRACTS.md section 15) and its caller-state rows. A trigger default that calls a function (for example `porta_now()`) needs EXECUTE for the role that inserts, so a direct `service_role` insert that omits `created_at` fails until a grant exists. Extensions that `postgres` installs later get no PUBLIC EXECUTE either; check their grants.

The rest of the schema is not written yet.

- **Naming:** `<UTC timestamp YYYYMMDDHHMMSS>_<snake_case_description>.sql`, created with
  `supabase migration new <description>` so the CLI generates the timestamp.
- **Order (D-86):** the due week's migrations merge first; before merging a later week's migration, give it a timestamp later than every due one ([operating model §5.2](../../docs/team/ORCA_OPERATING_MODEL.md#52-release--main)).
- **Ownership (D-57):** the feature owner writes their feature's migrations (Daniel: P-F02, P-F04;
  Avishag: P-F03, P-F05). Lior's team writes the shared schema (`profiles`, `communities`,
  `community_members`) once the schema proposal (LIO-85) is reviewed. AI agents never write P-F02 to
  P-F05 migrations.
- **Apply:** locally only, with `supabase db reset` (applies every migration, then `seed.sql`).
  Nothing is applied to the remote project from an agent or contributor machine.
- **Never edit a migration that has been merged.** Add a new one.
- Every table needs row-level security enabled in the same migration that creates it, and a pgTAP test
  in `supabase/tests/database/`.

See `../README.md` for the full guide.
