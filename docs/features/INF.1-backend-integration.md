# INF.1 — Backend integration: the app runs against Supabase

> Feature PRD, 15-section structure (D-41). It cites Master PRD v2.2 (`docs/prd/`), `docs/features/P-F01-authentication.md` (rev 2.2) and the decision log instead of repeating them. If this document and the Master PRD disagree, the Master PRD wins until a decision changes both. Short on purpose: it is the prerequisite for #107 (D-61), not the deliverable.

| Field | Value |
|---|---|
| Feature ID | INF.1 |
| Parent | Shared infrastructure (INF), feature issue #55 (no Master epic: INF.1 is the standalone backend-integration feature of the TA rule, `docs/sprints/DELIVERY_PLAN_2027.md` §0, PR #41) |
| Master PRD version | v2.2 |
| Status | `DRAFT` (Lior approves, D-61) |
| Feature owner | Lior (`Lior-Karayev`) |
| GitHub Issues | #55 (feature), #81 (this PRD), #107 (app connectivity), #75 (baseline migration, Database & Supabase Engineer), #79 (NFR verification plan), #98 (D-70 binding, D-74) |
| Last updated | 2026-12-21 (version 1, draft) |

## 1. Project Details and Team Members

INF.1 — the app, built from `develop`, talks to a real Supabase project (the local stack first, the hosted Free project once D-70 is bound by D-74). It covers no Master PRD feature requirement; it covers NFR-03, NFR-13, NFR-22, D-62, D-69 and D-70 (issue #55).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Lior | Approves this PRD; owns the restore drill and the NFR measurements (#79) | — |
| Contributing developer (app) | none | #107: client initialisation, backend selector, production start-up guard, health check, app tests | `porta-feature-engineer` (Claude Code) |
| Contributing developer (database) | none | #75 baseline migration and seed with fixed UUIDs, `Supabase pgTAP` as a required check, hosted deployment and hosted restore drill (D-70, D-74) | `porta-supabase-engineer` (Claude Code) |

Daniel's and Avishag's server features (P-F02.2, P-F03.2, P-F05.2) consume this connection; they own none of it.

## 2. Product Summary and Vision

After the 15 Dec slices every feature runs on-device demo data. INF.1 connects the same app to Supabase through one switch, so the server-backed features of W2 onward have a working, safe connection to build on: the app selects local or Supabase from build-time settings, a production build can only ever run against Supabase, and a health check shows that the app reaches the seeded database.

## 3. Problem and Need

Three server features start in W2 and need a shared, tested way to reach the backend. Without one connection layer each feature would initialise its own client, read its own settings and risk shipping demo-only code or a secret key in a release (R-15, D-62, D-69). INF.1 makes the connection a single reviewed place and proves it on the local stack before any hosted work (D-62, D-70).

## 4. Target Audience and User Types

| User type | May | May not |
|---|---|---|
| Developer or tester (team) | Select the backend at build time; read the health check in a development or demo build | Put a secret or `service_role` key in the app or the repository |
| Resident, Guest, Administrator | Nothing new: they see no new screen in a production build | See any backend-selection or diagnostic control |
| System (the app at start-up) | Start only with a valid configuration | Start a production build on the local backend, or fall back silently |

## 5. Existing Solutions and Differentiation

Not applicable as a market comparison: it is internal plumbing. What exists is the build-time selection of D-60 (`AppConfig`, `BackendKind`, `BuildFlavor`, merged, tested) with no Supabase adapter behind it: choosing Supabase today stops the app at start-up (`lib/app/dependencies.dart`).

## 6. Goals and Success Metrics

| Goal / metric | Target | Source |
|---|---|---|
| The app reaches the seeded local stack without signing in | Health check returns "connected" and the seeded community name on the local stack | #107 |
| No secret in the client or the repository | 0 matches of the D-69 secret scan on tracked files and history | G6, D-69 |
| A production build cannot run on demo code | 100% of the start-up guard cases below refuse to start (AC-INF1.3) | AC-14.17, D-60 |
| Cold start to an interactive screen with the Supabase client initialised | ≤ 3 s on a mid-range Android device, 10 timed launches | NFR-03 |
| Demo environment restorable | Rebuilt from zero in ≤ 15 minutes, timed | NFR-13 |

## 7. Product Scope and Prioritization

**What is new versus earlier submissions (no double counting).** The 15 Dec submission contains six features, none of them backend integration (`DELIVERY_PLAN_2027.md` §2). Selecting local or Supabase, and the production guard, exist as configuration code from D-60; the Supabase connection itself, the health check, the seed, the registry, `pgTAP` as a required check and the hosted deployment are new. INF.1 claims none of the behaviour of P-F01.1 to P-F06.1, and no authentication behaviour (that is P-F01.2, which uses this connection but is a separate submission).

| Item | Priority | Slice or later |
|---|---|---|
| `supabase_flutter` initialised once, from the D-69 names, only when the Supabase backend is selected | Must | Slice (#107, W1) |
| Backend selector local / Supabase; production start-up guard (missing, malformed or local configuration refuses to start) | Must | Slice (#107): extends the existing `AppConfig` checks |
| Health check: connection and seeded community visible on the local stack | Must | Slice (#107) |
| Seeded demo community, gates and accounts with fixed UUIDs; error and enum registry (K11, K9) | Must | Slice, Database & Supabase Engineer (#75) and CONTRACTS.md |
| `Supabase pgTAP` is a required, green CI check | Must | Slice, Database & Supabase Engineer (#75) |
| Hosted deployment from zero, hosted seed, hosted restore drill (NFR-13) | Must | Later: after D-70 is bound by D-74; dated in #79, at the latest 22 Jan |
| Cold-start measurement (NFR-03) | Must | W2, device run by Lior or CI evidence (#79) |

Out of scope: any sign-in behaviour (P-F01.2), any feature table beyond the baseline, Edge Functions (D-75), push and Firebase configuration, a second Supabase project (SB-01), paid services (D-38), iOS.

## 8. Functional Requirements

No Master PRD FR is covered (see §1). The behaviour is stated as INF.1 requirements, numbered only here and traced to decisions:

| ID | Summary | Priority | Source |
|---|---|---|---|
| INF1-1 | The build-time names are `PORTA_BACKEND`, `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`; values come from a git-ignored `--dart-define-from-file`; the committed example has empty values | Must | D-60, D-69 |
| INF1-2 | The Supabase client is created once, in the composition root, only for `BackendKind.supabase`; no feature creates its own client | Must | D-69 |
| INF1-3 | Development: local unless Supabase is selected. Demo: local only. Production: Supabase only. A missing or non-`https` URL, an empty key, or a secret or `service_role` key stops the start with a message that holds no value | Must | D-60, AC-14.17 |
| INF1-4 | A health check reports, without signing in: connected / unreachable, and on a seeded stack the community name | Must | #107 |
| INF1-5 | The client never holds a secret key; the secret scan of D-69 stays green | Must | D-69 |
| INF1-6 | The start-up guard checks the configuration only; it does not wait for the network (an existing session must still open offline, NFR-14) | Must | Assumption, §14 |

## 9. User Stories and Use Scenarios

INF.1 serves the team; there is no Master PRD user story. New criteria are numbered AC-INF1.n. Types: **H** happy, **E** error, **X** edge.

*Story (INF.1-specific):* As a developer, I want the app to connect to Supabase through one configured, guarded place, so that every server feature builds on the same safe connection.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-INF1.1 | H | Given the local stack and `PORTA_BACKEND=supabase` with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` from the example's format, when `AppDependencies.create` runs in a development build, then one Supabase client exists and no local repository is created | unit (fake client factory) |
| AC-INF1.2 | H | Given the local stack, when the health check runs, then it reports connected and returns the seeded community name | integration (local stack) or fake |
| AC-INF1.3 | E | Given a production flavor, when the configuration has `PORTA_BACKEND=local`, an empty or non-`https` `SUPABASE_URL`, an empty key, or a key of secret format, then the app refuses to start, the message contains no URL or key, and the local backend is never created | unit |
| AC-INF1.4 | E | Given the demo flavor, when `PORTA_BACKEND=supabase` is given, then start-up is refused (D-60) | unit |
| AC-INF1.5 | E | Given the Supabase backend and an unreachable server, when the health check runs, then it reports unreachable within a bounded time, never throws to the UI and never falls back to local | unit (fake) |
| AC-INF1.6 | X | Given the Supabase backend and no network at start, when a session already exists on the device, then the app starts (no network call blocks start-up) | unit / widget |
| AC-INF1.7 | E | Given tracked files and history, when the D-69 secret scan runs, then a real-format `sb_secret_` value and a `service_role` JWT are caught and the bare word is allowed; the fixtures are assembled at run time | unit (CI) |
| AC-INF1.8 | H | Given a pull request, when CI runs, then `Supabase pgTAP` runs against the baseline migration and is a required check | CI (Database & Supabase Engineer) |
| AC-INF1.9 | H | Given the hosted project (after D-74), when the migrations run from zero and the seed is applied, then the demo environment is usable in ≤ 15 minutes | manual (restore drill, timed) |

**Demo script (a student alone, local stack):** start the stack, copy `config/local.example.json` to `config/local.json`, fill in the local URL and publishable key, run the app with `--dart-define-from-file=config/local.json` and `PORTA_BACKEND=supabase`, open the health check and see "connected" and the seeded community; then run a production build without a URL and see that it refuses to start.

## 10. Screens and User Experience

No new product screen. One diagnostic line (health result) is shown in development and demo builds only, in S-12 Settings, with text and a screen-reader label (not colour alone, NFR-15); production builds show nothing (Q below). Hebrew RTL: the diagnostic uses the app's localisation; technical values (URL host, community name as stored) are left-to-right. Wireframes: not applicable.

## 11. Data and External Interfaces

Entities read: E-01 Community (seeded name only, through the health check). Nothing is written by the app.

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| Build-time names (K10) | `PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` | `AppConfig` | `BackendConfigException` (no values in the message) | composition root |
| Backend health RPC (**proposed to the Database & Supabase Engineer; the name and shape are theirs to confirm in CONTRACTS.md, K9**) | none (callable before sign-in) | connected flag, server time, seeded community name (null outside a seeded stack) | none surfaced as raw SQL | the health check |
| Error and enum registry (K11, K9) | — | one list: client `AppFailure` codes, server `P0001` messages, enum casing (Dart `camelCase` ↔ SQL `UPPER_CASE`) | — | all adapters |
| `supabase_flutter` (D-60) | URL, publishable key | client | `AuthUnavailable`-style failures mapped by each adapter | composition root only |

Seed ids are fixed UUIDs (K9, C1); `gateId` strings such as `gate-main` of the local seed are not used with the server.

**Zero cost (D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| Supabase | Free; the existing project (D-34, D-62) | Team of three plus demo users; verified limits are the CTO's task under D-62 before the hosted connection | No payment method on the organisation; the free plan has no spend | The project can pause after inactivity (R-05): day-before check (D-62, NFR-13); the demo continues on the local stack |
| Local stack (Docker) | Free, on the developer's machine | One developer at a time | No cloud account | Not applicable |

## 12. Platforms and Device Capabilities

Android is the only verified platform (D-36). The cold-start measurement (NFR-03) needs a mid-range Android device: the owner or CI evidence provides it (#79); the engineers run no device. No runtime permission is needed. Offline: see INF1-6.

## 13. Non-Functional Requirements

| NFR | Requirement | How it is checked |
|---|---|---|
| NFR-03 | Cold start ≤ 3 s with the client initialised | 10 timed launches (Lior, #79) |
| NFR-13 | Demo environment restorable in ≤ 15 minutes | Timed restore drill, local first, then hosted |
| NFR-22 | DartDoc on public classes; `dart format`, `flutter analyze`, tests in CI | CI |
| NFR-08 / D-69 | No secret in the app or the repository; publishable key only | D-69 scan with regression tests (AC-INF1.7) |
| NFR-04 | Deny by default stays with the baseline migration (not changed here) | `Supabase pgTAP` (Database & Supabase Engineer) |

Testing: unit tests with a fake client factory for the selector and guard; one integration test against the local stack only when the Database & Supabase Engineer has it running for the same work, otherwise the fake (`porta-resource-guard`); the health check is checked on the local stack by the owner. Negative cases: missing, malformed, secret-format and wrong-flavor configuration, unreachable server. Review level: **focused** (composition root and a security-relevant guard); **deep** for the secret-scan change.

## 14. Assumptions, Constraints, Dependencies and Risks

Assumptions: the start-up guard validates configuration and does not probe the network (INF1-6, assumption, confirm in Q-INF1-2); the health RPC can be anonymous because it returns no personal data.

Constraints: $0 (D-38); Android only (D-36); no remote Supabase credentials for agents; hosted changes only through the deploy workflow (D-70, D-74, D-77).

Dependencies: **blocked by** #75 (baseline migration and seed, for the health check against a real stack; until then the app builds against a fake client factory, marked provisional); D-70 bound by D-74 (#98) for everything hosted; the PRD and contract rows in `docs/architecture/CONTRACTS.md` (K9, K10, K11, PR #41). Database parts and device checks are issues of their owners (§1).

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Risk | R-05 | Supabase Free pauses after inactivity | Day-before check; local-stack demo as fallback (delivery plan §7) |
| Risk | R-15 | Server features each build their own connection | One composition root; this PRD's criteria; PD integration check |
| Risk | R-17 | A secret key reaches the client or the repository | D-69 scan, publishable key only, no agent holds credentials |
| Edge | — | Offline start, unreachable server, slow network, double initialisation | AC-INF1.5, AC-INF1.6; the client is created once |

## 15. Milestones and Open Questions

| Sprint / week | Planned deliverable | Status |
|---|---|---|
| W1 (20–26 Dec) | #107 connectivity on the local stack; #75 baseline and seed; this PRD approved | Draft |
| W2 (27 Dec–2 Jan), release v0.4.0 | INF.1 submitted: local integration demonstrated, NFR-03 measured; hosted part when D-74 is in force; `Supabase pgTAP` required | Planned |
| By 22 Jan | Hosted deployment and hosted restore drill (dated in #79) | Planned |

Milestone: toward M2 (Porta v1.0).

Open questions:

- **Q-INF1-1** — Name and shape of the health RPC, and whether the seeded community name may be returned on the hosted project. Owner: Database & Supabase Engineer, with the FE through CONTRACTS.md. Due: before #107 uses it (contract mail sent 21 Dec 2026).
- **Q-INF1-2** — Where the health result is shown (a development/demo line in S-12, as proposed here, or only in an integration test). Owner: Lior. Due: with this PRD's approval. Recommendation: the S-12 line plus the test.
- **Q-INF1-3** — Does the 3 s cold-start budget (NFR-03) hold when the client is initialised before the first frame? Owner: Lior (device run). Due: W2. Until measured, the client is initialised in the composition root before `runApp`, as today.

Decisions relied on: D-34, D-36, D-38, D-53, D-60, D-61, D-62, D-64, D-67, D-69, D-70, D-74, D-75 (`docs/decisions/DECISION_LOG.md`). No new decision is requested.
