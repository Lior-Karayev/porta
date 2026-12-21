# Test Reports

Results of sprint-end and milestone test runs. Each report states what was run, on which build, and what failed. Failing results are recorded as they are. They are never removed or rewritten later.

Test layers, owners and the central scenario are described in `docs/team/WORKFLOW.md`, Section 6. **Platform:** Android and Chrome for Android only. There is no iOS test environment (D-36), so no iOS result is ever reported unless it was really run. The usability test follows `USABILITY_TEST_PLAN.md`. Acceptance criteria live in the Master PRD (Section 9) and in the Feature PRDs.

## Report template

```markdown
### T<n> · YYYY-MM-DD · <Sprint N end / M1 / M2 / ad hoc>

| Field | Value |
|---|---|
| Build | commit … / tag … / PR #… |
| Environment | device(s), OS, browser, backend (emulator / deployed), network profile |
| Run by | contributor + agent |

| Suite / check | Result | Notes |
|---|---|---|
| `dart format --set-exit-if-changed` | pass / fail | |
| `flutter analyze` | pass / fail (n issues) | |
| Unit + widget tests | x / y passed | |
| Backend tests (validation, counters, concurrency) | x / y passed | |
| Integration tests | x / y passed | |
| E2E central scenario (WORKFLOW §6) | pass / fail | |
| Negative cases: invalid · expired · suspended · cancelled · exhausted · concurrent | … | |
| Acceptance criteria demonstrated | AC-…, AC-… | |
| NFR measurements (if scheduled) | NFR-01 p95 = … s | |

**Failures and follow-up:** … (Issue #…)
```

## Reports

### T1 · 2026-12-14 · Sprint 01 final verification on `main`

