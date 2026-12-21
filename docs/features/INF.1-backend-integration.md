# INF.1 — Backend integration: the app runs against Supabase

> Feature PRD, 15-section structure (D-41). It cites Master PRD v2.2 (`docs/prd/`), `docs/features/P-F01-authentication.md` (rev 2.2), `docs/architecture/CONTRACTS.md` and `docs/sprints/DELIVERY_PLAN_2027.md` (both on `develop`) and the decision log instead of repeating them. If this document and the Master PRD disagree, the Master PRD wins until a decision changes both. Short on purpose: it is the prerequisite for #107 (D-61), not the deliverable.

| Field | Value |
|---|---|
| Feature ID | INF.1 |
| Parent | INF epic #42 "Shared infrastructure and integration" (not a Master PRD epic: INF.1 is the standalone backend-integration feature of the TA rule, `DELIVERY_PLAN_2027.md` §0, §1); feature issue #55 |
| Master PRD version | v2.2 |
| Status | `APPROVED` by Lior on 21 Dec 2026 (D-61), with the Project Director's technical decisions marked in the text |
| Feature owner | Lior (`Lior-Karayev`) |
| GitHub Issues | #55 (feature), #81 (this PRD), #107 (app connectivity), #75 (baseline migration, Database & Supabase Engineer), #79 (NFR verification plan), #98 (D-70 binding, D-74) |
| Last updated | 2026-12-21 (version 3: Lior's answers of 21 Dec 2026 applied) |

## 1. Project Details and Team Members

INF.1 — the app, built from `develop`, talks to a real Supabase project: the hosted Free project is the W2 target (Lior, 21 Dec 2026, Q-INF1-4), once D-70 is bound by D-74; the local stack is the development and test environment and a temporary fallback. It covers no Master PRD functional requirement; it covers NFR-03, NFR-13, NFR-22, D-62, D-69 and D-70 (issue #55).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Lior | Approves this PRD; owns and times the restore drill and the NFR measurements (#79); adds required checks to the rulesets (reserved) | — |
| Contributing developer (app) | none | #107: client initialisation, backend selector, production start-up guard, connectivity check, S-12 status line, app tests | `porta-feature-engineer` (Claude Code) |
| Contributing developer (database) | none | #75 baseline migration and seed with fixed UUIDs, keeping `Supabase pgTAP` green, the hosted rebuild for the restore drill (D-70, D-74) | `porta-supabase-engineer` (Claude Code) |

The agent names come from D-76 (**Proposed**, PR #120). Daniel's and Avishag's server features (P-F02.2, P-F03.2, P-F05.2) consume this connection; they own none of it.

## 2. Product Summary and Vision

After the 15 Dec slices every feature runs on on-device demo data. INF.1 connects the same app to Supabase through one switch, so the server-backed features of W2 onward have a working, safe connection to build on. The app selects local or Supabase from build-time settings, a production build can only ever run against Supabase, and a signed-in user sees a neutral line in S-12 ("Server: connected · <community>") that proves the app reaches the seeded database.

## 3. Problem and Need

Three server features start in W2 and need a shared, tested way to reach the backend. Without one connection layer each feature would initialise its own client, read its own settings and risk shipping demo-only code or a secret key in a release (R-15, D-62, D-69). INF.1 makes the connection a single reviewed place and proves it on the local stack before any hosted work (D-62, D-70).

## 4. Target Audience and User Types

| User type | May | May not |
|---|---|---|
| Developer or tester (team) | Select the backend at build time; use a plain-HTTP loopback URL in a development build | Put a secret or `service_role` key in the app or the repository |
| Resident, Administrator (signed in) | See the S-12 status line (no URL, no key) | Choose or change the backend |
| Guest | Nothing here | — |
| System (the app at start-up) | Start only with a valid configuration | Start a production build on the local backend or over plain HTTP, or fall back silently |

## 5. Existing Solutions and Differentiation

Not applicable as a market comparison: it is internal plumbing. What exists is the build-time selection of D-60 (`AppConfig`, `BackendKind`, `BuildFlavor`, on `develop`, tested) with no Supabase client behind it: choosing Supabase today stops the app at start-up (`lib/app/dependencies.dart`), and `AppConfig.validateSupabaseUrl` accepts only `https` in every flavor.

## 6. Goals and Success Metrics

| Goal / metric | Target | Source |
|---|---|---|
| The app reaches the local stack and, after a seeded sign-in, shows the seeded community | S-12 shows "Server: connected · <seeded community>" on the local stack | #107 |
| No secret in the client or the repository | 0 matches of the D-69 secret scan on tracked files and history | G6, D-69 |
| A production build cannot run on demo code or plain HTTP | 100% of the start-up guard cases refuse to start (AC-INF1.3) | AC-14.17, D-60 |
| Cold start to an interactive screen with the Supabase client initialised | ≤ 3 s on a mid-range Android device, 10 timed launches | NFR-03 |
| Demo environment restorable | Rebuilt from zero in ≤ 15 minutes, timed | NFR-13 |

## 7. Product Scope and Prioritization

**What is new versus earlier submissions (no double counting).** The 15 Dec submission contains six features, none of them backend integration (`DELIVERY_PLAN_2027.md` §2). Selecting local or Supabase and the production guard exist as configuration code from D-60; the Supabase client itself, the loopback rule for development, the connectivity check and S-12 line, the seed, the registry, the history-scan allowlist and the hosted deployment are new. INF.1 claims none of the behaviour of P-F01.1 to P-F06.1 and no authentication behaviour (P-F01.2 uses this connection but is a separate submission).

| Item | Priority | Slice or later |
|---|---|---|
| `supabase_flutter` initialised once, from the D-69 names, only when the Supabase backend is selected | Must | Slice (#107, W1) |
| Backend selector local / Supabase; production start-up guard; development-only loopback `http` exception | Must | Slice (#107): changes `AppConfig` |
| Connectivity check (no sign-in) and S-12 status line (signed-in) | Must | Slice (#107) |
| Seeded demo community, gates and accounts with fixed UUIDs; error and enum registry (K11, K9) | Must | Slice, Database & Supabase Engineer (#75, #76, #77) |
| `Supabase pgTAP` stays green; it is a required check on `develop` and `main` | Must | Done by Lior (rulesets applied 21 Dec 2026); the engineer keeps the job green |
| D-69 history-scan allowlist | Must | Slice (#107) |
| Hosted deployment from zero, hosted seed, hosted connectivity (the W2 target), hosted restore drill (NFR-13) | Must | **W2 target, completed as early as possible** (Lior, 21 Dec 2026), after D-70 is bound by D-74; the restore drill is dated in #79, at the latest 22 Jan |
| Cold-start measurement (NFR-03) | Must | W2, device run by Lior or CI evidence (#79) |

Out of scope: any sign-in behaviour (P-F01.2), any feature table beyond the baseline, Edge Functions (D-75, **Proposed**, PR #118), push and Firebase configuration, a second Supabase project (SB-01), paid services (D-38), iOS. **Which build the W2 submission demonstrates** is decided (Q-INF1-4): the hosted project. A development build on the local stack is only a temporary fallback for development and testing and does not complete this feature.

## 8. Functional Requirements

No Master PRD FR is covered (§1). The behaviour is stated as INF.1 requirements, numbered only here and traced to decisions:

| ID | Summary | Priority | Source |
|---|---|---|---|
| INF1-1 | The build-time names are `PORTA_BACKEND`, `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`; values come from a git-ignored `--dart-define-from-file`; the committed example has empty values | Must | D-60, D-69 |
| INF1-2 | The Supabase client is created once, in the composition root, only for `BackendKind.supabase`; no feature creates its own client | Must | D-69 |
| INF1-3 | The URL must be `https`. **Exception, development flavor only:** plain `http` is accepted for the loopback and emulator hosts `127.0.0.1`, `localhost` and `10.0.2.2` (the local stack has no TLS). The demo flavor has no Supabase; production stays `https`-only with no exception. A missing URL, an empty key, or a secret or `service_role` key stops the start with a message that holds no value | Must | D-60, Master AC-14.17 |
| INF1-4 | Connectivity needs no new database object: the app calls the Supabase Auth health endpoint with the publishable key. The seeded community is read after a seeded sign-in through `get_my_session()` and `get_community_context()`. There is no anonymous RPC (D-67 SB-18) | Must | #107, D-67 |
| INF1-5 | The client never holds a secret key; the secret scan of D-69 stays green | Must | D-69 |
| INF1-6 | Start-up checks the configuration only and makes no network call; whether a stored session survives offline is P-F01.2's (Q-F012-5) | Must | NFR-14 |
| INF1-7 | For a signed-in user, S-12 shows a neutral status line "Server: connected · <community>" (or "Server: not reachable") whenever the Supabase backend is active; it never shows a URL or key | Must | #107, Q-INF1-2 |

## 9. User Stories and Use Scenarios

INF.1 serves the team; there is no Master PRD user story. New criteria are numbered AC-INF1.n. Types: **H** happy, **E** error, **X** edge.

*Story (INF.1-specific):* As a developer, I want the app to connect to Supabase through one configured, guarded place, so that every server feature builds on the same safe connection.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-INF1.1 | H | Given the local stack URL `http://127.0.0.1:54321` and `PORTA_BACKEND=supabase`, when `AppDependencies.create` runs in a **development** build, then one Supabase client exists and no local repository is created | unit (fake client factory) |
| AC-INF1.2 | H | Given the local stack and a seeded user, when the user signs in, then S-12 shows "Server: connected · <seeded community>", read through `get_my_session()` and `get_community_context()` | unit (fake) + integration (local stack) |
| AC-INF1.3 | E | Given a production flavor, when `PORTA_BACKEND=local`, a missing URL, an empty key, a key of secret format, or an `http` URL (including `http://127.0.0.1…`) is given, then the app refuses to start, the message holds no URL or key, and the local backend is never created | unit |
| AC-INF1.4 | E | Given the demo flavor, when `PORTA_BACKEND=supabase` is given, then start-up is refused (D-60) | unit |
| AC-INF1.5 | E | Given an `http` URL that is not a loopback or emulator host (for example `http://example.com`) in a development build, then start-up is refused | unit |
| AC-INF1.6 | E | Given the Supabase backend and an unreachable server, when a signed-in user opens S-12, then the line reads "Server: not reachable" within a bounded time, nothing throws to the UI and there is no fallback to local | unit (fake) + widget |
| AC-INF1.7 | X | Given the Supabase backend, when the app starts, then start-up makes no network call and shows the first screen without waiting for the network (INF1-6) | unit / widget |
| AC-INF1.8 | E | Given tracked files and history, when the D-69 secret scan runs, then a real-format `sb_secret_` value and a `service_role` JWT are caught and the bare word is allowed; the history scan has an explicit allowlist of the two known dummy literals in `test/core/build_flavor_test.dart` (exact strings, with a test that any other literal is caught); new fixtures are assembled at run time | unit (CI) |
| AC-INF1.9 | H | Given a pull request, when CI runs, then `Supabase pgTAP` runs against the baseline migration (required check on `develop` and `main`, set by Lior) | CI (Database & Supabase Engineer) |
| AC-INF1.10 | H | Given the hosted project (after D-74), when the migrations run from zero and the seed is applied, then the demo environment is usable in ≤ 15 minutes | manual (restore drill, timed by Lior) |
| AC-INF1.11 | H | Given the hosted project and a seeded user, when a build with `PORTA_BACKEND=supabase`, the hosted `https` URL and the publishable key signs in, then S-12 shows "Server: connected · <community>" (the W2 demonstration; completes the hosted integration) | manual (hosted demo, Lior) + CI evidence of the build |

**Demo script (a student alone).** The W2 demonstration runs against the **hosted project** (AC-INF1.11): a build with the hosted `https` URL and the publishable key, a seeded sign-in, S-12 showing "Server: connected · <community>". If the hosted deployment slips, Lior confirms with the TA whether a local demonstration is acceptable for the submission; other features are not delayed by deployment issues. The local-stack steps below are the development and test path and the temporary fallback, not the completed hosted feature. **Local stack:** start the stack; copy `config/local.example.json` to `config/local.json` and fill in `http://127.0.0.1:54321` and the local publishable key; on the emulator use `http://10.0.2.2:54321`, on a device run `adb reverse tcp:54321 tcp:54321`; run a development build with `--dart-define-from-file=config/local.json` and `PORTA_BACKEND=supabase`; sign in as the seeded resident; open S-12 and see "Server: connected · <community>"; then run a production build with an `http` URL and see that it refuses to start.

## 10. Screens and User Experience

No new screen. S-12 Settings gets one read-only line (INF1-7): text with a screen-reader label (not colour alone, NFR-15), never a URL or key, shown for signed-in users whenever the Supabase backend is active (development and production builds; the demo flavor has no Supabase). Hebrew RTL: the line uses the app's localisation; the community name is shown as stored. Wireframes: not applicable.

## 11. Data and External Interfaces

Entities read: E-01 Community (seeded name only). Nothing is written by the app.

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| Build-time names (K10) | `PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` | `AppConfig` | `BackendConfigException` (no values in the message) | composition root |
| Auth health endpoint (`GET /auth/v1/health`, publishable key; no new database object) | none | reachable or not | network failure → "not reachable" | connectivity check |
| `get_my_session()`, `get_community_context()` (K1/K2, K9; Database & Supabase Engineer; CONTRACTS.md §5) | none, signed in | community id; community name | `permission-not-allowed` for a user without an approved membership → line shows "connected" without a community | S-12 line |
| `supabase_flutter` (D-60) | URL, publishable key | client | mapped by each adapter | composition root only |

**Rows to be added to `CONTRACTS.md` with #107:** the development-only loopback rule for `SUPABASE_URL` (K10) and the connectivity-check interface (K9, endpoint only). The seed with fixed UUIDs (#75, #76) and the error and enum registry (K11, C9 mapper; #77) are the Database & Supabase Engineer's rows. Seed ids are fixed UUIDs (C1); `gate-main` of the local seed is not used with the server.

**Zero cost (D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| Supabase | Free; the existing project (D-34, D-62) | Team of three plus demo users; limits are verified by the Database & Supabase Engineer for Lior under D-62 before the hosted connection | No payment method on the organisation; the free plan has no spend | The project can pause after inactivity (R-05): day-before check (D-62, NFR-13); the demo continues on the local stack |
| Local stack (Docker) | Free, on the developer's machine | One developer at a time | No cloud account | Not applicable |

## 12. Platforms and Device Capabilities

Android is the only verified platform (D-36). The emulator reaches the laptop at `10.0.2.2`; a device uses `adb reverse tcp:54321 tcp:54321`. The cold-start measurement (NFR-03) needs a mid-range Android device: the owner or CI evidence provides it (#79); the engineers run no device. No runtime permission is needed.

## 13. Non-Functional Requirements

| NFR | Requirement | How it is checked |
|---|---|---|
| NFR-03 | Cold start ≤ 3 s with the client initialised | 10 timed launches (Lior, #79) |
| NFR-13 | Demo environment restorable in ≤ 15 minutes | Timed restore drill, local first, then hosted |
| NFR-22 | DartDoc on public classes; `dart format`, `flutter analyze`, tests in CI | CI |
| NFR-08 / D-69 | No secret in the app or the repository; publishable key only | D-69 scan with regression tests (AC-INF1.8) |
| NFR-04 | Deny by default stays with the baseline migration (not changed here); no anonymous RPC | `Supabase pgTAP` (Database & Supabase Engineer) |

Testing: unit tests with a fake client factory for the selector, the guard and the loopback rule; widget test for the S-12 line; one integration test against the local stack only when the Database & Supabase Engineer has it running for the same work, otherwise the fake (`porta-resource-guard`). Negative cases: missing, malformed, secret-format, `http` and wrong-flavor configuration; unreachable server. Review level: **deep** for the guard change (security-relevant) and the secret-scan change; focused for the rest.

## 14. Assumptions, Constraints, Dependencies and Risks

Assumptions: the Auth health endpoint answers with only the publishable key (verify on the local stack, #107); the start-up guard validates configuration and does not probe the network (INF1-6).

Constraints: $0 (D-38); Android only (D-36); no remote Supabase credentials for agents; hosted changes only through the deploy workflow (D-70, D-74, D-77; D-74 and D-77 are **Proposed**, PR #120 and #122).

Dependencies: the hosted part is the W2 target and needs D-70 bound by D-74 (#98). **Blocked by** #75 (baseline migration, #76 seed, #77 registry) for the integration test; until then #107 builds against a fake client factory, marked provisional. D-70 bound by D-74 (#98) for everything hosted. Rows in `docs/architecture/CONTRACTS.md` (K9, K10, K11). Database parts and device checks are issues of their owners (§1).

| Type | ID | Description | Owner · date | Mitigation / handling |
|---|---|---|---|---|
| Risk | R-05 | Supabase Free pauses after inactivity | Lior · day before each demo | Day-before check; local-stack demo as fallback (`DELIVERY_PLAN_2027.md` §7) |
| Risk | R-15 | Server features each build their own connection | Lior · from 24 Dec (#107) | One composition root; this PRD's criteria; PD integration check |
| Risk | R-17 | A secret key reaches the client or the repository | Lior · from 24 Dec (#107) | D-69 scan, publishable key only, no agent holds credentials |
| Risk | — | The loopback exception leaks into a production build | Lior · #107 review | AC-INF1.3 (production refuses `http`), deep review of the guard |
| Edge | — | Unreachable server, slow network, double initialisation | — | AC-INF1.6, AC-INF1.7; the client is created once |

## 15. Milestones and Open Questions

| Sprint / week | Planned deliverable | Status |
|---|---|---|
| W1 (20–26 Dec) | #107 connectivity on the local stack (target 24 Dec); #75 baseline and seed; this PRD approved | Draft |
| W2 (27 Dec–2 Jan), release v0.4.0 | INF.1 submitted: hosted connectivity demonstrated (AC-INF1.11), NFR-03 measured. If the hosted deployment slips, Lior confirms with the TA whether a local demonstration is acceptable for the submission | Planned |
| By 22 Jan | Hosted restore drill (dated in #79); the hosted deployment itself is the W2 target | Planned |

Milestone: toward M2 (Porta v1.0).

Open questions for Lior (owner · due), with the recommendation written in:

- **Q-INF1-1 — decided by the Project Director, confirmed with Lior's approval of this PRD (technical, within D-67 SB-18):** no anonymous health RPC. Connectivity uses the Auth health endpoint; the seeded community is read after sign-in. If Lior still wants an anonymous RPC, it is a `Proposed` decision that amends the SB-18 rule and is added to the privilege tests by signature.
- **Q-INF1-2 — decided by the Project Director, confirmed with Lior's approval of this PRD:** a neutral S-12 line for signed-in users whenever the Supabase backend is active, with a unit test.
- **Q-INF1-3 — decided by the Project Director, confirmed with Lior's approval of this PRD:** the client is initialised in the composition root before `runApp` with no network call; NFR-03 is measured in W2 (Lior · 2 Jan).
- **Q-INF1-4 — decided by Lior, 21 Dec 2026:** hosted Supabase connectivity is the W2 target, to be completed as early as possible. A development build on the local stack is acceptable only as a temporary fallback for development and testing and does not complete the hosted integration feature. If the hosted deployment slips, Lior confirms with the TA whether a local demonstration is acceptable for the submission. Other features are not delayed by deployment issues. Issue #55's acceptance criteria stand (hosted); the hosted items are dated in #79.
- **Q-INF1-5 — decided by the Project Director, confirmed with Lior's approval of this PRD:** the development-only loopback `http` exception (INF1-3), a technical consequence of Master AC-14.17 (https for production only). The `AppConfig` change is #107's.

Required check: `Supabase pgTAP` is required on `develop` and `main`, applied by Lior on 21 Dec 2026 (rulesets `develop-integrity`, `main-integrity`).

Decisions relied on: D-34, D-36, D-38, D-53, D-60, D-61, D-62, D-64, D-67, D-69, D-70 and D-72, D-73 on `develop`; **Proposed** and not yet binding: D-74, D-75, D-76, D-77 (PR #118, #120, #122). No new decision is requested.
