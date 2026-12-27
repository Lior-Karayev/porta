# Porta delivery plan to 24 Jan 2027

Status: approved direction (Lior, 19 Dec 2026), **amended by Lior on 19 Dec 2026** (issue #73: INF.1 is a feature, Must scope dated before 24 Jan, rate-limiting infrastructure moved to INF, early integration). Submission-feature ids and content are planning proposals until each Feature PRD is approved (D-61). **All Must requirements are implemented and integrated by Fri 22 Jan 2027**; internal completion **Sun 24 Jan 2027** (`v1.0.0`); **25–31 Jan is a genuine contingency buffer with no planned work.** Weeks run Sunday–Saturday (Israel). Work queue: GitHub Project "Porta — Product & Engineering" (https://github.com/users/Lior-Karayev/projects/3).

## 0. Confirmed requirements vs planning assumptions

| | Item | Source |
|---|---|---|
| **Confirmed** | The six Master PRD features P-F01–P-F06 are functional groups (**epics**); each may be decomposed into smaller, independently demonstrable and testable **submission features** without changing the Master PRD | TA guidance, confirmed by Lior 19 Dec 2026 |
| **Confirmed** | Three features per **group** per submission week; target one per student per week | same |
| **Confirmed** | Six features already submitted; never count submitted functionality twice | same |
| **Confirmed** | 20–26 Dec 2026 is submission-free | same |
| **Confirmed** | Every new submission feature has its own 15-section Feature PRD (D-41) and traces to its parent epic or to shared infrastructure | same |
| **Confirmed** | Backend integration of a capability counts as a standalone feature; shared infrastructure's backend integration is the submission feature **INF.1** | same; Lior 19 Dec 2026 |
| **Confirmed** | Login, registration and password recovery together are **one** authentication feature | same |
| **Confirmed** | **Submission dates never restrict earlier implementation.** Work starts as soon as its prerequisites exist and its Feature PRD is approved; parallel development and early completion are encouraged. A feature's academic slot only fixes when it is *submitted* | Lior 19 Dec 2026 (#73) |
| **Confirmed** | Every Must requirement is implemented and integrated by **22 Jan 2027**; 25–31 Jan stays free as contingency | Lior 19 Dec 2026 (#73) |
| Assumption | Remaining submission weeks: 27 Dec–2 Jan, 3–9 Jan, 10–16 Jan, 17–23 Jan (4 weeks → 12 slots) | verify against each course announcement |
| Assumption | The six submitted features are the 15 Dec slices: P-F01.1, P-F02.1, P-F03.1, P-F05.1, P-F06.1 (local code) and P-F04 (Feature PRD only, no functionality, so no P-F04 functionality is used up) | repository evidence; confirm with the TA if P-F04 matters |
| Assumption | Using a capability for integration before its own submission week (for example authentication used by W2 features before P-F01.2 is submitted in W3) is allowed, as long as each feature's PRD and demo claim only its own new behaviour | Lior's decision (#73); confirm with the TA |
| Assumption | Submissions are demos of released builds from `main` | team convention |

## 1. Hierarchy

| Level | What it is | GitHub representation | Academic? |
|---|---|---|---|
| **Epic** | Master PRD feature group P-F01–P-F06, plus **INF** (shared infrastructure) | parent issue, label `epic` | no (the Master PRD is unchanged) |
| **Submission feature** | `P-F0x.n` or `INF.1`: small, independently demonstrable and testable; own 15-section Feature PRD `docs/features/<id>-<slug>.md` naming its parent epic and the FRs/NFRs it covers | sub-issue of its epic, label `feature`, Project field Submission status | **yes**, exactly these |
| **Implementation task** | one PR-sized unit (≤ 2 days): migration, RPC + pgTAP, adapter, screen wiring, Feature PRD | sub-issue of its feature (or of INF), label `task` | no |
| **Technical subtask** | a step inside a task (enum mapper, fixture update, refactor) | checklist in the task issue | no |

## 2. Already submitted (15 Dec 2026) — not counted again

| Id | Feature | Parent | Owner |
|---|---|---|---|
| P-F01.1 | Local account: sign-up, sign-in, sign-out, session restore | P-F01 | Lior |
| P-F02.1 | Local permissions: one-time and recurring (time zone/DST), limit, suspend/resume/cancel, status, list and details | P-F02 | Daniel |
| P-F03.1 | Local sharing: share sheet, copy, QR code (demo token) | P-F03 | Avishag |
| P-F04 | Feature PRD only (no functionality submitted) | P-F04 | Daniel |
| P-F05.1 | Local activity history with filters, simulated entries, in-app entry notification, local switch | P-F05 | Avishag |
| P-F06.1 | Offline draft parser, S-13 input, draft list/editor, hand-off to S-03 | P-F06 | Lior |

## 3. Submission features (complete remaining Master PRD scope)

Size S ≈ 2–3 days, M ≈ 4–5 days. "Must" is the Master PRD priority of the scope covered (NFRs count as Must, §7.2). "Must by" is the latest integration date on `develop`; implementation may finish earlier.

| Id | Submission feature | Parent | FRs / NFRs | Prio | Owner | Depends on | Size | Must by |
|---|---|---|---|---|---|---|---|---|
| **INF.1** | Backend integration: the app connected to Supabase (D-69 build-time selection, production startup guard, seeded demo environment, error/enum registry, pgTAP required in CI); hosted project once D-70 is bound by D-74, otherwise the local stack; 15-minute restore drill (NFR-13), cold start ≤ 3 s (NFR-03) | INF | NFR-03, NFR-13, NFR-22; D-62, D-69, D-70 | Must | Lior | INF baseline | M | 1 Jan (local stack); hosted deployment and hosted restore drill dated in #79, ≤ 22 Jan |
| **P-F01.2** | Supabase authentication: registration, login, logout, persistent session and **password recovery** on the real backend (one auth feature); sign-out removes the device push token (NFR-08) | P-F01 | FR-01, reset (Could), NFR-08 | Must | Lior | INF baseline | M | 8 Jan |
| **P-F01.3** | Community membership: join with a community code (limit 5/h, NFR-06), Pending/Rejected states, administrator approval S-08 with the decision stored | P-F01 | FR-02, FR-05, NFR-20, NFR-06 (join code) | Must | Lior | P-F01.2, rate-limit infrastructure | M | 15 Jan |
| P-F01.4 | Server-enforced roles and community gates: role table on every server operation, gates from the setup script, active-gate selection | P-F01 | FR-03, FR-04, NFR-04 (server-side authorisation, no direct client writes; every server feature's PRD and pgTAP also prove it) | Must | Lior | P-F01.2 (helper in the INF baseline) | S | 15 Jan |
| **P-F02.2** | Server-backed one-time permissions: create with server validation and cumulative limit, list and details from the server on any device, offline cached list with mutations blocked | P-F02 | FR-06, FR-08 (limit stored), FR-14, NFR-12, NFR-14 | Must | Daniel | INF baseline, joint schema | M | 1 Jan |
| **P-F02.3** | Server permission lifecycle: suspend, resume, cancel and derived status enforced by the server | P-F02 | FR-10, FR-11, FR-13 | Must | Daniel | P-F02.2 | S | 15 Jan |
| P-F02.4 | Server-backed recurring permissions with `Asia/Jerusalem` windows and DST (**starts W3**, spreads Daniel's load) | P-F02 | FR-07 | Must | Daniel | P-F02.2 | M | 15 Jan |
| **P-F03.2** | Server-issued invitation links: one unguessable link per permission (D-64), idempotent create, owner-only retrieval from any device (D-65 Vault), real link in share and QR | P-F03 | FR-15, FR-16, FR-18 (real link), NFR-05 | Must | Avishag | INF baseline, joint schema, #36 vectors | M | 1 Jan |
| P-F03.3 | App Links: an invitation link opens the in-app invitation screen when the app is installed | P-F03 | FR-22 | Could | Avishag | P-F04.2 hosting | S–M | — |
| **P-F04.2** | Guest invitation page in the browser, no registration: community, gate, validity, current state, remaining openings, invalid/cancelled link states | P-F04 | FR-19, NFR-02, NFR-05, NFR-19 | Must | Daniel | P-F02.2, P-F03.2, hosting (D-68) | M | 8 Jan |
| **P-F04.3** | Gate opening: guest requests an opening; atomic server transaction (counter once per request id), simulated gate state, success and plain-language denial reasons; receipts written through the recording API | P-F04 | FR-20, FR-21, FR-24, FR-08 (increment), NFR-07, NFR-11, NFR-18 | Must | Daniel | P-F04.2, P-F02.3, P-F05.2 recording API | M | 22 Jan (internal target **Tue 19 Jan**, so P-F04.4/P-F04.5 keep float) |
| P-F04.4 | Live gate simulator S-10 for administrators (realtime state and last events) | P-F04 | FR-25, NFR-01(b) | Must | Daniel | P-F04.3 (the S-10 UI starts in W4 on P-F05.2 recorded events) | S–M | 22 Jan |
| P-F04.5 | Abuse protection in the guest and gate flows: RATE_LIMITED denials and summaries, trusted-IP rule. **Rate-limiting infrastructure (counters, limit checks, summary store) is INF (Lior), implemented by the Supabase Engineer (D-76)**; Daniel owns its integration in P-F04 | P-F04 | NFR-06, FR-21 (RATE_LIMITED), FR-26 summaries, D-68 | Must | Daniel (integration); Lior/INF (infrastructure) | P-F04.3, rate-limit infrastructure | S | 22 Jan |
| **P-F05.2** | Server activity log: E-08 append-only schema, recording API (server-side; the demo trigger is dev-only) and the resident's server-backed history with filters | P-F05 | FR-26 (schema, API, read), FR-27 | Must | Avishag | joint schema | M | 8 Jan |
| **P-F05.5** | Offline activity: cached history and recent activity on S-04, mutations blocked offline | P-F05 | NFR-14, FR-27 (S-04) | Must | Avishag | P-F05.2 | S | 15 Jan |
| **P-F05.3** | Push notification on a granted entry (FCM, device tokens, E-09) | P-F05 | FR-29 | Should | Avishag | P-F05.2 | M | — |
| P-F05.4 | Notification preferences on the server: per-permission switch (S-03/S-04, coordinated with Daniel) and global switch S-12 applied by the push sender | P-F05 | FR-29 (switches), D-66 | Should | Avishag | P-F05.3 | S | — |
| **P-F06.2** | AI drafts with Gemini through the Supabase Edge Function `ai-draft` (D-75): Hebrew/English free text to a structured draft, data-use notice, review in S-03 (save path owned by Daniel, D-48). **Development starts W2 in parallel**; submitted W5 | P-F06 | FR-35, FR-41 | Must | Lior | INF baseline (`require_approved_member`); INF.1 and D-74 (as amended by D-77) for the hosted project; Gemini key without billing, free-tier limits and region check (#111, Lior only); Edge Function `ai-draft` (#113); NFR-21 architecture decision #74 (**decided 19 Dec 2026: D-75**) | M | 22 Jan |
| P-F06.3 | AI usage protection: caps, kill switch, 8-second timeout and graceful manual fallback | P-F06 | FR-42, NFR-21 | Must | Lior | P-F06.2; atomic quota and kill switch, `consume_ai_quota()` (#112); decision #74 (**decided 19 Dec 2026: D-75**) | S | 22 Jan |

**Bold** = planned for a submission week (12). The other seven are the **reserve backlog**. Five of them are **Must** (P-F01.4, P-F02.4, P-F04.4, P-F04.5, P-F06.3): they are **mandatory implementation scope** with the "Must by" date above, whether or not they are ever submitted; each is submitted only as its own feature, once, if a slot opens. P-F05.4 (Should) and P-F03.3 (Could) are pulled only if a slot opens.

FR-26 split (no double counting): P-F05.2 = E-08 schema, recording API and read; P-F04.3 = writes receipts; P-F04.5 = rate-limit summaries.

## 4. Weekly plan (12 submission slots; implementation runs ahead of submission)

| Week | Lior | Daniel | Avishag |
|---|---|---|---|
| **W1 20–26 Dec** (free) | **Supabase connectivity and authentication first:** INF baseline migration (on `develop` by Tue 29 Dec at the latest), app connected to Supabase, seed with UUIDs, error/enum registry; Supabase auth adapter available for integration; PRDs INF.1, P-F01.2, P-F06.2 | PRD P-F02.2; joint schema (permissions) | PRDs P-F03.2, P-F05.2; joint schema (E-08, E-09, switches); recording-API contract with Daniel |
| **W2 27 Dec–2 Jan** | **INF.1** backend integration; auth completed (password recovery); Gemini development starts in parallel | **P-F02.2** server one-time permissions | **P-F03.2** server invitation links |
| **W3 3–9 Jan** | **P-F01.2** Supabase authentication (incl. password recovery) | **P-F04.2** guest invitation page; P-F02.4 starts | **P-F05.2** server activity log and history |
| **W4 10–16 Jan** | **P-F01.3** join community + admin approval; P-F01.4 by 15 Jan; rate-limit infrastructure (Supabase Engineer, D-76) by 12 Jan | **P-F02.3** server lifecycle and derived status; P-F02.4 by 15 Jan; P-F04.4 S-10 UI starts on recorded events | **P-F05.5** offline activity |
| **W5 17–23 Jan** | **P-F06.2** Gemini AI drafts; P-F06.3 by 22 Jan | **P-F04.3** gate opening (internal target Tue 19 Jan); P-F04.4 and P-F04.5 integration by 22 Jan | **P-F05.3** push on entry |
| 22 Jan | all Must scope integrated on `develop` | | |
| 24 Jan | `v1.0.0` | | |
| Buffer 25–31 Jan | contingency only; reserve submissions only if the course opens slots | | |

Early completion is encouraged: a student who finishes a feature early starts the next feature of their own epics whose PRD is approved, never another owner's feature (D-57).

## 5. Dependencies and critical path

```
#35 → INF baseline + Supabase connectivity (W1) ─┬→ auth adapter (W1, for integration) ─┬→ P-F02.2 (W2) → P-F04.2 (W3) → P-F02.3 (W4) → P-F04.3 (W5) → P-F04.4, P-F04.5 (22 Jan)
                                                  │                                       └→ P-F03.2 (W2) ──┘
                                                  ├→ joint schema → P-F05.2 (W3) → P-F05.5 (W4), P-F05.3 (W5); P-F05.2 recording API → P-F04.3
                                                  ├→ INF.1 (W2) ; hosted part needs D-70 bound by D-74 (#40, #98)
                                                  └→ rate-limit infrastructure (12 Jan) → P-F01.3 join limit, P-F04.5
P-F01.2 (W3) → P-F01.3 (W4); P-F01.2 → P-F01.4 (15 Jan; the membership helper is already in the INF baseline)
#111 Gemini key and free-tier checks → #113 `ai-draft` + #112 `consume_ai_quota()` → P-F06.2 development (W2–W5) → P-F06.3 (22 Jan); #74 decided (D-75)
P-F02.2 → P-F02.4 (W3–W4)
```

**Critical path:** #35 → INF baseline and Supabase connectivity → auth adapter → P-F02.2 → P-F04.2 → P-F02.3 → P-F04.3 (internal target 19 Jan) → P-F04.4/P-F04.5 by 22 Jan. **Parallel:** Gemini development from W2; P-F03.2 and P-F05.2 against the agreed joint schema and recording-API contract; P-F02.4 from W3.

## 6. Cadence and release candidates

Feature PRD approved by the Sunday before its week (earlier when implementation starts earlier) · PRs to `develop` by Thursday · Wednesday integration check (Project Director) · Friday release candidate on `main` if eligible · submission from the released build.

**Release strategy (D-86, 23 Dec 2026).** Features of later weeks may be developed in parallel and merged into `develop`, each after its Feature PRD is approved. Of the submission features, `main` gets only those due in that week and their prerequisites, through a selective `release/v*` branch (operating model §5.2, including the migration-order rule). Governance, CI, infrastructure, docs and fixes are not limited this way. The five reserve Must features (§3) reach `main` by `v1.0.0` at the latest, in a release that Lior chooses. The next submission is **Wed 30 Dec 2026** (W2): INF.1 (Lior), P-F02.2 (Daniel), P-F03.2 (Avishag). Its release must be on `main` by that date, so W2 cannot wait for the Friday candidate. `v0.4.0` already carries INF.1 and the prerequisites; the two features follow in a `v0.4.x`. P-F01.2 authentication stays in W3.

| Week | Release | Submission features |
|---|---|---|
| W1 | `v0.3.0` | none (INF baseline, connectivity, auth adapter) |
| W2 | `v0.4.x` | INF.1 (in `v0.4.0`), P-F02.2, P-F03.2 |
| W3 | `v0.5.0` | P-F01.2, P-F04.2, P-F05.2 |
| W4 | `v0.6.0` | P-F01.3, P-F02.3, P-F05.5 |
| W5 | `v1.0.0-rc1` | P-F06.2, P-F04.3, P-F05.3 (end to end: invite → guest page → open → history → push) |
| 24 Jan | `v1.0.0` | all Must scope integrated by 22 Jan |

## 7. Contingency

| Trigger | Recovery |
|---|---|
| INF baseline or connectivity slips past 29 Dec | W2 features demo on the local Supabase stack with the joint schema; INF.1 demos the local integration and adds the hosted part when D-70/D-74 are effective |
| A planned feature is not demonstrable by Friday | submit a reserve feature of the same student that is ready (e.g. P-F01.4, P-F02.4), never two halves of one feature |
| P-F04.3 misses its 19 Jan internal target | P-F04.4 (S-10) continues on P-F05.2 recorded events and P-F04.5 integrates the INF limiter in the status lookup first; Daniel's development agent takes the remaining P-F04 tasks in parallel; the PD raises a scope decision to Lior on 19 Jan (what is integrated by 22 Jan, what moves to the buffer); P-F05.3 demos on recorded attempts |
| The course needs more than three features in a week | pull from the reserve backlog in dependency order |
| Remote deploy unavailable | demos on the local stack; the Supabase Engineer deploys through the `Supabase deploy` workflow (D-77) once Lior has configured it |

## 8. Cross-cutting Must NFRs

NFR-01/02/03/10/13/15/16/17 get an owner, a date ≤ 22 Jan and the evidence to collect in the NFR verification plan (issue #79). **NFR-04** (server-side authorisation, no direct client writes) is Must by 15 Jan with P-F01.4 and is proven per server feature by its pgTAP (owner: each feature owner; baseline deny-by-default: Lior). **NFR-09** (privacy, data minimisation) is Must by 22 Jan: each Feature PRD lists the personal data it stores and why (owner: each feature owner); Lior checks it in #79. Feature owners own their screens (RTL, accessibility); Lior owns measurements, the restore drill and the usability test (n ≥ 5).