| Field | Value |
|---|---|
| Build | `main` at `90d42d6` (merge of PR #13). Merged PRs: #5, #6, #7, #8, #9, #10, #11, #12, #13. PR #4 (merge policy, docs only) was open at the time of this run and did not gate it (merged later at `ff9e5be`; code unchanged, see `SPRINT_01_SUBMISSION.md` §1) |
| Environment | Linux x86-64, Flutter 3.50.3 stable (Dart 3.14.3). Web: `flutter build web --no-web-resources-cdn` served by `python3 -m http.server` on 127.0.0.1, opened in Google Chrome (headless, 390×844 mobile viewport, driven by Playwright). Android: `flutter build apk --debug` (Android SDK 35). No physical device, no emulator, no iOS (D-36). No backend: the Sprint 01 backend is the on-device local implementation (demo only) |
| Run by | QA Lead (Paperclip agent, Lior Co.) for Contributor C (Lior). Implementing agents are named in the work log |
| Task | LIO-12 |

**Automated checks (local, on `main` `90d42d6`)**

| Suite / check | Result | Notes |
|---|---|---|
| `dart format --output=none --set-exit-if-changed .` | pass | 93 files, 0 changed |
| `flutter analyze` | pass (0 issues) | |
| `flutter test` (unit + widget) | **309 / 309 passed** | 0 failed, 0 skipped |
| `flutter build web --no-web-resources-cdn` (with and without `--dart-define=PORTA_DEMO=true`) | pass | both built (about 40 s) |
| `flutter build apk --debug` | pass | `app-debug.apk` built. It was **not installed or launched** on a device or emulator |
| Secret scan, AC-13.15 (a): `git grep -nE 'AIza[0-9A-Za-z_-]{35}'` and `git log -p -G…` on `main` | pass | no matches in tracked files or history. `bool/int/String.fromEnvironment` appear only in `lib/main.dart` (`PORTA_DEMO`) and `lib/core/config/app_config.dart` (`PORTA_DEBUG_SIGNED_IN`) |

**GitHub CI.** CI runs on pull requests to `main` and on pushes to `s01/**` branches, so the merge commit `90d42d6` itself has no CI run. The last CI run on the PR #13 head `d698f27` is run **49274527088**: `Format, analyze, test` (job 151601083343) **success**, `Android debug build` (job 151601084065) **success**. The difference between `d698f27` and `90d42d6` is documentation, `.github/workflows/flutter-ci.yml`, `.github/scripts/detect-app.sh` and `config/.gitignore` only (`git diff --stat d698f27 90d42d6` lists no file under `lib/`, `test/`, `assets/` or `web/`). Earlier green runs: #10 head `58e6362` run 49235012419, #11 head `8d513a9` run 49267308604, #9 head `45ba888` run 49233145853, #8 head `81797a2` run 49229540715.

**Live launch (web, Chrome, all `*.gstatic.com` and `*.googleapis.com` blocked; every other non-local host also aborted)**

Result: the app started and was usable in English (`en-US`) and Hebrew (`he-IL`, right to left). **0 requests were attempted to any non-local host** (0 to blocked Google hosts, 0 to others), and the browser console showed no errors. So the web demo built with `--no-web-resources-cdn` needs **no internet**. The default `flutter build web` (with the CDN) was not tested, and is documented as not working offline in the README.

| Scenario | Result |
|---|---|
| Sign-in screen with Demo Mode label, wrong password → "Email or password is incorrect." (English) | pass |
| Sign in as `resident@porta.local` → Home "My permissions" with Demo Mode label (en, he) | pass |
| Home → Describe in words → text "Plumber tomorrow 10:00-12:00 at Main gate, 3 times" → editor: guest Plumber, One-time, 15/12/2026 10:00–12:00, Main gate, 3, all ✦, banner "Drafted by the basic offline parser", no AI claim | pass |
| Hebrew text "אינסטלטור מחר 10:00-12:00 בשער Main gate, 3 פעמים" → editor with the same fields, right to left, no overflow | pass |
| Save draft → "My drafts" lists it with "Basic offline parser" and "Ready" and the snackbar "Draft saved on this device." (en, he) | pass |
| Page reload after saving → still signed in, same drafts shown (session and drafts persist) | pass |
| Sign out → sign-in screen; browser Back stays on sign-in | pass |
| Sign-up with new name, email (mixed case, trailing space) and 11-character password → lands on Home | pass |
| Signed out, direct URL `#/home`, `#/drafts`, `#/admin` → each ends at `#/sign-in` | pass |
| Signed in as resident, direct URL `#/admin` → stays at `#/home` | pass |
| Signed in as `admin@porta.local`, direct URL `#/admin` → "Community admin" placeholder screen | pass |
| Release web build **without** `PORTA_DEMO=true` → blank page and a console error, the app does not start (AC-14.17) | pass |

Screenshots: `docs/testing/screenshots/t1-web-offline-*.png`. The live launch was run by a script that clicks by pixel position, so it is a smoke test of the main flows and not a full UI test. The other acceptance criteria below are covered by the automated suite.

**Acceptance criteria**, P-F01 revision 2.2 and P-F06 §9.2. "Test" means the named automated tests pass in the 309-test run. "Live" means also seen in the live launch above.

| AC | Result | Evidence |
|---|---|---|
| AC-14.1 sign-up → signed in, S-02 | pass | `sign_up_screen_test`, `local_auth_repository_test`; Live |
| AC-14.2 wrong password / unknown email, one generic message | pass | `local_auth_repository_test`, `sign_in_screen_test`; Live (wrong password) |
| AC-14.3 duplicate email (trim, lower-case) | pass | `sign_up_screen_test`. The live sign-up used a mixed-case email only once, so duplicate handling is Test only |
| AC-14.4 short password / empty name → inline error | pass | `sign_up_screen_test` |
| AC-14.5 seeded resident signs in | pass | `local_auth_repository_test`, `sign_in_screen_test`; Live |
| AC-14.6 session survives "reopen" | pass | `session_flow_test`, `local_auth_repository_test`; Live (page reload) |
| AC-14.7 sign-out, Back does not return | pass | `settings_screen_test`; Live |
| AC-14.8 protected routes redirect to S-01 | pass | `router_test`; Live |
| AC-14.9 resident refused on admin route | pass | `router_test`, `session_flow_test`; Live |
| AC-14.10 empty fields → inline error, no sign-in call | pass | `sign_in_screen_test` |
| AC-14.11 one request per double tap | pass | `session_controller_test`, `sign_in_screen_test` |
| AC-14.12 missing or unreadable session → S-01, no crash | pass | `session_flow_test` |
| AC-14.13 sign-up carries no role/community; store keeps RESIDENT | pass | `sign_up_screen_test`, `local_auth_repository_test` |
| AC-14.14 stored role edited → re-derived; deleted user → S-01 | pass | `session_flow_test`, `local_auth_repository_test` |
| AC-14.15 salted hash only; session = user id + time | pass | `local_auth_repository_test`, `password_hasher_test` |
| AC-14.16 30-day boundary with injected clock | pass | `auth_rules_test`, `session_flow_test`, `local_auth_repository_test` |
| AC-14.17 release build without the demo flag cannot use the local backend | pass | `build_flavor_test`, `dependencies_test`; Live (release web build does not start) |
| AC-14.18 Demo Mode label (text + screen-reader label) | pass | `demo_mode_banner_test`; Live |
| AC-14.19 crafted sign-up input cannot get ADMIN or another community | pass | `local_auth_repository_test`, `sign_up_screen_test` |
| AC-14.20 fake backend swaps in with no screen change | pass | `adapter_swap_test` |
| AC-14.21 administrator reaches S-08 | pass | `router_test` ("lets an administrator open the admin page"); Live. The test name does not carry the AC id |
| AC-13.1 "Gardener every Sunday…" draft | pass | `local_rule_based_draft_service_test`, `draft_flow_test` |
| AC-13.2 remote unavailable → fallback banner N-2 | pass | `draft_flow_test`, `fallback_draft_service_test` (fake engine) |
| AC-13.3 ambiguous / out-of-range text never yields out-of-range values | pass | `draft_sanitizer_test` |
| AC-13.4 incomplete draft can be saved; out-of-range value cannot | pass | `draft_editor_controller_test`, `draft_flow_test` (the tests carry AC-13.22). Conversion part is deferred to F02 |
| AC-13.5 no remote request when no engine; banner N-1 | pass | `fallback_draft_service_test`, `guardrails_test` (the tests carry AC-13.28); Live (banner N-1, zero requests) |
| AC-13.6 "Plumber tomorrow…" example | pass | `local_rule_based_draft_service_test`, `draft_flow_test`; Live |
| AC-13.8 blank draft, no service call | pass | `draft_flow_test` |
| AC-13.9 local engine deterministic | pass | `local_rule_based_draft_service_test` |
| AC-13.10 gate of another community cleared | pass | `draft_sanitizer_test`, `local_rule_based_draft_service_test` |
| AC-13.11 empty disabled, 300 limit and counter | pass | `draft_flow_test` |
| AC-13.12 no second request while in flight | pass | `draft_flow_test` |
| AC-13.13 injection text has no effect | pass | `draft_flow_test`, `local_rule_based_draft_service_test`, `remote_answer_sanitiser_test` |
| AC-13.14 Back keeps the text; unsaved-change confirmation | pass | `draft_flow_test` |
| AC-13.15 no secret in code or history, defines only the two allowed | pass | `guardrails_test`; secret scan above |
| AC-13.16 "end in the past" flagged | pass | `draft_sanitizer_test`, `local_rule_based_draft_service_test` |
| AC-13.17 save → stored with id, owner, source, times, listed | pass | `local_draft_repository_test`; Live |
| AC-13.18 edit → one draft, newer updated time | pass | `local_draft_repository_test`, `draft_editor_controller_test`, `draft_flow_test` |
| AC-13.19 delete with confirm / cancel | pass | `local_draft_repository_test` (repository). The delete confirmation dialog was **not** exercised in the live launch |
| AC-13.20 drafts survive "reopen" | pass | `local_draft_repository_test`; Live (page reload) |
| AC-13.21 drafts are per user | pass | `local_draft_repository_test`, `draft_flow_test` (unit and widget only; not tried live with two users) |
| AC-13.22 incomplete saved with label; out-of-range blocks save | pass | `draft_editor_controller_test`, `draft_flow_test` |
| AC-13.23 F06 works with no P-F02 providers | pass | `guardrails_test`, `draft_flow_test` |
| AC-13.24 unreadable store → empty list + message | pass | `local_draft_repository_test`, `draft_flow_test` |
| AC-13.25 remote request carries only the minimal redacted data | pass | `remote_draft_request_test`, `fallback_draft_service_test` (fake engine) |
| AC-13.26 engine swap changes no screen; failures fall back, no retry | pass | `draft_flow_test`, `fallback_draft_service_test`, `remote_draft_json_test` (fake engine) |
| AC-13.27 sanitiser clears bad remote values | pass | `draft_sanitizer_test`, `remote_answer_sanitiser_test`, `remote_draft_json_test` |
| AC-13.28 zero network calls, only banner N-1, no AI claim | pass | `guardrails_test`, `fallback_draft_service_test`; Live (0 requests, label "Basic offline parser") |
| AC-13.30 source label, "AI" never on a local draft | pass | `fallback_draft_service_test`; Live |
| AC-13.7 draft → permission (F02) | **deferred** | needs P-F02. Not a failure |
| AC-13.29 data-use notice for a remote engine | **deferred** | needs an active remote engine. Not a failure |
| AC-13.31 Firebase free-plan check | **deferred** | needs Lior's check at activation. Not a failure |

Totals: P-F01 21 / 21 pass. P-F06: 28 pass, 3 deferred, 0 fail. **Not run (never counted as passed):** any real Gemini or Firebase call (no remote engine exists), any run on a physical Android device or emulator, iOS, the usability test, performance (NFR) measurements, and the default CDN web build offline.

**Failures and follow-up:** no failing test and no new defect found in this run. Findings F-1..F-4 from the earlier functional review (LIO-40) were fixed in PR #13 (offline web demo with bundled fonts, editor wording) and re-checked here by the offline web run and the editor screens above. Open items that are not defects are listed in `docs/sprints/SPRINT_01_SUBMISSION.md` §6 and `docs/sprints/SPRINT_CARRYOVER.md`.

### T2 · 2026-12-15 · ad hoc · P-F02 local slice (branch `feat/p-f02-local-slice`)

Run by Claude Code for Daniel Benfusi (A), Windows 11, Flutter 3.50.3 / Dart 3.14.3, on the branch's first commit (the PR records the head SHA).

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed .` | passed (0 changed) |
| `flutter analyze` | passed (no issues) |
| `flutter test` | passed: 371 tests, 62 of them new in `test/features/permissions/` |

| Acceptance criterion (P-F02) | Result | Evidence |
|---|---|---|
| AC-01.1 valid one-time permission saved, SCHEDULED / ACTIVE, 2 of 2 | pass | `local_permission_repository_test` |
| AC-01.2, 01.6, 01.7 window rules, 168 h limit (+1 ms) | pass | `permission_rules_test` (vectors in `test/fixtures/permission_rule_vectors.json`), `create_permission_controller_test` |
| AC-01.3 required errors after Save | pass | `permission_screens_test`, `create_permission_controller_test` |
| AC-01.4 Retry keeps the data and the request ID | pass | `create_permission_controller_test` |
| AC-01.5, 01.22, 01.23, 01.25 idempotency by request ID | pass | `local_permission_repository_test` |
| AC-01.10 openings 1–20; name 1–60 code points | pass | `permission_rules_test`, `permission_screens_test` |
| AC-01.12 admin / non-approved callers refused | pass | `local_permission_repository_test` |
| AC-01.13 another resident's ID = unknown ID | pass | `local_permission_repository_test` |
| AC-01.19 list filters | pass | `permission_screens_test` |
| AC-01.21 DST: missing and repeated hours | pass | `permission_rules_test` |
| AC-01.24 crafted gate refused | pass | `local_permission_repository_test` |
| AC-03.1–03.6, 03.10 suspend / resume rules, concurrent cancel wins | pass | `local_permission_repository_test`, `permission_screens_test` |
| AC-03.8 status precedence and boundaries | pass | `permission_status_test` |
| AC-03.2 failed action keeps the status, shows a message | pass | `permission_screens_test` (offline fake) |
| AC-04.2, 04.3 cancel, confirmation dialog | pass | `local_permission_repository_test`, `permission_screens_test` |

**Not run (never counted as passed):** recurring permissions, the P-F06 draft hand-off (AC-13.7), the notify-on-entry switch, anything that needs a backend (server-side rules, real concurrency between devices), P-F03 / P-F04 / P-F05 behaviour, a manual run on the emulator or a physical device, and iOS.

### T3 · 2026-12-15 · ad hoc · P-F02 recurring, notify on entry, draft hand-off (branch `feat/p-f02-local-slice`)

Run by Claude Code for Daniel Benfusi (A), Windows 11, Flutter 3.50.3 / Dart 3.14.3 (the PR records the head SHA).

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed .` | passed (0 changed) |
| `flutter analyze` | passed (no issues) |
| `flutter test` | passed: 446 tests |

| Acceptance criterion (P-F02) | Result | Evidence |
|---|---|---|
| AC-02.3 overnight window, no weekday | pass | `recurring_rules_test`, `create_permission_controller_test`, `permission_screens_test` |
| AC-02.4, 02.5, 02.10, 02.12 window edges and DST vectors | pass | `recurring_rules_test` over the `windows` rows of `test/fixtures/permission_rule_vectors.json` |
| AC-02.6 recurring status at the edges | pass | `recurring_rules_test` |
| AC-02.7, 02.8, 02.9, 02.11 validation | pass | `recurring_rules_test`, `create_permission_controller_test` |
| AC-02.13 next window, remaining openings | pass | `recurring_rules_test`, `local_permission_repository_test` |
| AC-F02.1–F02.3 notify on entry | pass | `local_permission_repository_test`, `permission_screens_test` |
| AC-01.15 draft → one permission, draft deleted, S-04 | pass | `draft_conversion_test` (real `LocalDraftRepository`) |
| AC-01.16 unmatched gate | pass | `draft_conversion_test` |
| AC-01.17 converted again | pass | `draft_conversion_test` |
| AC-01.18 incomplete draft, no hook | pass | `draft_conversion_test` |
| Recurring form in Hebrew, right to left | pass | `permission_screens_test` |

**Not run (never counted as passed):** AC-01.26 offline cache (the local repository is never offline), everything that needs a backend or P-F03/P-F04/P-F05 (AC-02.1, AC-02.2, AC-04.1 timing, AC-04.4), a manual run on the emulator or a device, and iOS.

### T4 · 2026-12-15 · ad hoc · P-F03 and P-F05 local slices (branch `feat/p-f03-p-f05`)

Run for Avishag Yonatan (B) on her Windows computer, Flutter 3.50.3 / Dart 3.14.3, by scripts that her AI agent (Claude, in the Claude app) wrote and she started. The branch contains PR #20 (P-F02) and PR #18 (the feature PRDs); the PR records the head SHA.

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed .` | passed (run again just before the commit) |
| `flutter analyze` | passed (no issues) |
| `flutter test` | passed: 518 tests (446 on PR #20's branch, as in T3, plus 72 new tests for P-F03 and P-F05) |

| Acceptance criterion | Result | Evidence |
|---|---|---|
| AC-05.1 Share with summary and link; Copy link and "Copied" | pass | `share_invitation_screen_test` (fake share service) |
| AC-05.2 Show QR, full screen | pass (widget) | `share_invitation_screen_test` |
| AC-05.5 one invitation per permission (local stand-in, also two calls at once) | pass | `local_invitation_repository_test` |
| AC-05.6 10,000 unique 32-byte tokens; only the digest stored | pass (generator and local storage) | `invitation_token_test`, `local_invitation_repository_test` |
| AC-05.7 another resident or an administrator: "not owner" | pass | `local_invitation_repository_test`, `share_invitation_screen_test` |
| AC-05.8 no resident or community details in the message | pass | `share_message_test`, `share_invitation_screen_test` |
| AC-05.9, AC-05.10, AC-05.11, AC-05.12, AC-05.13 S-05 error and cancel states | pass | `share_invitation_screen_test` |
| PD-F02-25 after Save, S-05 opens; Done opens S-04 | pass | `share_invitation_screen_test` |
| AC-06.1, AC-06.3, AC-06.5, AC-06.8 (display), AC-06.14, AC-06.15 S-06 rows and states | pass | `activity_screen_test` |
| AC-06.4 filters and newest-first order | pass | `activity_rules_test`, `local_access_event_store_test`, `activity_screen_test` |
| AC-06.11 global switch overrides the permission toggle | pass (rule and demo notification) | `activity_rules_test`, `activity_screen_test` |
| S-12 entry-notification switch saved per resident | pass | `local_access_event_store_test`, `activity_screen_test` |
| Hebrew, right to left, on S-05 and S-06 | pass | `share_invitation_screen_test`, `activity_screen_test` |

**Not run (never counted as passed):** AC-05.4 (needs the guest page, P-F04), the server side of AC-05.5 and AC-05.6 (Q-09), the manual QR scan and share sheet on an Android phone, push and device tokens (AC-06.2, AC-06.2a, AC-06.13), the backend criteria AC-06.6 and AC-06.7, the offline cache (NFR-14), and iOS.

## INF baseline migration (#75), 2026-12-21

| Command | Result |
|---|---|
| `supabase db start` (applies both migrations from zero), `supabase test db` on the local Postgres-only stack, CLI 3.6.0 | all five pgTAP files passed (234 assertions): `00_`, `10_`, `20_baseline_privileges_test.sql` (75 assertions), `21_baseline_membership_test.sql` (94 assertions), `90_` |
| CI `Supabase pgTAP` | see the checks of the PR at its head SHA (the authoritative evidence) |

**Not run:** nothing on the hosted project (no deploy in this task); the membership transition trigger and the join/decide RPCs do not exist yet, so their tests are part of that later task.
