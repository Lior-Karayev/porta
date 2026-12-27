# Porta — Sprint Plan (14-day sprints)

> **D-84 (23 Dec 2026):** the agents Lior runs and manages (Orca bots, Omnigent, the Resource Director) no longer use Codex or any OpenAI model (reserved for Lior's personal use). Wherever a row below gives Codex to Lior's work (C) or to an agent review, read Claude Code (implementation and tests) or an independent Claude review worker (deep review); Antigravity stays available where approved. Agents Lior does not run or manage (for example Daniel's or Avishag's) may keep using their own tools, Codex included, for their rows. Completed rows are history.

**Status:** **Approved by Lior on 26 Nov 2026 as the current development baseline (decision D-30).** The team may adjust sprint content and future dates during development. Every change is documented, explained, reviewed for its effect on the milestones, and recorded in `docs/decisions/DECISION_LOG.md`. Sprints stay 14 days long unless the team explicitly approves a process change, and an unfinished sprint is never silently extended.

**Revisions:** dated revisions are in **§10 Revision log** (Revision 1, 1.1 and 1.2, 14 Dec 2026, D-44–D-50 and D-55; Revision 1.3, 15 Dec 2026, D-57 and D-34); the external-requirements rule is **§11**. Sections 1–9 below are the original plan of 26 Nov 2026 and are preserved (D-44); only the contributor paragraph below was updated by PR #3 (D-39).


Contributors (D-24): **A = Daniel Benfusi** · **B = Avishag Yonatan** · **C = Lior Karayev**. **Ownership is by feature from Sprint 2 (D-39, Confirmed; acknowledgement pending from Daniel and Avishag):** C owns shared infrastructure, Home and navigation, P-F01 and P-F06; A owns P-F02 and P-F04 and B owns P-F03 and P-F05 (D-57, 15 Dec 2026; Q-18 resolved), so the original task rows below that show "A + B (split open, Q-18)" are read through Revision 1.3 in §10, which keeps the original text as planned (D-44). Sprint 1 below is kept as it was planned under the earlier layer-based model (A Flutter and UX, B backend and data, C guest experience, integration and QA), now superseded. Hour estimates for Sprint 2 onward are re-done at each sprint planning. Administration stays minimal (D-31): no administrator management screens are planned beyond approving residents (S-08) and the simulator (S-10).

Source of scope: Master PRD v2.2, Section 7 (six feature groups P-F01–P-F06). Rules for unfinished work: `SPRINT_CARRYOVER.md`.

## 1. Calendar, milestones and deadlines

| Sprint | Dates | Milestone inside the sprint |
|---|---|---|
| — (CP0) | to 28 Nov 2026 | **M0 · Master PRD submission, Sat 28 Nov 2026** |
| Sprint 1 | Sun 29 Nov – Sat 12 Dec 2026 | **M1 · First MVP submission, Sat 12 Dec 2026** |
| Sprint 2 | Sun 13 Dec – Sat 26 Dec 2026 | — |
| Sprint 3 | Sun 27 Dec 2026 – Sat 9 Jan 2027 | — |
| Sprint 4 | Sun 10 Jan – Sat 23 Jan 2027 | **Feature freeze, Sat 23 Jan 2027** |
| Sprint 5 | Sun 24 Jan – Sat 6 Feb 2027 | **M2 · Porta v1.0, Sat 30 Jan 2027** (proposed, not instructor-confirmed) |

- A **sprint** is a 14-day planning and review cycle. A **milestone** is a delivery date. They are tracked separately.
- **All milestone dates fall on a Saturday.** The internal target is the **Thursday before** (26 Nov, 10 Dec, 28 Jan), leaving a buffer for the PDF, the demo recording or the release build.
- The instructor may set submission deadlines every 7 or 14 days. Each new or changed deadline is recorded in `docs/decisions/DECISION_LOG.md`, and this table is updated.
- **Nothing finished after 30 Jan 2027 counts toward Porta v1.0.** Release-critical work is therefore planned for Sprints 1–4. Sprint 5 is for stabilisation, the release and post-release work only.
- January is exam season (R-01). Sprints 4 and 5 are deliberately the lightest in new features.

## 2. Planning assumptions

- **Capacity (planning assumption, not a confirmed availability commitment):** about **8–10 hours per contributor per week**, so **16–20 hours per contributor per sprint**, alongside other courses. Each contributor states their real availability at sprint planning, and the plan is re-checked against it.
- **Effort estimates** are Omnigent's first estimates in hours. They include working with AI agents, reviewing, testing and the required documentation. The owners re-estimate at each sprint planning.
- **Every feature part needs an approved Feature PRD before coding starts.** A Feature PRD is approved when its feature owner has written it (template: `docs/features/FEATURE_PRD_TEMPLATE.md`, D-41), at least one other contributor has reviewed it, and Lior has merged it. It may cover only the part needed for the current sprint (a "slice-scope" Feature PRD) and is extended in later sprints.
- AI agents speed up implementation but not learning, integration or testing. The plan therefore reserves time for review, tests and walkthroughs in every sprint.
- **End-to-end increments:** every sprint ends with something that runs from the resident app through the backend to the guest page or simulator. No component stays disconnected for a whole sprint.
- **Critical logic first:** gate-open validation, the atomic counter and token handling are built in Sprints 1–2. That leaves two sprints to find concurrency and time-zone bugs.
- **Two blocking decisions** must be made early: the backend (Q-09) by **Tue 1 Dec 2026**, and which **free** AI API provider to approve (Q-04) by **Sat 26 Dec 2026**.
- **Zero cost (D-38):** the approved budget is $0. No task may enable billing, attach a payment method, or use a paid service, plan or domain. A capability that cannot be built for free is raised as a `zero-cost-blocker` Issue for a team scope decision.

## 3. Feature delivery overview

| Feature | S1 | S2 | S3 | S4 | S5 |
|---|---|---|---|---|---|
| P-F01 Authentication and user management | Sign-in with seeded users | Sign-up, join code, approval, roles enforced | — | Hardening | Fixes only |
| P-F02 Permission management | One-time permission, stored, basic checks | Recurring, limits, suspend / resume / cancel, status, list, details | — | Hardening, DST tests | Fixes only |
| P-F03 Guest invitations and sharing | Link generated and copied | Native share sheet with details | QR; deep-link spike (Could) | — | Fixes only |
| P-F04 Guest access and simulated gate | Minimal guest page and simulator | All guest states, rate limiting | Live simulator polish | Performance (NFR-01/02) | Fixes only |
| P-F05 Activity history and notifications | Events recorded (receipts) | Events for every check branch | Activity screen S-06, rate-limit summaries, push (Should) | — | Fixes only |
| P-F06 AI-assisted permission creation | — | Provider decision (Q-04) | Draft endpoint and describe screen | Review, validation, fallback, evaluation | Fixes only |

---

## 4. Sprint 1 — 29 Nov to 12 Dec 2026 · M1 First MVP

**Sprint goal:** a deployed vertical slice. A demo resident creates a one-time permission, it is stored, a link is generated, a guest opens it in a browser, the backend validates it, and the simulated gate opens or rejects.

| # | Task | Feature | Owner | AI support | Depends on | Est. hours (A / B / C) |
|---|---|---|---|---|---|---|
| S1-01 | Sprint planning: state real availability, re-estimate this table, create the GitHub Issues. | — | All (C leads) | Omnigent drafts Issues | CP0 merged | 1 / 1 / 2 |
| S1-02 | **Decide the backend (Q-09) by Tue 1 Dec**, starting from the recommendation in PRD §11.3 (D-34). No billing account: the budget is $0 (D-38). | — | B (proposal), team (decision) | Codex: check the recommendation | — | 0 / 1 / 1 |
| S1-03 | Decide the guest-page technology and link domain (Q-14, Q-15) by Tue 1 Dec, starting from D-35. | P-F04 | C | — | S1-02 | 0 / 0 / 1 |
| S1-04 | **Slice-scope Feature PRDs, approved by Wed 2 Dec, before the coding tasks that use them** (five, one per feature group touched by M1): P-F01 (demo sign-in) and P-F02 (one-time permission) by B; P-F03 (link) and P-F04 (guest page, gate-open function) by C; P-F05 (event recording) by A | P-F01–P-F05 | B, C, A | Claude Code | S1-01, S1-02 | 1 / 2 / 2 |
| S1-05 | Flutter project skeleton, folder structure, linting (A). Minimal CI running `dart format`, `flutter analyze` and the tests on every PR (C). | — | A, C | Claude Code, Codex | S1-01 | 3 / 0 / 2 |
| S1-05b | Seed script (one community, one gate, demo users, one already-cancelled permission for the M1 test) and deployment of the backend and guest page | — | C | Claude Code | S1-02, S1-06 | 0 / 0 / 3 |
| S1-06 | Data model and security rules for Community, User, Gate, Permission, Invitation, AccessEvent (no recurrence yet) | P-F01, P-F02 | B | Claude Code | S1-04 | 0 / 5 / 0 |
| S1-07 | Sign-in for seeded demo users; session persists (part of FR-01). Uses the backend's built-in authentication, with no custom auth code | P-F01 | A (screen and wiring), B (rules) | Claude Code | S1-04, S1-06 | 2 / 1 / 0 |
| S1-08 | Create one-time permission: form (S-03, one-time only) and backend create with validation and idempotency (FR-06, FR-16) | P-F02 | A (form), B (backend) | Claude Code | S1-04, S1-06 | 4 / 3 / 0 |
| S1-09 | Invitation token (≥ 128-bit, stored as digest) and link; copy link from S-05 (FR-15) | P-F03 | B (token), A (copy UI) | Claude Code | S1-08 | 1 / 2 / 0 |
| S1-10 | Gate-open function as **one atomic transaction**: token check, cancelled, time window, limit, counter + 1, gate open-until, receipt event with same-request-ID replay, bounded conflict retry (Diagram 3 checks 1, 2, 5, 6, 8, 9) | P-F04, P-F02, P-F05 | B | Claude Code; **deep review by Codex** | S1-04, S1-06 | 0 / 6 / 0 |
| S1-11 | Minimal guest page W-01 / W-02: details, "Open gate", granted / denied result | P-F04 | C | Omnigent → Codex or Claude Code | S1-03, S1-10 | 0 / 0 / 5 |
| S1-12 | Minimal gate simulator S-10 (gate OPEN for 5 s, last event) | P-F04 | C (see rebalancing below) | Omnigent → Claude Code | S1-10 | 0 / 0 / 3 |
| S1-13 | Scripted E2E test of the slice, including invalid link, expired, exhausted, the seeded cancelled permission, same-ID retry, and two simultaneous last-opening requests. C writes the gate-open function's test cases with B | — | C (B advises) | Codex | S1-08–S1-12 | 0 / 1 / 4 |
| S1-14 | M1 submission package: demo script, short recording or live demo, README update; internal target **Thu 10 Dec** | — | C (with A, B) | Omnigent | S1-13 | 1 / 1 / 2 |
| S1-15 | Sprint documentation: work logs, first Code Concepts entries, Sprint 1 report and walkthrough, test report T1 | — | All | Claude Code | — | 1 / 1 / 2 |
| | **Total (first estimate)** | | | | | **14 / 24 / 27** |

**Deliverables:** deployed slice, demo script, minimal CI, seed script, **five slice-scope Feature PRDs** (P-F01–P-F05, approved before coding; the full Feature PRDs follow in S2-01 and S3-01), first Code Concepts entries, Sprint 1 report.

**Acceptance criteria (M1):**

- A seeded resident (or demo user) signs in and creates a one-time permission. It appears in the database with `usedOpenings = 0`.
- The copied link opens W-01 in Chrome on Android, without registration.
- "Open gate" inside the window with openings left → granted; S-10 shows OPEN within 2 s; `usedOpenings` + 1; a GRANTED event is stored.
- The same link after the limit is used → `EXHAUSTED`; after the end time → `EXPIRED`; the seeded cancelled permission → `CANCELLED`; a made-up link → W-02 (`INVALID_LINK`).
- Retrying a request with the same request ID returns the original result and counts nothing.
- Two simultaneous requests on the last opening → exactly one grant (AC-08.4).

**Integration tests:** app → backend create; guest page → gate-open function; function → simulator state; E2E slice script.

**Documentation:** five slice-scope Feature PRDs, decisions Q-09 / Q-14 / Q-15 recorded, work logs, Code Concepts entries, Sprint 1 report and walkthrough, test report T1.

### Sprint 1 capacity and critical path

**Critical path (calendar):** S1-02 backend decision (Tue 1 Dec) → S1-04 Feature PRDs approved (Wed 2 Dec) → S1-06 data model (Fri 4 Dec) → S1-10 gate-open function (Sun 6 Dec) → S1-11 guest page connected (Tue 8 Dec) → S1-13 E2E test green (Wed 9 Dec) → S1-14 M1 package (Thu 10 Dec). That leaves two days of buffer before Sat 12 Dec. S1-08 (create form) runs in parallel with S1-10 once S1-06 is done.

**Overload assessment:** the first estimates are **A 14 h, B 24 h, C 27 h, total 65 h**, against an assumed **16–20 h per person (48–60 h total)**. As first planned, **Sprint 1 is overloaded**: B by about 4–8 h, C by about 7–11 h, and the team by about 5–17 h. A has some spare capacity.

**Proposed rebalancing** (each cross-component item needs the owner's agreement, recorded in `CONTRIBUTORS.md` as an approved collaboration):

| Change | Effect |
|---|---|
| Daniel (A) builds the Flutter simulator screen S-10 to Lior's (C) specification. C keeps ownership of the simulated gate state. | A +3 h · C −3 h |
| Daniel (A) prepares the demo recording and README part of S1-14 | A +1 h · C −1 h |
| The Sprint 1 CI runs only format, analysis and tests. No deployment pipeline yet. | already in the estimate |
| **After rebalancing** | **A 18 h · B 24 h · C 23 h (total unchanged, 65 h)** |

**Even after rebalancing, B and C remain about 3–8 h over the assumed capacity.** The team must confirm real availability at Sprint 1 planning (S1-01). If it is not enough, the fallback below applies, in order, and every step is recorded as a carryover with a team decision:

1. **Demo sign-in only:** M1 allows "a resident or demo user", so a single seeded demo account is signed in with the backend's standard sign-in, and S1-07's screen work moves to Sprint 2 (saves A 2 h, B 1 h).
2. **Simulator reduced** to one gate tile with OPEN/CLOSED and the last event (saves about 1–2 h).
3. **Concurrency test in Sprint 2:** the two-simultaneous-requests E2E case moves to S2-09. The transaction design itself is not changed (saves C about 1 h).
4. If the gate-open function (S1-10) is still not running on **Sun 6 Dec**, the team decides whether M1 is shown with fewer checks (token, cancelled, time window and limit are the minimum). The create form (S1-08) stays, because creating a permission is step 1 of the M1 scenario.

Validation, security and the M1 scenario's six steps are never cut.

**Later sprints (rough load under the earlier layer-based model, re-estimated at each sprint planning under D-39):** Sprint 2 is B-heavy (P-F01 and P-F02 rules, recurrence, lifecycle) and is planned at about A 16 h / B 20 h / C 18 h, with C writing the Diagram 3 test suite to relieve B. Sprints 3 and 4 are balanced, at about 15–20 h each. Sprint 5 is light before 30 Jan (regression and release-blocking fixes only).

**Risks:** the backend decision is late (blocks everything; mitigation: decide by 1 Dec, prototype against the local emulator meanwhile). Setup problems with Flutter, emulators or deployment (mitigation: C sets up CI and deployment early). The M1 date is on a Saturday (internal target Thursday 10 Dec).

---

## 5. Sprint 2 — 13 to 26 Dec 2026 · Permission core and accounts

**Sprint goal:** a real resident can sign up, join and be approved. They can then create one-time and recurring permissions and suspend, resume or cancel them. Every rule is enforced by the backend, and the guest sees a clear reason for every denial.

| # | Task | Feature | Owner | AI support | Depends on |
|---|---|---|---|---|---|
| S2-01 | Feature PRDs completed for the Sprint 2 scope: P-F01, P-F02, P-F03 (sharing), P-F04 (all states, rate limiting); written in the first two days, before the tasks below start | P-F01–P-F04 | Feature owners: C (P-F01); A + B (split open, Q-18) for P-F02–P-F04 | Claude Code | — |
| S2-02 | Sign-up, sign-out, join with community code, pending / rejected screens (FR-01, FR-02, S-01) | P-F01 | C | Claude Code | S1-07 |
| S2-03 | Administrator: approve or reject pending residents (FR-05, S-08); role checks on every server operation (FR-03); join-code rate limit | P-F01 | C | Claude Code; **deep review by Codex** | S2-02 |
| S2-04 | Recurring permissions: weekdays, daily window, date range, community time zone, DST rules (FR-07) | P-F02 | A + B (split open, Q-18) | Claude Code | S1-08 |
| S2-05 | Suspend, resume, cancel; derived status (FR-10, FR-11, FR-13); full check order including `SUSPENDED`, `NOT_STARTED`, `OUTSIDE_HOURS`, `GATE_INACTIVE`, `GATE_NOT_ALLOWED` | P-F02 | A + B (split open, Q-18) | Claude Code; **deep review by Codex** | S1-10 |
| S2-06 | Permission list with filters and details screen (FR-14, S-02, S-04) | P-F02 | A + B (split open, Q-18) | Claude Code | S2-05 |
| S2-07 | Native share sheet with the guest-facing summary (FR-16, S-05) | P-F03 | A + B (split open, Q-18) | Claude Code | S1-09 |
| S2-08 | Guest page: all states (ready, opening…, success countdown, reason with guidance, check again); retry with the same request ID; rate limiting (FR-19–FR-21, NFR-06) | P-F04 | A + B (split open, Q-18) | Omnigent → Codex | S2-05 |
| S2-09 | Backend test suite for every branch of Diagram 3 built so far, including concurrency, retries and DST boundaries (NFR-18, G2). Rate-limit **summary** records come in S3-04 and are added to the suite then | P-F02, P-F04 | A + B (split open, Q-18) | Codex | S2-03, S2-04, S2-05, S2-08 |
| S2-10 | Integration test: lifecycle (create → grant → suspend → deny → resume → grant → cancel → deny) | — | C | Codex | S2-05, S2-08 |

**Deliverables:** P-F01 and P-F02 feature-complete; guest page complete; validation test suite; Sprint 2 report.

**Acceptance criteria:** the US-01, US-02, US-03, US-04, US-08, US-10 and US-14 criteria in the Master PRD pass (US-14 = account creation and sign-in). The Diagram 3 test suite has at least 25 scenarios and zero incorrect grants.

**Integration tests:** lifecycle test (S2-10); a pending user calling the server directly is rejected (AC-10.2); E2E slice still green.

**Documentation:** three Feature PRDs, decision log, Code Concepts (state management, async, transactions, error handling), Sprint 2 report and walkthrough, test report T2.

**Risks:** time-zone and DST bugs (R-07; mitigation: server-side only, boundary tests). Role rules are wrong (mitigation: deep review). End-of-year holidays reduce capacity (mitigation: the Sprint 1 capacity check). **Decision Q-04 (which eligible free AI provider) due Sat 26 Dec.**

---

## 6. Sprint 3 — 27 Dec 2026 to 9 Jan 2027 · Sharing, history, notifications, AI groundwork

**Sprint goal:** a resident can share by QR, see the full activity history and, where supported, get a push notification. The first AI draft works end to end behind a feature switch.

| # | Task | Feature | Owner | AI support | Depends on |
|---|---|---|---|---|---|
| S3-01 | Feature PRDs completed for the Sprint 3 scope: P-F03 (QR, deep-link spike), P-F05 (history, push), P-F06 (AI), before the tasks below | P-F03, P-F05, P-F06 | Feature owners: C (P-F06); A + B (split open, Q-18) for P-F03, P-F05 | Claude Code | Q-04 decided |
| S3-02 | QR code for the invitation link, on screen and in the share flow (FR-18) | P-F03 | A + B (split open, Q-18) | Claude Code | S2-07 |
| S3-03 | **Spike (Could):** App Links / Universal Links feasibility (FR-22). Stop at the time box (2 days); defer if risky (D-27). | P-F03 | A + B (split open, Q-18) | Codex | S1-03 |
| S3-04 | Activity history: event recording incl. rate-limit summaries (FR-26); resident activity screen S-06 with filters (FR-27) | P-F05 | A + B (split open, Q-18) | Claude Code | S2-05 |
| S3-05 | Push notification on a granted opening, after commit (FR-29), with per-permission toggle; app works fully without push (AC-06.2) | P-F05 | A + B (split open, Q-18) | Claude Code | S3-04 |
| S3-06 | AI draft endpoint (server-side proxy, no key in the app): input limits, strict output schema, timeout 8 s, per-user and global daily caps, controlled "unavailable" response and a kill switch for when the free quota is exhausted (FR-35, FR-42, NFR-21) | P-F06 | C | Claude Code; **deep review by Codex** (data sent out, keys, caps, no paid fallback) | Q-04: free provider approved |
| S3-07 | Describe-in-words screen S-13 → draft opens in the regular form S-03 with flagged fields (FR-35, FR-41) | P-F06 | C | Claude Code | S3-06 |
| S3-08 | Automated E2E central scenario (WORKFLOW §6) including history and counter checks | — | C | Codex | S3-04 |

**Deliverables:** P-F03 and P-F05 feature-complete; AI draft working behind a switch; central E2E test automated; Sprint 3 report.

**Acceptance criteria:** US-05, US-06 and US-07 criteria pass; AC-13.1 passes on the test sentences; push AC-06.2a measured on a test Android device (Should).

**Integration tests:** central E2E scenario (automated); notification after commit only; AI unavailable → manual form with text preserved (AC-13.2).

**Documentation:** three Feature PRDs, decision log (Q-04 outcome, deep-link outcome), Code Concepts (HTTP requests, JSON parsing, mocking), Sprint 3 report and walkthrough, test report T3.

**Risks:** no approved free AI provider by 26 Dec, or its free offer changes (R-14; mitigation: see Section 9). iOS push is not possible without a paid Apple account, which is not authorised (R-04; Android only). Deep links take longer than the time box (defer; the web fallback works for everyone).

---

## 7. Sprint 4 — 10 to 23 Jan 2027 · AI completion, quality and feature freeze

**Sprint goal:** P-F06 is complete and safe, all six features pass their acceptance criteria, and the product has been tested by real users, for security and for accessibility. **Feature freeze on Sat 23 Jan**: after it, only fixes.

| # | Task | Feature | Owner | AI support | Depends on |
|---|---|---|---|---|---|
| S4-01 | AI draft: confirmation, server-side re-validation, out-of-range values flagged, manual fallback, cap reached → manual (FR-41, FR-42, AC-13.2–13.5) | P-F06 | C | Claude Code | S3-06, S3-07 |
| S4-02 | AI evaluation: 20 Hebrew and English test sentences, field accuracy measured (G8) | P-F06 | C | Codex | S4-01 |
| S4-03 | Hebrew RTL and accessibility pass on all screens (NFR-15, NFR-17); W-01 live region | — | Feature owners, each for their own screens (W-01 by the P-F04 owner) | Antigravity (UX review) | — |
| S4-04 | Security review of critical logic: auth, roles, tokens, rules, counter, AI proxy (G6) | — | Feature owners (fixes), C (coordination) | **Deep review: Codex + Claude Code** | — |
| S4-05 | Performance measurements NFR-01 / NFR-02 / NFR-03 (G5) | P-F04 | A + B (split open, Q-18) | Codex | — |
| S4-06 | Usability test with at least 5 participants: G3, G4, G7 (SUS) | — | All (C coordinates) | Antigravity (script review) | S4-03 |
| S4-07 | Full acceptance run of all Must criteria (G1); bug list triaged | — | C | Omnigent | S4-01–S4-05 |
| S4-08 | Fix the bugs found, highest severity first | — | Feature owners | Claude Code, Codex | S4-07 |

**Deliverables:** all six features complete; security review report; usability test results; acceptance run report; feature freeze.

**Acceptance criteria:** G1 (100% of Must ACs pass), G2 (0 incorrect grants), G6 (0 open critical/high findings) and AC-13.1–13.5. Any gap is listed with an owner and must be closed in Sprint 5 before the release, or removed from v1.0 by an approved scope change.

**Integration tests:** full central scenario plus negative variants; AI draft → save → guest opens.

**Documentation:** Feature PRD statuses updated, review log (security review), test report T4 (acceptance, NFR measurements, usability), Sprint 4 report and walkthrough.

**Risks:** exam season reduces capacity (R-01; mitigation: no new features after this sprint, cut Should and Could items first). Usability participants are hard to find (recruit in Sprint 3).

---

## 8. Sprint 5 — 24 Jan to 6 Feb 2027 · Release Porta v1.0 (M2, 30 Jan)

**Sprint goal:** release a stable Porta v1.0 on 30 Jan 2027, then close the project documentation.

**Before the release (24–28 Jan, internal target Thu 28 Jan):**

| # | Task | Owner | AI support |
|---|---|---|---|
| S5-01 | Regression run of the central scenario and all negative cases on the release build | C | Codex |
| S5-02 | Fix only release-blocking bugs (no new features) | Feature owners | Claude Code |
| S5-03 | Release build, demo environment rehearsal (seed restore ≤ 15 min, NFR-13), release notes | C (with B) | Omnigent |
| S5-04 | Final walkthrough of the codebase for exam preparation; Code Concepts Index complete | All | Claude Code |
| S5-05 | **M2 · Porta v1.0, Sat 30 Jan 2027.** The release PR is merged only after Lior authorises it. | Lior | — |

**After the release (31 Jan – 6 Feb):** sprint and project retrospective, v1.0.x fixes if needed (recorded separately, they do not change what v1.0 contained), final documentation, carryover log closed out with team decisions. **Work in this period does not count toward v1.0.**

**Acceptance criteria (release gate):** the release build passes the S5-01 regression **and** every Must acceptance criterion (G1), with 0 incorrect grants (G2) and 0 open critical or high security findings (G6). Anything not met is either fixed before 30 Jan or removed from v1.0 by an approved scope change, recorded in the decision log. Release notes list every feature and its status honestly, including anything descoped.

**Risks:** an instructor deadline earlier than 30 Jan (Q-16; mitigation: feature freeze already on 23 Jan). A last-minute critical bug (mitigation: the 23 Jan freeze leaves a week).

---

## 9. Contingency and scope protection

- **Cut order if time runs out** (cut from the top first; never cut validation, security or tests). Every cut is a team decision recorded in the decision log; cutting the QR code (a Must) is an approved scope change that also updates FR-18, US-05 and the G1 baseline:
  1. Deep links (FR-22, Could)
  2. Push notifications (FR-29, Should); the activity log remains
  3. Password reset by email (Could)
  4. English UI (Could)
  5. QR code (FR-18). P-F03 still has native sharing.
- **If no free AI provider is approved by 26 Dec (Q-04):** only free providers that meet all eight criteria in PRD §11.4 can be chosen (shortlist in PRD §11.5); **a paid plan is not an option** (D-38). S3-06 and S3-07 can still be built and tested against the controlled "unavailable" response and a local stub, so the code and the manual fallback are ready. If no suitable free API can be found at all, Q-04 stays open and the feasibility blocker goes to the team for review. P-F06 is never silently removed, and any scope decision is recorded.
- **If the free quota runs out or the provider's free offer changes** (including during a demo): AI is switched off with a controlled response, and the manual form keeps working (FR-42). Never a paid model, never billing, never OpenRouter.
- Every cut or carryover is recorded in `SPRINT_CARRYOVER.md` and the decision log.

---

## 10. Revision log

**Rule.** The original plan (sections 1–9, approved 26 Nov 2026, D-30) is **never rewritten or deleted**. Every material change is added here as a dated revision, with its reason and decision, and the affected original rows are listed. If a revision and the original text disagree, the latest revision applies to the current work, and the original stays as the history of what was planned.

| Revision | Date | Trigger | Decisions | Status |
|---|---|---|---|---|
| Original plan | 26 Nov 2026 | CP0 restructuring | D-30 (Confirmed) | Preserved in §1–§9 |
| **Revision 1** | **14 Dec 2026** | The course lecturer's assignment for 15 Dec; Lior's scope decisions | D-44–D-48 | **Confirmed** — approved by Lior in Paperclip (LIO-2, 14 Dec 2026); PR #5 merged 14 Dec 2026 |
| **Revision 1.1** | **14 Dec 2026** (later) | Lior's review of PR #5 | D-49, D-50 | **Confirmed** — approved by Lior in Paperclip (LIO-17, 14 Dec 2026); PR #5 merged 14 Dec 2026 |
| **Revision 1.2** | **14 Dec 2026** (after PR #5 merged) | Lior's decision on the Firebase path (Q-21) | D-55 | **Confirmed** — approved by Lior in Paperclip (LIO-22, 14 Dec 2026) |

### Revision 1 — 14 Dec 2026

**Why.** A course assignment published by the lecturer (Khaled) set the 15 Dec 2026 submission and forces a plan adjustment (D-44). Lior also reduced the working scope for now to his own features (D-45). Internal sprints are **kept**: there is no separate academic sprint.

**Naming.** The 15 Dec deliverable is "the 15 Dec course submission (within internal Sprint 2, 13–26 Dec)". It is a **CP1 increment toward M2**; it is not the M1 deliverable (M1 was 12 Dec).

**What does not change.** Sprint dates (D-25), milestone dates (M2 30 Jan 2027, proposed), the 23 Jan feature freeze, the zero-cost rule (D-38), and the six feature groups of D-22. This revision sets the **current working focus**. It does not descope P-F02–P-F05 and does not move any milestone; either would need its own decision.

**Priority order for the current work (D-45):**

1. Shared infrastructure (app skeleton, navigation, CI, Home screen S-02)
2. Complete PRDs (P-F01, P-F06)
3. Basic working P-F01 and P-F06
4. Tests and integration
5. Only then: re-evaluate scope expansion (not to nine features at this stage)

**Changes to the original plan:**

| Original row | Original plan | Revision 1 | Decision |
|---|---|---|---|
| S1-07 | Sign-in for seeded demo users using the backend's built-in authentication | Sign-in behind `AuthRepository` with a **local** implementation until Q-09 is decided | D-46 |
| S2-01 | Feature PRDs for P-F01–P-F04 in the first two days of Sprint 2 | PRDs for **P-F01 and P-F06 only** (PR #5); P-F02–P-F04 PRDs are held (D-45) | D-45 |
| S2-02 | Sign-up, sign-out, join with code, pending / rejected screens (owners A, B) | **Sign-up, sign-in, sign-out and session restore move into the 15 Dec slice** (local, owner Lior, D-39). Join with code and the pending / rejected screens stay in internal Sprint 2, **after** basic F01 + F06 and the scope re-evaluation | D-46, D-45 |
| S2-03 | Approve / reject, server-side roles, join-code rate limit (owners A, B) | Content unchanged; owner Lior (D-39); held behind the re-evaluation and Q-09 | D-45, D-39 |
| S2-04–S2-10 | P-F02, P-F03, P-F04 tasks and tests | **On hold, not cancelled.** Outside the current scope; owners Daniel and Avishag (D-39); their split is Q-18; the original rows stay as planned | D-45 |
| S3-01 | P-F06 Feature PRD after Q-04 | Written now (PR #5) | D-47 |
| Q-04 (due 26 Dec) | Which free AI provider | **Decided 14 Dec 2026: Gemini free tier** (by Lior; D-47 Confirmed) | D-47 |
| S3-06 | AI draft **backend proxy**, no key in the app | The proxy stays the **long-term target** (NFR-21). **Interim:** the app calls Gemini directly in development and demo builds; key handling is pending Lior (Q-20); release builds without a key use the local engine. ***(Superseded by Rev 1.1, D-50: no direct call, no key in the app; see Revision 1.1 below.)*** | D-47 |
| S3-07 | S-13 Describe in words → draft opens in the regular form S-03 | **S-13 moves into the 15 Dec slice**; the draft opens in F06's own draft editor (S-13b). The S-03 hand-over is deferred to F02 integration | D-47, D-48 |
| *(new)* | — | **Local draft store, Drafts list (S-13a) and Draft editor (S-13b)** (create / edit / save / list / delete), independent of P-F02 | D-48 |
| S4-01, S4-02 | AI confirmation, validation, fallback; 20-sentence evaluation | Unchanged in content; the evaluation runs on **both** engines (Gemini and the local engine); a baseline run is proposed by 26 Dec | D-47 |
| Owner columns, Sprint 2 onward | A, B, C by component (D-24) | **Feature-based** (D-39, Confirmed, PR #3): Lior = shared infrastructure, Home, P-F01, P-F06; Daniel and Avishag together = P-F02–P-F05 | D-39 |

**Effect on milestones and capacity.** Capacity assumptions of §2 are **not re-estimated** here. With P-F02–P-F05 on hold, **M2 as defined by D-22 (six feature groups) is at risk**; this is recorded as a risk (R-21) and is to be decided when scope is re-evaluated, not assumed away.

**Risk register additions** (continue the Master PRD register R-01–R-17; likelihood / impact as in the Master PRD):

| ID | Risk | L / I | Mitigation |
|---|---|---|---|
| R-18 | **Academic:** the course requires three features per student; Lior's scope is two (P-F01, P-F06) | H / H | Open (D-45, Q-19). Re-evaluate after F01 and F06 are basically working; confirm the third feature or arrangement with Lior (and the lecturer if needed) |
| R-19 | Gemini free tier: Google may use and review typed text | M / M | Minimal payload, redaction, one-time notice, local engine when not acknowledged (P-F06 PRD §11.3) |
| R-20 | A key compiled into an app binary can be extracted and its quota used up | M / M | **Closed by D-50 (Revision 1.1):** no key in the app; the key will live only on the Firebase-backed server side |
| R-21 | Short-notice course requirements and a narrowed scope put M2 (six feature groups) at risk | H / M | Intake rule (§11); documented revisions; scope re-evaluation after basic F01 + F06 (D-45) |

**Open questions:** Q-19 (third-feature gap), ~~Q-20 (Gemini key handling, LIO-2)~~ *(superseded by Rev 1.1, D-50: resolved)*, ~~Q-21 (Firebase path)~~ *(resolved by Rev 1.2, D-55)*, ~~Q-09 (backend, overdue)~~ *(resolved by Rev 1.3, D-34 Confirmed)*, ~~Q-18 (split of P-F02–P-F05 between Daniel and Avishag)~~ *(resolved by Rev 1.3, D-57)*, Q-16 (M2 date). See `docs/decisions/DECISION_LOG.md`.

**Numbering.** D-44..D-50, Q-19..Q-21 and R-18..R-21 follow PR #3 (D-39–D-41), PR #4 (D-42, D-43, Q-22; merged 14 Dec 2026 at `ff9e5be`) and PR #5, all merged into `main`, so these IDs are final. PR #8 (also merged) holds D-51..D-54, and D-55 was the newest decision ID of those. Also used on `main` since: D-56 (PR #20), D-57 (PR #24), D-58 (PR #25) and D-60 (PR #27); Q-24..Q-32 by the Feature PRDs of PR #18 (PR #22 uses PRD-local Q-7..Q-9). D-59 and Q-23 are used by PR #29 (D-59 resolves Q-23). **Next free on `main`: D-61; next free question: Q-33** (D-72 and Q-34 after PR #35 merges; see the numbering note in `docs/decisions/DECISION_LOG.md`). Re-check with `git fetch`, the grep in `docs/decisions/DECISION_LOG.md` and `gh pr list` before allocating any ID.


### Revision 1.1 — 14 Dec 2026 (later the same day)

Lior reviewed PR #5 and decided (D-49, D-50; approved by Lior in Paperclip, LIO-17, 14 Dec 2026; Confirmed after PR #5 merged). Revision 1 above is kept as written; the following **supersedes** it where it differs:

| Revision 1 said | Revision 1.1 | Decision |
|---|---|---|
| S3-06: interim direct Gemini call from development and demo builds; key handling pending (Q-20) | **Withdrawn.** No Gemini key in the app, none through `dart-define`. The **15 Dec demo runs on the local rule-based engine**; Lior sets up Firebase for a secure Gemini connection after reviewing the demo visually. Demo development does not wait for it | D-50 |
| Local sign-up auto-approval proposed (PD-F01-3) | **Approved**, with a visible Demo Mode indication, no administrator registration, and not available in Production | D-49 |
| R-20 key in an app binary | **Closed** by D-50 (no key in the app) | D-50 |
| — | New open question **Q-21**: which Firebase services can carry the Gemini connection at $0 (D-38), and how this relates to Q-09 / D-34. ***(Resolved by Rev 1.2, D-55.)*** | D-50 |
| — | Conflicts with `main` after PR #3 merged were resolved in PR #5; coordination with the CEO and the development team is by task comment, because the plan change touches P-F02 integration owners (Daniel, Avishag) | — |

### Revision 1.2 — 14 Dec 2026 (after PR #5 was merged)

Lior approved D-44..D-50 as Confirmed and decided the Firebase path (**D-55**, resolves **Q-21**). Revisions 1 and 1.1 above are kept as written; the following adds to them:

| Earlier text | Revision 1.2 | Decision |
|---|---|---|
| Rev 1.1: Lior sets up "Firebase for a secure Gemini connection"; Q-21 open (which Firebase services, can they stay at $0) | **Firebase AI Logic with the Gemini Developer API on the free Spark plan, no billing account, no dedicated Cloud Functions.** Independent of the main backend choice (Q-09 / D-34). Setup after Lior has reviewed the demo visually; demo development does not wait for it. **Not claimed verified free:** P-F06 AC-13.31 checks "no billing account" at setup, and the path is not built if it cannot stay at $0 (D-38) ***(Amended by D-75, 19 Dec 2026: Gemini is reached through the Supabase Edge Function `ai-draft`, not Firebase AI Logic.)*** | D-55 |
| S3-06: AI draft **backend proxy** with a kill switch, caps and a schema check on a server (original row and Rev 1) | The server-side parts are met with what Firebase AI Logic offers, since no dedicated Cloud Function is planned. Which of the original S3-06 controls (caps, kill switch, schema check) the path can provide is decided at setup; P-F06 AC-13.25–13.31 stay the acceptance criteria. The sanitiser and local fallback in the app do not depend on it ***(Amended by D-75, 19 Dec 2026: the server-side controls are in the Supabase Edge Function `ai-draft` and its RPC `ai_draft_authorize()` (approved-member check, kill switch, quota), in place of what Firebase AI Logic offers.)*** | D-55 |
| All decisions D-44..D-50 listed as Proposed in the table above | **Confirmed** on Lior's instruction (LIO-22) | D-44..D-50 |


### Revision 1.3 — 15 Dec 2026 (feature ownership split and backend provider)

Lior approved two decisions in Paperclip on 15 Dec 2026 (LIO-59; recorded in LIO-92): **D-57** (resolves Q-18) and the confirmation of **D-34** (resolves Q-09). Revisions 1, 1.1 and 1.2 and the original sections 1–9 are kept as written (D-44); the following adds to them. Daniel and Avishag confirmed the split to Lior (LIO-59, 15 Dec 2026); written confirmation link pending (see D-57).

**Owners from Sprint 2.** Where an original row shows "A + B (split open, Q-18)", read:

| Original rows | Feature | Owner now (D-57) |
|---|---|---|
| S2-04, S2-05, S2-06, S2-09 (with P-F04) | P-F02 | **A, Daniel Benfusi** |
| S2-08, S4-05, and P-F04 in S2-09 | P-F04 | **A, Daniel Benfusi** |
| S2-07, S3-02, S3-03 | P-F03 | **B, Avishag Yonatan** |
| S3-04, S3-05 | P-F05 | **B, Avishag Yonatan** |
| S2-01 | PRDs for P-F02–P-F04 | C for P-F01; A for P-F02 and P-F04; B for P-F03 |
| S3-01 | PRDs for P-F03, P-F05, P-F06 | C for P-F06; B for P-F03 and P-F05 |

Lior keeps P-F01, P-F06 and the shared infrastructure, including the shared schema. Each feature owner implements their own feature, and Lior's agents do not implement P-F02–P-F05 on their behalf. Each feature owner is responsible for their feature's database migrations, coordinated with Lior on shared infrastructure and schema. This sets owners only: it does not lift D-45, change any date or milestone, or change the scope of any task.

**Backend provider.**

| Earlier text | Revision 1.3 | Decision |
|---|---|---|
| S1-02: "Decide the backend (Q-09) by Tue 1 Dec", starting from the recommendation in PRD §11.3 | **Decided 15 Dec 2026:** Supabase Free is the primary backend, with **no payment method and no paid fallback** (D-38). Q-09 is resolved. Cloudflare Workers Free with D1 stays only as a free, non-paid scope contingency | D-34 (Confirmed) |
| Revision 1, S1-07 and S2-03: "until Q-09 is decided" / "held behind … Q-09" | The provider is decided. The `local` backend remains the only one until the shared project setup and the Sprint 2 decisions in GitHub issue #23 are done | D-34, D-46 |
| — | **Still open, tracked in GitHub issue #23 (Sprint 2), not decided here:** invitation-token storage, database write permissions and the shared interfaces | Issue #23 |

---

## 11. External course requirements intake

Course assignments from the lecturer are **external inputs** (D-44). They are folded into the **internal sprints**; they never create a parallel academic sprint.

1. **Record (same working day).** Open or update a Paperclip task and add a row to the intake log below: date received, source, deadline, requirement text or link, who recorded it. If the exact text is not available, say so in the row. Do not paraphrase silently.
2. **Assess (within one working day).** The Product Manager, with the owners of the affected features (and the CTO for technical effects), states: which features and PRDs are affected, the effort in hours, whether it conflicts with the current sprint goal or a milestone, whether it is graded or mandatory, and the risk.
3. **Fold in.** Choose, in this order: (a) absorb it in the current internal sprint by **swapping** lower-priority scope, keeping the sprint's dates and length (D-30); (b) schedule it in the next internal sprint; (c) escalate to Lior if it needs a scope, milestone, ownership or budget change. A sprint is never silently extended, and nothing that needs money is accepted (D-38).
4. **Document.** Add a dated entry to §10 (original rows preserved, changed rows listed), a decision to `DECISION_LOG.md` if scope, milestone or ownership changes, a line in `SPRINT_CARRYOVER.md` for anything displaced, and update the affected Feature PRDs.
5. **Naming.** Call the deliverable "the <date> course submission (within internal Sprint N)". Do not number it as a separate sprint, and do not claim a Master PRD milestone it does not deliver.
6. **Confirm.** Decisions are recorded as Proposed until Lior merges the PR that carries them (D-42: a change to a decision's status is High, so Lior merges it; D-26 is superseded).

**Intake log**

| Date received | Source | Requirement | Deadline | Fold-in | Recorded in |
|---|---|---|---|---|---|
| By 14 Dec 2026 | Course lecturer (Khaled), relayed by Lior | Assignment for the 15 Dec 2026 submission. **The exact assignment text was not available to the Product Manager** when this log was written; Lior to attach it or a link | 15 Dec 2026 (internal 20:00, deadline 23:59) | Absorbed in internal Sprint 2 by narrowing the working scope to P-F01 + P-F06 (D-45); see Revision 1 | §10 Revision 1; D-44–D-48 |
