# Migrations

This folder holds three migrations so far. The first must stay the earliest:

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

**Rules for every new function** (the baseline revokes the PostgreSQL and Supabase defaults, so nothing is implicit): each function needs an explicit `grant execute` to the role that calls it (`authenticated` for client RPCs, `service_role` for server-only RPCs) and nothing for `public` or `anon` unless a contract names it; a function in `porta_private` gets no grant at all and is called only from definer functions; `SECURITY DEFINER` functions pin `set search_path = ''`. A new client RPC also adds its signature to the allow-list in `20_baseline_privileges_test.sql` and its caller-state rows (SETUP_DECISIONS section 5). A trigger default that calls a function (for example `porta_now()`) needs EXECUTE for the role that inserts, so a direct `service_role` insert that omits `created_at` fails until a grant exists. Extensions that `postgres` installs later get no PUBLIC EXECUTE either; check their grants.

The rest of the schema is not written yet.

- **Naming:** `<UTC timestamp YYYYMMDDHHMMSS>_<snake_case_description>.sql`, created with
  `supabase migration new <description>` so the CLI generates the timestamp.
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
