# Porta delivery plan to 24 Jan 2027

Status: approved direction (Lior, 19 Dec 2026). Submission-feature ids and content are planning proposals until each Feature PRD is approved (D-61). Internal completion **Sun 24 Jan 2027**; contingency **25–31 Jan**. Weeks run Sunday–Saturday (Israel).

## 0. Confirmed requirements vs planning assumptions

| | Item | Source |
|---|---|---|
| **Confirmed** | The six Master PRD features P-F01–P-F06 are functional groups (**epics**); each may be decomposed into smaller, independently demonstrable and testable **submission features** without changing the Master PRD | TA guidance, confirmed by Lior 19 Dec 2026 |
| **Confirmed** | Three features per **group** per submission week; target one per student per week | same |
| **Confirmed** | Six features already submitted; never count submitted functionality twice | same |
| **Confirmed** | 20–26 Dec 2026 is submission-free | same |
| **Confirmed** | Every new submission feature has its own 15-section Feature PRD (D-41) and traces to its parent epic or to shared infrastructure | same |
| **Confirmed** | Backend integration of a capability counts as a standalone feature | same |
| **Confirmed** | Login, registration and password recovery together are **one** authentication feature | same |
| Assumption | Remaining submission weeks: 27 Dec–2 Jan, 3–9 Jan, 10–16 Jan, 17–23 Jan (4 weeks → 12 slots) | verify against each course announcement |
| Assumption | The six submitted features are the 15 Dec slices: P-F01.1, P-F02.1, P-F03.1, P-F05.1, P-F06.1 (local code) and P-F04 (Feature PRD only, no functionality, so no P-F04 functionality is used up) | repository evidence; confirm with the TA if P-F04 matters |
| Assumption | Submissions are demos of released builds from `main` | team convention |

## 1. Hierarchy

| Level | What it is | GitHub representation | Academic? |
|---|---|---|---|
| **Epic** | Master PRD feature group P-F01–P-F06, plus **INF** (shared infrastructure) | parent issue, label `epic` | no (the Master PRD is unchanged) |
| **Submission feature** | `P-F0x.n`: small, independently demonstrable and testable; own 15-section Feature PRD `docs/features/P-F0x.n-<slug>.md` naming its parent epic and the FRs it covers | sub-issue of its epic, label `feature`, Project field Submission status | **yes**, exactly these |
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

## 3. Candidate submission features (complete remaining Master PRD scope)

Size S ≈ 2–3 days, M ≈ 4–5 days. "Must" is the Master PRD priority of the scope covered.

| Id | Submission feature | Parent | FRs | Prio | Owner | Depends on | Size |
|---|---|---|---|---|---|---|---|
| **P-F01.2** | Supabase authentication: registration, login, logout, persistent session and **password recovery** on the real backend (one auth feature) | P-F01 | FR-01, reset (Could) | Must | Lior | INF baseline | M |
| **P-F01.3** | Community membership: join with a community code, Pending/Rejected states, and administrator approval S-08 with the decision stored | P-F01 | FR-02, FR-05 | Must | Lior | P-F01.2 | M |
| P-F01.4 | Server-enforced roles and community gates: role table on every server operation, gates from the setup script, active-gate selection | P-F01 | FR-03, FR-04 | Must | Lior | P-F01.3 | S |
| **P-F02.2** | Server-backed one-time permissions: create with server validation and cumulative limit, list and details from the server on any device | P-F02 | FR-06, FR-08, FR-14 | Must | Daniel | INF baseline, joint schema | M |
| **P-F02.3** | Server permission lifecycle: suspend, resume, cancel and derived status enforced by the server | P-F02 | FR-10, FR-11, FR-13 | Must | Daniel | P-F02.2 | S |
| P-F02.4 | Server-backed recurring permissions with `Asia/Jerusalem` windows and DST | P-F02 | FR-07 | Must | Daniel | P-F02.2 | M |
| **P-F03.2** | Server-issued invitation links: one unguessable link per permission (D-64), owner-only retrieval from any device (D-65 Vault), real link in share and QR | P-F03 | FR-15, FR-16/18 (real link) | Must | Avishag | INF baseline, joint schema, #36 vectors | M |
| P-F03.3 | App Links: an invitation link opens the in-app invitation screen when the app is installed | P-F03 | FR-22 | Could | Avishag | P-F04.2 hosting | S–M |
| **P-F04.2** | Guest invitation page in the browser, no registration: community, gate, validity, current state, remaining openings, invalid/cancelled link states | P-F04 | FR-19 | Must | Daniel | P-F02.2, P-F03.2, hosting (D-68) | M |
| **P-F04.3** | Gate opening: guest requests an opening; atomic server transaction, simulated gate state, success and plain-language denial reasons | P-F04 | FR-20, FR-21, FR-24 | Must | Daniel | P-F04.2, P-F05.2 recording API | M |
| P-F04.4 | Live gate simulator S-10 for administrators (realtime state and last events) | P-F04 | FR-25 | Must | Daniel | P-F04.3 | S–M |
| P-F04.5 | Abuse protection: rate limits, RATE_LIMITED summaries, trusted-IP rule | P-F04 | FR-20/21/26 (rate parts), D-68 | Must | Daniel | P-F04.3 | S |
| **P-F05.2** | Server activity log: every attempt recorded (E-08 with summaries) and the resident's server-backed history with filters | P-F05 | FR-26, FR-27 | Must | Avishag | joint schema | M |
| **P-F05.3** | Push notification on a granted entry (FCM, device tokens, E-09) | P-F05 | FR-29 | Should | Avishag | P-F05.2 | M |
| **P-F05.4** | Notification preferences on the server: per-permission switch on S-03 and global switch S-12 applied by the push sender | P-F05 | FR-29 (switches), D-66 | Should | Avishag | P-F05.3 | S |
| P-F05.5 | Recent activity on the permission details screen and offline-cached history | P-F05 | FR-27 (S-04), NFR | Should | Avishag | P-F05.2 | S |
| **P-F06.2** | AI drafts with Gemini through Firebase AI Logic: Hebrew/English free text to a structured draft, data-use notice, review in S-03 | P-F06 | FR-35, FR-41 | Must | Lior | Firebase Spark setup (no Supabase) | M |
| **P-F06.3** | AI usage protection: backend proxy caps, kill switch, 8-second timeout and graceful manual fallback | P-F06 | FR-42, P-F06 proxy Must | Must | Lior | P-F06.2 | S |

