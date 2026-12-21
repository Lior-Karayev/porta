# Work Log — Contributor C (Lior Karayev)

Name: **Lior Karayev**. GitHub: `Lior-Karayev` (confirmed). AI: Omnigent, coordinating Claude Code, Codex and Antigravity.

One entry per significant task, newest first. Keep entries short; link to PRs instead of copying content. Do not paste whole conversations. For delegated work, name the implementing agent and the reviewing agent.

## Entry template

```markdown
### YYYY-MM-DD · <task title>

| Field | Value |
|---|---|
| Sprint | Sprint N |
| Human contributor | Lior Karayev (C) |
| AI agent used | Omnigent → implementing: … · reviewing: … |
| GitHub Issue | #… |
| Work completed | … |
| Decisions | D-xx (or "none") |
| Problems encountered | … |
| Tests performed | … |
| Commits / PR | <PR link> |
```

## Entries

### 2026-12-22 · P-F01.2 slice 2: password recovery (W2, #83)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #83 |
| Work completed | Four recovery methods on `AuthRepository` (K1, additive): `requestPasswordReset` (neutral for unknown addresses and mailer refusals), `openRecoveryLink`, `completePasswordReset`, `cancelPasswordReset`; the adapter keeps the recovery session out of the signed-in state (no saved record, a restart ends it, a restore does not end it while the form is open, a link never replaces a running session); `mapRecoveryError` and the two client codes `auth-recovery-link-expired` and `auth-rate-limited`; S-01 sub-states (request, neutral confirmation, new-password form, link error) run by `PasswordRecoveryController`; the custom-scheme deep link `il.ac.kinneret.porta://recovery-callback/` with the Android intent filter and `app_links`; the SDK's own deep-link handling is off. CONTRACTS §8.4 |
| Decisions | none (D-81 applies: recovery is demonstrated on the local stack with the mail inbox, on hosted only for organisation-member addresses) |
| Problems encountered | The SDK reports an expired link with the error code in `statusCode` and the error in `code`, so the link step treats every Auth answer as the link error. A restore running at cold start could revoke the recovery session of a link that arrived meanwhile; `_revoke` now skips when a recovery session is held (test with a mutation check) |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop (893 passed, 21 skipped); local full stack with the mail inbox, `supabase_recovery_test.dart` and `supabase_auth_test.dart` all passed (6 and 9 cases); see the PR for CI |
| Commits / PR | branch `feature/83-password-recovery` (PR "Closes #83") |

### 2026-12-21 · QA fixes for the auth adapter (W1, #140)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · QA: `porta-project-director` |
| GitHub Issue | #140 (post-merge QA of #136) |
| Work completed | `classifySessionError` rejects only 401/403, session codes and PGRST301..303 (a 429, 408, other 4xx and PGRST300 keep the user signed in); the restore ends a session locally at once and runs hooks and revocation in the background, so only the 3 s check can block the first frame; `AuthSession.isVerified` and an admin guard that needs it; a retry timer revalidates an offline start; a profile row of another user is rejected; hooks run only while a session exists and the CONTRACTS note says a hook must not call `AuthRepository`; own revocation is no longer taken for a server-side sign-out; name length counted in code points (emoji vectors); an offline-restart widget test; CONTRACTS §8, PRD NFR-03 and AC-14.41 wording |
| Decisions | none |
| Problems encountered | `SessionController` ignored a change from unverified to verified when user and time were equal; it now compares `isVerified` too |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop (752 passed, 15 skipped); see the PR for CI |
| Commits / PR | branch `feature/140-qa136-session` (PR "Closes #140") |

### 2026-12-21 · INF: rate-limiting infrastructure (W1, #108)

### 2026-12-22 · Dart side of the error and enum registry (W1, #77)

### 2026-12-21 · INF: PUBLIC holds no EXECUTE on application functions, proof by pgTAP (#123)