**Bold** = planned for a submission week (12). The other six are the **reserve backlog** (eligible, independently demonstrable, pulled in if a slot opens or a planned feature slips). INF is never a submission feature by itself; its work appears as implementation tasks.

## 4. Weekly plan (12 slots)

| Week | Lior | Daniel | Avishag |
|---|---|---|---|
| **W1 20–26 Dec** (free) | INF tasks: baseline migration, seed with UUIDs, error-code and enum registry; PRDs P-F06.2, P-F01.2 | PRD P-F02.2; joint schema task (permissions) | PRDs P-F03.2, P-F05.2; joint schema task (E-08, E-09, switches); recording-API contract with Daniel |
| **W2 27 Dec–2 Jan** | **P-F06.2** Gemini AI drafts | **P-F02.2** server one-time permissions | **P-F03.2** server invitation links |
| **W3 3–9 Jan** | **P-F01.2** Supabase authentication (incl. password recovery) | **P-F04.2** guest invitation page | **P-F05.2** server activity log and history |
| **W4 10–16 Jan** | **P-F01.3** join community + admin approval | **P-F04.3** gate opening | **P-F05.3** push on entry |
| **W5 17–23 Jan** | **P-F06.3** AI usage protection | **P-F02.3** server lifecycle and derived status | **P-F05.4** server notification preferences |
| 24 Jan | `v1.0.0` | | |
| Buffer 25–31 Jan | reserve: P-F01.4 | reserve: P-F04.4, P-F02.4, P-F04.5 | reserve: P-F05.5, P-F03.3 |

**v1.0 completeness vs academic slots.** Some Must scope sits in the reserve (P-F01.4, P-F02.4, P-F04.4, P-F04.5). Their **implementation** may land earlier as tasks inside planned features (e.g. role checks inside P-F01.3; derived status used by P-F04.3), but they are **submitted** only as their own feature, once. Daniel carries the most Must scope (risk R-21): pull P-F04.4 into W5 as a second item if P-F02.3 is ready early, and keep P-F02.4 for the buffer.

## 5. Dependencies and critical path

```
#35 → INF baseline (develop by Tue 29 Dec) ─┬→ joint schema ─┬→ P-F02.2 → P-F04.2 → P-F04.3 → (P-F04.4, P-F04.5)
                                             │                ├→ P-F03.2 ──┘        ↑ recording API
                                             │                └→ P-F05.2 ───────────┘ → P-F05.3 → P-F05.4
                                             └→ P-F01.2 → P-F01.3 → (P-F01.4)
Firebase Spark → P-F06.2 → P-F06.3     (independent of Supabase)
P-F02.2 → P-F02.3, (P-F02.4)
```

**Critical path:** #35 → INF baseline → joint schema → P-F02.2 → P-F04.2 → P-F04.3. **Parallel:** P-F06.2 needs no Supabase; P-F03.2 and P-F05.2 build against the agreed joint schema and the recording-API contract while P-F02.2 is in progress; P-F05.2 demos recorded attempts from its own recording API before P-F04.3 calls it.

## 6. Cadence and release candidates

Feature PRD approved by the Sunday before its week · PRs to `develop` by Thursday · Wednesday integration check (Project Director) · Friday release candidate on `main` if eligible · submission from the released build.

| Week | Release | Submission features |
|---|---|---|
| W1 | `v0.3.0` | none (INF baseline) |
| W2 | `v0.4.0` | P-F06.2, P-F02.2, P-F03.2 |
| W3 | `v0.5.0` | P-F01.2, P-F04.2, P-F05.2 |
| W4 | `v0.6.0` | P-F01.3, P-F04.3, P-F05.3 (end to end: invite → guest page → open → history → push) |
| W5 | `v1.0.0-rc1` | P-F06.3, P-F02.3, P-F05.4 |
| 24 Jan | `v1.0.0` | |

## 7. Contingency

| Trigger | Recovery |
|---|---|
| INF baseline slips past 29 Dec | W2 features demo on the local Supabase stack with the joint schema; P-F01.2 stays W3 |
| A planned feature is not demonstrable by Friday | submit a reserve feature of the same student that is ready (e.g. P-F05.5, P-F01.4), never two halves of one feature |
| P-F04.3 slips | P-F05.3 demos on recorded attempts from P-F05.2; P-F04.3 moves to W5 and P-F02.3 to the buffer |
| The course needs more than three features in a week | pull from the reserve backlog in dependency order |
| Remote deploy unavailable | demos on the local stack; the laptop DB engineer deploys when available |