| Field | Value |
|---|---|
| Sprint | W1 (weekly package, 20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #108 (parent #42); this PR is "Refs #108" until the E-08 summary shape is agreed |
| Work completed | CONTRACTS.md section 9 and row K15 (model, scopes, helper signatures, trusted client-IP rule of D-68, codes `rate-limited` and `rate-limit-invalid`, proposed E-08 summary shape); migration `20261221051500_rate_limiting_infrastructure.sql` (`porta_private.rate_limit_buckets` and the helpers `rate_limit_window_start`, `_used`, `_hit`, `_check`, `_require`, `_purge`, `_ip_subject`); pgTAP `92_rate_limiting_test.sql`; the two codes in `error_codes.json` and `91_` |
| Decisions | none new. Proposed to Lior/Avishag (pending, not decisions): the E-08 summary keys (CONTRACTS.md 9.6); P-F01.3 `join_community` returns a wrong join code as a result row because a count is rolled back by a later raise |
| Problems encountered | The trusted IP header is not known until the O-1 probe (D-68), so the contract names none; the digest is made in the Edge Function. `generate_series` with a lateral call to a volatile function is materialised by the planner and calls it once, so the pgTAP loops call the helper from PL/pgSQL. A stable helper called from one statement does not see that statement's own writes, so the loop turns are separate statements |
| Tests performed | `supabase db reset` + `supabase test db` locally (8 files, 338 tests, PASS); `flutter test test/contracts/error_registry_contract_test.dart` (11 passed); CI at the PR head (see the PR) |
| Commits / PR | PR into `develop` (link in the PR itself) |

| GitHub Issue | #123 (closed by this PR) |
| Work completed | Checked the expected resolution against `develop`: the baseline (#75, section 0b) already sets a global default privilege for role postgres that revokes EXECUTE on functions from PUBLIC (every schema, present and future), and every existing function revokes EXECUTE explicitly, so no migration is needed. Added pgTAP `22_default_execute_baseline_test.sql` (13 assertions): the default ACL row, a fresh login role with no grants (the `porta_plan` case) can execute no function, a function in a new schema is private, a catch-all over every postgres-owned function outside extensions, and `authenticated` keeps exactly the three read RPCs |
| Decisions | none |
| Problems encountered | The issue text names `alter default privileges ... in schema public revoke execute ... from public`; a schema-scoped entry is added on top of the global one and cannot remove the PUBLIC default, so the global statement already in the baseline is the effective form and was kept |
| Tests performed | `supabase db reset` + `supabase test db` locally (8 files, 275 tests, PASS); CI at the PR head (see the PR) |
| Commits / PR | PR into `develop`, "Closes #123"; no migration, no destructive operation |

### 2026-12-21 · QA fixes for the connectivity guards (W1, #135)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · SQL side: `porta-supabase-engineer` |
| GitHub Issue | #77 (feature #55) |
| Work completed | `test/contracts/dart_registry_contract_test.dart`: the Dart enums (`UserRole`, `MembershipStatus`), the client failure classes, `SessionWire` (every fixture value maps and round-trips; unknown or wrongly cased values throw) and `mapAuthError` (every code it can produce is registered; an unknown answer is `auth-unavailable`) are checked against `test/fixtures/error_codes.json` and `enums.json`; CONTRACTS.md §7 and §8.2 wording |
| Decisions | none |
| Problems encountered | none: the mapper (#82) and the registry (#134) were both on `develop` before this PR |
| Tests performed | `dart format`, `flutter analyze`, targeted `flutter test test/contracts`; full suite in CI |
| Commits / PR | branch `feature/77-dart-contract-test` (PR "Closes #77") |

| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · QA: `porta-project-director` |
| GitHub Issue | #135 (post-merge QA of #133) |
| Work completed | Key guard is an allowlist (publishable format or anon JWT); production refuses loopback hosts over `https` too; the health probe follows no redirect; the composition root re-validates an injected `AppConfig` against the flavor; `INTERNET` permission added to the main Android manifest (the release manifest had none); the secret scan fails closed (a failing `git log` throws, a shallow clone skips the history test with a printed reason); more refusal tests; CONTRACTS.md §6 wording |
| Decisions | none |
| Problems encountered | The CI checkout is shallow (`fetch-depth: 1`), so the history scan cannot see history in CI until the workflow change in #116 (Lior's, reserved) |
| Tests performed | `dart format`, `flutter analyze`, targeted `flutter test` on the desktop; full suite in CI |
| Commits / PR | branch `feature/135-qa133-guards` (PR "Closes #135") |

### 2026-12-22 · Supabase auth adapter: sign-up, sign-in, sign-out, session restore (W1, #82)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · reviewing: `porta-project-director` (post-merge QA, D-79) |
| GitHub Issue | #82 (feature #54, PRD P-F01.2 slice 1) |
| Work completed | `SupabaseAuthRepository` behind `AuthRepository` over a thin `AuthPort`; sign-up with the Dart-trimmed `full_name`, sign-in, sign-out, restore with the server re-read, the 30-day rule on the injected clock, the display copy for offline starts (a network error never signs out); K11 Auth error mapping and the C9 enum mapper; the `none` landing state; the router guard now needs role ADMIN **and** status APPROVED for `/admin`; `PreSignOutHooks` in the composition root (P-F05.3 registers the token removal); `UnavailableAuthRepository` removed; CONTRACTS.md §8, K1 and K11 |
| Decisions | none (PRD decisions Q-F012-3, -5, -6, -8 implemented) |
| Problems encountered | `supabase_flutter` uses PKCE by default, which needs an async storage even in a plain `SupabaseClient` (the integration test supplies one). `get_my_session()` is an array of at most one row, so zero rows is handled as signed out. A first start with an expired access token and no network needs the display copy, because the SDK cannot refresh |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop; integration test against the local stack with the seed (`test/integration/supabase_auth_test.dart`); see the PR for exact numbers and CI |
| Commits / PR | branch `feature/82-supabase-auth-adapter` (PR linked from #82) |

### 2026-12-21 · INF error-code and enum registry, SQL side (#77)

| Field | Value |
|---|---|
| Sprint | W1 (weekly package, 20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #77 (parent #55); this PR is "Refs #77", the Dart mapper follows with #82 ("Closes #77") |
| Work completed | CONTRACTS.md section 7 (K11 failure-code style, HTTP surface, code table, reserved namespaces for P-F02..P-F05; K9 enum casing; C9 and C18 resolved); `test/fixtures/error_codes.json` and `enums.json`; pgTAP `91_error_enum_registry_contract_test.sql`; Dart `error_registry_contract_test.dart` (fixture shape, SQL/fixture sync, codes already in the app) |
| Decisions | none new. The style already in the baseline (hyphenated lower case, `P0001`) is the registry style; no rename |
| Problems encountered | The pgTAP container cannot read the repository fixtures, so the values are repeated in the SQL test and a Dart test guards the copy (same pattern as the D-64 vectors) |
| Tests performed | `supabase db reset` + `supabase test db` locally (7 files, 262 tests, PASS, after merging develop); `flutter test test/contracts/error_registry_contract_test.dart` (11 tests); CI at the PR head (see the PR) |
| Commits / PR | PR into `develop` linking #77 |

### 2026-12-21 · Supabase connectivity in the app (W1, #107)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · reviewing: `porta-project-director` |
| GitHub Issue | #107 (feature #55) |
| Work completed | `supabase_flutter` created once in the composition root from the D-69 names; production start-up guard (https only) with the development-only loopback `http` exception; Auth health connectivity check and the S-12 line "Server: connected · <community>"; D-69 secret scan with the history allowlist; CONTRACTS.md §6 (K10, K9) |
| Decisions | none |
| Problems encountered | Sign-in is P-F01.2 (#82): with the Supabase backend a stand-in `UnavailableAuthRepository` keeps the app honest until then |
| Tests performed | `dart format`, `flutter analyze`, targeted and full `flutter test` on the desktop; see the PR for the exact results and CI |
| Commits / PR | branch `feature/107-supabase-connectivity` (PR linked from #107) |

### 2026-12-21 · Seed script with fixed UUIDs (W1, #76)

| Field | Value |
|---|---|
| Sprint | W1 (weekly package, 20-26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #76 (parent #55) |
| Work completed | Idempotent `supabase/seed.sql`: demo community, three gates (one closed), four demo accounts (approved resident, administrator, pending member, no membership) in `auth.users` with email identities so the sign-up trigger writes `profiles`; fixed ids and demo logins documented in `supabase/README.md` and `CONTRACTS.md` section 5.8; recovery redirect added to `config.toml` `additional_redirect_urls`; pgTAP `30_seed_demo_test.sql` |
| Decisions | none; ids, accounts, password and redirect agreed with porta-feature-engineer through Orca |
| Problems encountered | `supabase test db` mounts only `supabase/tests`, so a pgTAP file cannot re-run the seed; idempotency is checked by a manual double run instead. Test 21 counted every profile and had to filter by its fixture ids |
| Tests performed | Local `supabase db reset` + `supabase test db` (all green, 19 new assertions); seed run twice more by hand with unchanged counts and row hashes; password sign-in and `get_my_session()` for all four accounts on the local Auth stack; CI `Supabase pgTAP` at the PR head (see the PR) |
| Commits / PR | PR into `develop` linking #76 |

### 2026-12-21 · Integration-first merge policy (D-79) and the shared task workflow (D-80)

| Field | Value |
|---|---|
| Sprint | Delivery W1 (`docs/sprints/DELIVERY_PLAN_2027.md`) |
| Human contributor | Lior Karayev (C) |
| AI agent used | Orca desktop Project Director, implementing worker: Claude Code (Opus 5.5) · review: pending; reserved governance content, reviewed and merged by Lior himself |
| GitHub Issue | — (Lior's decisions of 21 Dec 2026) |
| Work completed | D-79: ordinary PRs merge into `develop` on green required checks; review moved to post-merge QA and the release review; `develop-review` retired. D-80: repository skill `porta-task-workflow`, `AGENTS.md` §4.6, `docs/team/CONTRIBUTOR_SETUP.md`; `porta-dev-session` and `porta-implement-issue` point to it |
| Decisions | D-79, D-80 (Proposed until Lior merges) |
| Problems encountered | Open PRs #118, #120, #121 also edit `DECISION_LOG.md`, `AGENTS.md`, the operating model and the skills (overlaps listed in the PR body) |
| Tests performed | Live rulesets and Project field ids verified read-only; the skill's list and blocker queries run in bash and Windows PowerShell 5.1. No code changed |
| Commits / PR | Branch `docs/integration-first-and-task-workflow` → PR to `develop` |

### 2026-12-21 · INF baseline migration: shared tables, RLS deny-by-default and membership helpers (#75)

| Field | Value |
|---|---|
| Sprint | W1 (weekly package, 20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director (two independent reviews) |
| GitHub Issue | #75 (parent #55) |
| Work completed | Migration `20261221034247_baseline_shared_schema.sql`: default-privilege baseline (#123 direction), `porta_now()`, `normalise_request_key()`, `profiles` (+ sign-up trigger), `communities` (+ time-zone trigger), `gates`, `community_members`, the active-community composite foreign key, `current_member()`, `require_approved_member()`, `require_admin()`, `get_my_session()`, `get_community_context()`, `list_active_gates()`. pgTAP files 20 and 21. Contract rows K2, K8, K9, K11 and K13 proposed in CONTRACTS.md |
| Decisions | D-67 (SB-16..SB-20) and D-71 applied; no new decision. C7 decided by the PD after the first review: the server copies the app rule, 1 to 80 characters after trim. Open and not decided here: SB-23 (reinstatement) |
| Problems encountered | The membership transition trigger and the four membership RPCs are left to the join/decide task because SB-23 is open and nothing can write `community_members` yet |
| Tests performed | `supabase db start` + `supabase test db` locally (all files green); CI `Supabase pgTAP` at the PR head (see the PR) |
| Commits / PR | PR into `develop` linking #75 |

### 2026-12-21 · Feature PRDs INF.1 and P-F01.2 (W1, #81, #80)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · reviewing: `porta-project-director` |
| GitHub Issue | #81, #80 (features #55, #54) |
| Work completed | 15-section Feature PRDs `INF.1-backend-integration.md` (PR #125) and `P-F01.2-supabase-authentication.md` (PR #126), each with its new-versus-submitted statement, acceptance criteria and open questions for Lior |
| Decisions | none (open questions Q-INF1-1..3, Q-F012-1..6 for Lior) |
| Problems encountered | The independent review of PR #125 and #126 asked for changes in one round (loopback `http` for development, no anonymous health RPC, recovery versus D-71 SB-04, offline restore); both PRDs were revised |
| Tests performed | Docs only: headings checked against `FEATURE_PRD_TEMPLATE.md` |
| Commits / PR | PR #125, PR #126 |

### 2026-12-17 · Record Lior's decisions before Supabase setup (LIO-78 follow-ups)

| Field | Value |
|---|---|
| Sprint | Sprint 2 |
| Human contributor | Lior Karayev (C) |
| AI agent used | Paperclip agents, Lior Co. Implementing and this task (LIO-86): Product Manager agent · technical input: CTO agent (PR #28, PR #31) |
| GitHub Issue | #23 (rows answered here); Paperclip LIO-86 |
| Work completed | Presented the decisions to Lior one card at a time, recorded his answers in `DECISION_LOG.md` as D-61 to D-71, registered the question IDs Q-23 to Q-33 (next free Q-34) and widened the ID check to `docs/features/`. No PRD file of Daniel or Avishag is edited. |
| Decisions | D-61 to D-71 (D-64 Confirmed by Lior on 17 Dec 2026, D-70 Proposed) |
| Problems encountered | Q-23 is already resolved by D-59 (PR #29); Lior settled the key names as those of D-60 (D-69). Lior confirmed Q-25 as D-64 on 17 Dec 2026 (Daniel's and Avishag's acknowledgement requested, not blocking). The CTO and QA review findings on 71aacc9 are fixed in the PR. |
| Tests performed | ID check run against `origin/main` and every open PR head; Markdown tables checked for column count. No code changed. |
| Commits / PR | PR from `LIO-86-decisions-lior-must-record-before-supabase-setup-cross-prd-alignment-lio-78-follow-ups` to `main` (docs only): https://github.com/Lior-Karayev/porta/pull/35 |

### 2026-12-17 · Supabase setup brief: follow-up database-review fixes (LIO-165)

| Field | Value |
|---|---|
| Sprint | Sprint 2 |
| Human contributor | Lior Karayev (C) |
| AI agent used | Paperclip CTO agent (Claude Code) → implementing: CTO · reviewing: QA Lead, Database & Supabase Engineer (advisory); Lior merges (High) |
| GitHub Issue | #23 (Supabase rows) |
| Work completed | `SUPABASE_SETUP_DECISIONS.md` §5: table catch-all over `pg_class` with `has_table_privilege` / `has_any_column_privilege` (catches `PUBLIC` and column grants; Medium finding of LIO-149); membership-gate catch-all by function OID; server-only RPCs named as outside it; QA N-1/N-2 wording |
| Decisions | None. Everything stays `Proposed` |
| Problems encountered | `information_schema.role_table_grants` lists neither grants to `PUBLIC` nor column grants, so it cannot be the guarantee |
| Tests performed | Docs only: `git diff --check`; consistency greps (in the PR comment) |
| Commits / PR | PR #28 |

### 2026-12-17 · Supabase setup brief: admin-column caller role, null-safe `search_path` catch-all (LIO-175)

| Field | Value |
|---|---|
| Sprint | Sprint 2 |
| Human contributor | Lior Karayev (C) |
| AI agent used | Paperclip CTO agent (Claude Code) → implementing: CTO · reviewing: QA Lead; Lior merges (High) |
| GitHub Issue | #23 (Supabase rows) |
| Work completed | `SUPABASE_SETUP_DECISIONS.md` §5: the `PENDING`, `REJECTED` and `REMOVED` callers of the `require_admin()` family have `role = 'ADMIN'` (database re-check, LIO-174); the `search_path` catch-all is specified null-safe, and §5 and §8 state what PR #38's current version enforces; §11 traceability rows |
| Decisions | None |
| Problems encountered | None |
| Tests performed | Docs only: `git diff --check`; CI |
| Commits / PR | PR #28 |

### 2026-12-17 · Supabase setup brief: Lior's answers, regression-test criterion, PR #38 alignment (LIO-146)

| Field | Value |
|---|---|
| Sprint | Sprint 2 |
| Human contributor | Lior Karayev (C) |
| AI agent used | Paperclip CTO agent (Claude Code) → implementing: CTO · reviewing: QA Lead, Database & Supabase Engineer; Lior merges (High) |
| GitHub Issue | #23 (Supabase rows) |
| Work completed | `SUPABASE_SETUP_DECISIONS.md`: §1 "Lior's answer" column (D-60, D-62..D-71 in PR #35; SB-11 from LIO-145; SB-13 replaced by D-70); membership regression tests as a baseline acceptance criterion (§5); SB-11 decided and aligned with PR #38's earliest migration (§8, §10); shared tables without client privileges (D-67) |
| Decisions | None made here; Lior's answers are cited, not recorded (PR #35 records them) |
| Problems encountered | `supabase db push` refuses an older local migration without `--include-all`: the helper migration must be in the first push |
| Tests performed | Docs only: `git diff --check`; consistency greps (in the PR comment) |
| Commits / PR | PR #28 |

### 2026-12-17 · Supabase setup brief: database-review fixes and D-60 names (LIO-146)

| Field | Value |
|---|---|
| Sprint | Sprint 2 |
| Human contributor | Lior Karayev (C) |
| AI agent used | Paperclip CTO agent (Claude Code) → implementing: CTO · reviewing: QA Lead, Database & Supabase Engineer (advisory); Lior merges (High) |
| GitHub Issue | #23 (Supabase rows) |
| Work completed | `SUPABASE_SETUP_DECISIONS.md`: one membership-helper contract (non-raising `current_member()`, raising `require_approved_member()` / `require_admin()`) shared with PR #31 (finding A, High); sequences and a table/sequence catch-all in the privilege baseline (B); token-test byte counts (C); SB-11 options side by side (D); D-60 names in SB-05, SB-06, §4, §10 |
| Decisions | None. Everything stays `Proposed`; SB-11 now recommends the shared baseline (option 2), Lior decides |
| Problems encountered | The two documents had drifted on `current_member()`; fixed in both PRs in the same revision |
| Tests performed | Docs only: `git diff --check`; base64 lengths for 31/57/58 bytes recomputed with Python; consistency greps (in the PR comment) |
| Commits / PR | PR #28 |

### 2026-12-16 · Supabase setup: technical decision brief (LIO-85, LIO-78 follow-ups)

| Field | Value |
|---|---|
| Sprint | Sprint 2 |
| Human contributor | Lior Karayev (C) |
| AI agent used | Paperclip CTO agent (Claude Code) → implementing: CTO · reviewing: QA Lead; Lior merges (High) |
| GitHub Issue | #23 (Supabase rows) |
| Work completed | `docs/architecture/SUPABASE_SETUP_DECISIONS.md`: SB-01…SB-15 with options and a recommendation each; free-plan figures re-checked on Supabase's pages with URLs (C1); open setup checks O-1…O-8 (C2); app-side swap (C3); privilege model with pgTAP assertions (C4); invitation link at rest (B2/C5); request keys and replay (A4/A5/C7); token helper with the Q-25 vector (B5); local-only boundary test spec (B3); first backend PR and secrets list. `BACKEND_OPTIONS_Q09.md` points to it |
| Decisions | None. Everything is `Proposed` for Lior |
| Problems encountered | Supabase documents no trusted client-IP header for Edge Functions, and the built-in Auth mailer sends only to organisation members: both are setup checks (O-1, O-5). Legacy `anon`/`service_role` keys are deprecated in early 2027 (SB-05) |
| Tests performed | Docs only: `git diff --check`; Q-25 vector recomputed with Python; consistency greps (in the PR) |
| Commits / PR | see the LIO-85 PR |

### 2026-12-16 · Repo-side Supabase scaffolding (LIO-107)

| Field | Value |
|---|---|
| Sprint | Sprint 01 (shared infrastructure) |
| Human contributor | Lior Karayev (C) |
| AI agent used | Paperclip DevOps Engineer (Claude Code) → implementing · reviewing: CTO, QA Lead |
| GitHub Issue | none (Paperclip LIO-107) |
| Work completed | `supabase/` CLI layout (`config.toml`, empty `migrations/`, one pgTAP smoke test, empty `seed.sql`, README), config name lists (`config/local.example.json`, `config/SERVER_SECRETS.md`), `.gitignore` extended. No shared tables, no CI change, no remote change |
| Decisions | none (D-57 applied; D-42 tier to be confirmed by the CTO) |
| Problems encountered | Supabase CLI not installed on the build host, so the local stack could not be started |
| Tests performed | Ignore rules checked with `git check-ignore`; diff scanned for keys, secrets, project refs. `supabase start` and `supabase test db`: not run (see PR) |
| Commits / PR | See the LIO-107 PR |

### 2026-12-14 · Sprint 01 QA: final verification on `main`, test report T1, submission package

| Field | Value |
|---|---|
| Sprint | Sprint 01 (academic submission, 13–15 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | Paperclip agents, Lior Co. Implementing (PRs #5–#13): the Frontend, Backend and PM agents named in each PR description · technical review: CTO agent (LIO-37, LIO-38, LIO-55) · functional review and this task (LIO-12): QA Lead agent |
| GitHub Issue | — (Paperclip tasks LIO-12, LIO-39, LIO-40, LIO-56) |
| Work completed | Ran format, analyze, 309 tests, web build, Android debug build and the secret scan on `main` at `90d42d6`. Launched the web demo in Chrome (en, he) with Google static hosts blocked: no network request. Checked every P-F01 and P-F06 slice criterion and recorded the result in T1. Wrote the Sprint 01 report, the carryover entries CO-01-1..4 and the submission checklist with the demo script and known limitations |
| Decisions | None. Carryover decisions are recorded as *Proposed* |
| Problems encountered | No CI run exists for the merge commit on `main` (CI runs on PRs and `s01/**` only); the PR #13 run was cited and the diff to `main` shown to be docs and CI only. No emulator or device, so the debug APK was built, not launched. Three criteria are covered by tests that do not carry their own ID (AC-13.4, AC-13.5, AC-14.21) |
| Tests performed | See T1 in `docs/testing/TEST_REPORTS.md` |
| Commits / PR | PR from `s01/qa-submission` to `main` (docs only, link in the PR) |

### 2026-12-14 · Baseline docs: CP1 transition, feature-based ownership, 15-section Feature PRD template

| Field | Value |
|---|---|
| Sprint | Sprint 2 |
| Human contributor | Lior Karayev (C), who made the decisions (in Paperclip, LIO-2) |
| AI agent used | Paperclip Full-Stack Developer (Claude Code, Opus 5.5), implementing. Review: light (documentation change; consistency checks by the implementing agent) |
| GitHub Issue | — (Paperclip LIO-14) |
| Work completed | Feature PRD template rewritten to the Master PRD's 15 sections (D-41). Feature ownership recorded in CONTRIBUTORS, WORKFLOW, AGENTS §2 and the sprint plan's owners from Sprint 2 (D-39). README and CP0 checklist moved to CP1 (D-40). Q-18 opened for the P-F02–P-F05 split |
| Decisions | D-39, D-40, D-41 Proposed (confirmed when Lior merges); Q-18 Open |
| Problems encountered | Daniel and Avishag have not yet acknowledged the new model; recorded as pending |
| Tests performed | Repository-wide search for layer-based and CP0-current wording; template headings checked against the Master PRD's 15 sections |
| Commits / PR | https://github.com/Lior-Karayev/porta/pull/3 |

### 2026-11-26 · PR #2: GitHub identities and the zero-cost policy (PRD v2.2)

| Field | Value |
|---|---|
| Sprint | CP0 |
| Human contributor | Lior Karayev (C) |
| AI agent used | Omnigent (Claude Code, Opus 5.5), implementing. No delegated review (documentation change; scripted consistency checks) |
| Work completed | GitHub accounts recorded (Q-01 resolved, D-24). $0 budget recorded (D-38) in `AGENTS.md`, WORKFLOW §9, the Feature PRD template, the PRD (§7.5, §11.3–11.5, §14, §15, NFR-21, FR-42) and the sprint plan. Paid fallbacks removed (Firebase Blaze, a paid AI plan, Apple account, domain). Free AI API shortlist researched (Mistral, Groq, Gemini, Cloudflare) |
| Decisions | D-38 Confirmed; D-24 and D-32 updated; D-12 and D-18 superseded |
| Problems encountered | Some free-tier facts (Groq retention, card requirement, Mistral structured output) could not be confirmed from official pages and are marked "to check" |
| Tests performed | PDF rebuilt (59 pages), no Mermaid errors, no overflow; repository-wide search for paid-allowing wording; Q-01, D-32 and Q-04 checked across documents |
| Commits / PR | https://github.com/Lior-Karayev/porta/pull/2 |

### 2026-11-26 · PR #2 completion: team decisions, research, PRD v2.1

| Field | Value |
|---|---|
| Sprint | CP0 (before Sprint 1) |
| Human contributor | Lior Karayev (C), who supplied the team decisions |
| AI agent used | Omnigent (Claude Code, Opus 5.5). Implementing: Claude Code. No delegated review (documentation change, proportional review: consistency checks by the implementing agent) |
| GitHub Issue | — (PR #2) |
| Work completed | Names and roles confirmed throughout (D-24). D-30, D-31 and D-32 recorded as approved by Lior; D-29 left Proposed. iOS limitation documented (D-36). Official documentation checked for Flutter platform minimums (D-37), Section 5 products, Firebase versus Supabase (D-34), guest-page hosting (D-35) and deep-link fragment handling (NFR-05). Sprint 1 task estimates, capacity, critical path and fallback added. Usability test plan written. Q-table reworked, with partly answered questions keeping only the open parts. Appendix B corrected. PDF v2.1 rebuilt |
| Decisions | D-24, D-30, D-31, D-32 Confirmed (Lior, 26 Nov); D-36 Confirmed (fact); D-34, D-35, D-37 Proposed; D-29 still Proposed |
| Problems encountered | The GitHub account mapping for Daniel and Avishag can't be verified from the repository, so it is left pending. No hands-on product tests were possible. Several official pages were read through web search summaries, not as full pages |
| Tests performed | PDF rebuilt (57 pages): all 15 sections and both appendices extracted, no Mermaid errors, no text beyond the right margin, changed tables inspected visually; Sprint 1 estimate totals recomputed by script; cross-document grep for names, statuses and stale dates |
| Commits / PR | https://github.com/Lior-Karayev/porta/pull/2 |

### 2026-11-25 · CP0 revision: scope reduction to six features, agent policy, sprint plan, PRD v2.0

| Field | Value |
|---|---|
| Sprint | CP0 (before Sprint 1) |
| Human contributor | Contributor C (Lior), as directed in the CP0 restructuring assignment |
| AI agent used | Omnigent (Claude Code, Opus 5.5) → implementing: Claude Code · reviewing: Codex (technical/consistency), Antigravity (UX), Claude Code subagent (policy/security) |
| GitHub Issue | None (CP0 documentation task) |
| Work completed | `AGENTS.md`, `CLAUDE.md`; team docs (contributors, workflow, GitHub protection); templates (Feature PRD, sprint report, carryover, work logs); review, test and Code Concepts logs; sprint plan; decision log moved to `docs/decisions/` and extended (D-22–D-33); Master PRD revised to v2.0 (six feature groups P-F01–P-F06, new milestones, sprint plan, traceability) and PDF rebuilt; CP0 checklist updated |
| Decisions | D-22–D-33 recorded. The ones given in the assignment are *Confirmed*; agent recommendations are *Proposed* |
| Reviews | 40 findings (3 critical, 26 major, 11 minor); all critical and major fixed (`docs/reviews/CP0_REVISION_REVIEWS.md`) |
| Problems encountered | Repository default branch is `cp0/prd` and `main` has no verifiable protection (`docs/team/GITHUB_PROTECTION.md`). The separate `claude -p` CLI reported exhausted usage credits, so Claude's instruction discovery is unverified (none bought). Codex's sandbox could not start (no user namespaces) and Antigravity's headless mode refused commands, so both reviewed the files pasted into their prompts without tools, and no sandbox or permission safeguard was disabled. Mermaid label bug in Diagram 4, already present in v1.0, fixed |
| Tests performed | PDF rebuilt (55 pages) and checked: all 15 section headings extracted, no Mermaid errors, diagram pages inspected visually; instruction-discovery test for Codex and Antigravity |
| Commits / PR | Branch `cp0/scope-reduction` → PR to `main` (link in the PR itself) |

### 2026-11-21 · CP0: PRD v1.0

| Field | Value |
|---|---|
| Sprint | CP0 |
| Human contributor | Lior (recorded retrospectively from Git history) |
| AI agent used | Omnigent → implementing: Claude · reviewing: Codex (feasibility), Antigravity (UX), Claude (security) |
| GitHub Issue | — |
| Work completed | PRD v0.9 → v1.0 with 27 review findings resolved |
| Decisions | D-01–D-21 |
| Problems encountered | — |
| Tests performed | PDF build and review rounds (`docs/reviews/CP0_REVIEWS.md`) |
| Commits / PR | PR #1 (merged 21 Nov 2026) |
