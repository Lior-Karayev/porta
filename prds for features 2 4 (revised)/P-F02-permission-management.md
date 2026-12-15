# P-F02 — Permission management

> Feature PRD with the Master PRD's 15 section headings (D-41, `FEATURE_PRD_TEMPLATE.md`). It cites Master PRD v2.2 (`docs/prd/`) by ID instead of copying it. If this document and the Master PRD disagree, the Master PRD wins until a decision changes both.
>
> **Revision 2 (15 Dec 2026)** replaces revision 1 (a PDF). It answers the requirements review of this PR, which compared it with `main` at `a499dca`. The PR description maps every review item to the section that answers it. Proposed decisions are in §15.3. None of them is Confirmed until Lior merges this PR.

| Field | Value |
|---|---|
| Feature ID | P-F02 |
| Feature title | Permission management |
| Old feature IDs covered | F-01–F-04 (Master PRD §7.1, §7.6) |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `DRAFT`, revision 2. **On hold under D-45** (SPRINT_PLAN §10, Revision 1: S2-04–S2-06 "On hold, not cancelled"). Implementation starts only after Lior lifts D-45 for P-F02 (PD-F02-1), Q-18 is recorded, and this PRD is approved |
| Approval | Written by the feature owner, reviewed by at least one other contributor, and merged by Lior (SPRINT_PLAN §2; `AGENTS.md` §4.1 rule 4) |
| Feature owner | **Daniel Benfusi (A)**, as agreed within the team. **Not recorded yet: Q-18 is still open.** Until Lior records the outcome in `CONTRIBUTORS.md` and the decision log, D-39 applies, and P-F02 belongs to Daniel and Avishag together |
| GitHub Issues | None yet (`CONTRIBUTORS.md`, "Current GitHub Issues") |
| Last updated | 2026-12-15 |

---

## 1. Project Details and Team Members

P-F02 — Permission management. Old feature IDs covered: F-01 to F-04 (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Daniel Benfusi (A), pending Q-18 | Builds the feature end to end (D-39):<br>• the domain model and the `PermissionRepository` contract extension (§11.2)<br>• the local repository (§11.3)<br>• screens S-02, S-03 and S-04<br>• the P-F06 hand-off (§8.3)<br>• tests<br>• later, the backend adapter, database function and row-level rules (after Q-09)<br>Keeps this PRD current | Claude Code |
| Contributing developer | None assigned (Q-18) | If the Q-18 outcome gives Avishag Yonatan (B) a part of P-F02 (for example the backend adapter), it is recorded here | — |
| Reviewer and merger | Lior Karayev (C) | Reviews and merges every PR of this feature at any tier (`AGENTS.md` §4.1 rule 4). Builds no P-F02 code (D-39; D-54 is superseded) | — |

Revision 1 split the work by technology layer (A Flutter, B backend, C integration; D-24). That split is superseded by D-39 and is no longer used here.

---

## 2. Product Summary and Vision

P-F02 lets an approved resident:

- create **one-time** and **recurring** guest permissions, each limited by time and by a cumulative opening count (FR-06–FR-08);
- see them in a filtered list with details;
- suspend, resume or cancel them (FR-10, FR-11, FR-13, FR-14).

It also turns a saved P-F06 draft into a real permission through the same form and validation (FR-41, D-48).

It is the core of Porta's first differentiator: date range, weekly days and hours, and an opening limit together (Master PRD §2, §5).

---

## 3. Problem and Need

Master PRD §3 describes the problem. Residents must be present when visitors arrive, or they hand out permanent access (codes, remotes, phone lists) that cannot be limited to a visit or a number of uses, and is often never revoked. P-F02 replaces that with access that ends by itself: by date, by count, or when it is cancelled. No user research has been done yet; the Sprint 4 validation round (Q-02) checks the defaults of 2 and 20 openings (A-09).

---

## 4. Target Audience and User Types

From the Master PRD §4 role table. The server enforces every row (FR-03).

| User type | May | May not |
|---|---|---|
| Resident (approved) | Create one-time and recurring permissions (manually or from their own P-F06 draft). List, filter and open their own permissions. Suspend, resume and cancel them | See or change other residents' permissions. Edit a saved permission (D-29, Proposed: cancel and create a new one). Change the counter or the stored status |
| Pending, rejected or **removed** user | Nothing in P-F02 | Any P-F02 operation, including suspend and cancel. Every call returns `permission-not-allowed` (PD-F02-8; AC-10.2, AC-10.6) |
| Community administrator | Nothing on residents' permissions | Create, change or read residents' permissions or invitation links. Whether an administrator may create permissions for their own guests is open (OQ-F02-1) |
| Guest | Nothing in P-F02. P-F04 shows them the status, window and remaining openings defined here | Any change to a permission |
| System | Increase `usedOpenings` by 1 on a grant, only inside P-F04's gate-open transaction (FR-08, FR-20) | Decrease or reset the counter |

---

## 5. Existing Solutions and Differentiation

Master PRD §5: none of the reviewed products documents recurring weekly days and hours or a total opening limit per permission. Porta combines both with a time window, and lets the resident grant and revoke without an administrator.

---

## 6. Goals and Success Metrics

| Goal | Success metric for P-F02 |
|---|---|
| G1 | 100% of the P-F02 acceptance criteria in §9 pass in the scripted acceptance run. Master and new criteria count alike |
| G2 | The P-F02 checks of Master Diagram 3 (2, 3, 5, 6, 7 and 9) are in the gate-validation suite, with 0 incorrect grants. Measured when P-F04 exists |
| G3 | A test participant creates a recurring permission and shares its link in a median of ≤ 90 s, n ≥ 5 (Sprint 4). Needs P-F03 sharing |
| G6 | 0 open critical or high findings on the P-F02 server operations and row-level rules |
| Local slice | On the demo build, the owner demonstrates 6 of 6 behaviours: create, list with filters, details, suspend → resume, cancel, and draft → permission |

---

## 7. Product Scope and Prioritization

Milestone: **M2 (Porta v1.0, 30 Jan 2027, proposed)**. The original plan had all of this in Sprint 2 (S2-04–S2-06). D-45 put those tasks on hold, so the slices below are a **proposal for sprint planning**. They are not dates the team has agreed.

| Item | Priority | Sprint slice or later (sprint) |
|---|---|---|
| `PermissionRepository` contract extension and domain model (§11.2) | Must | S2 slice, if D-45 is lifted for P-F02 (PD-F02-1) |
| Local `PermissionRepository` behind the demo-only guard (D-53, PD-F02-3) | Must | S2 slice |
| One-time permission on S-03, validated with `PermissionLimits` (FR-06) | Must | S2 slice |
| Derived status (FR-13), computed for display from the injected `Clock` | Must | S2 slice |
| List with filters S-02 and details S-04 (FR-14) | Must | S2 slice |
| Suspend, resume and cancel (FR-10, FR-11) | Must | S2 slice |
| P-F06 draft → one-time permission (AC-13.7, step 1; §8.3) | Must (FR-41) | S2 slice |
| Recurring permissions, DST handling, recurring drafts (FR-07) | Must | Later: S3 |
| `notifyOnEntry` preference on S-03 and S-04 (FR-29) | Should | Later: S3, with P-F05 |
| Backend adapter: create and lifecycle as server functions, row-level rules, unique `(resident, createRequestId)`, status from the server clock (NFR-04, NFR-12) | Must | Later: after Q-09 (earliest S3) |
| S-05 share sheet after create (AC-13.7, step 2) | Must | Later: with P-F03 |
| Counter increases on grants | Must | Not P-F02: P-F04 (FR-20) |

**Out of scope:**

- Editing a saved permission, link regeneration, and more than one gate per permission (D-29, Proposed).
- Overnight windows (Q-08: same-day windows only).
- Creating or changing permissions on behalf of another resident.
- Tokens and links (P-F03).
- Opening the gate (P-F04).
- Group permissions (F-12).

---

## 8. Functional Requirements

| FR | Summary (full text: Master PRD §8.2) | Priority | Slice |
|---|---|---|---|
| FR-06 | One-time permission: guest name 1–60 characters, one active gate, start and end instants at most 7 days apart with the end in the future, 1–20 openings (default 2) | Must | S2 |
| FR-07 | Recurring permission: inclusive date range of up to 365 days, one or more weekdays, one same-day window (start-inclusive, end-exclusive), 1–500 openings (default 20). Evaluated in the community time zone | Must | S3 |
| FR-08 | The opening limit is cumulative over the permission's life and never resets. Only grants count | Must | Rule in S2; counting in P-F04 |
| FR-10 | Suspend an active or scheduled permission; resume a suspended one. Resuming re-derives the status and resets nothing | Must | S2 |
| FR-11 | Cancel after confirmation. Permanent; a repeated cancel changes nothing | Must | S2 |
| FR-13 | Derived status. Stored: ACTIVE, SUSPENDED, CANCELLED. Derived: SCHEDULED, EXPIRED, EXHAUSTED. Precedence (Master Diagram 2): cancelled → suspended → expired → exhausted → scheduled → active | Must | S2 |
| FR-14 | Own list with guest, type, status, gate, next window and remaining openings. Filters: Active (active and scheduled), Suspended, Ended (expired, exhausted, cancelled). Empty state. Opens S-04 | Must | S2 |
| FR-41 (P-F06) | A draft is reviewed in the regular form and saved through the same validation | Must | S2 (one-time), S3 (recurring) |

### 8.1 Rules that make the requirements precise

These rules implement the FRs above; they add no new requirement. The **PD-F02** items close questions left open in revision 1 and become decisions only when Lior merges this PR (§15.3).

| ID | Rule | Source |
|---|---|---|
| FD-02.01 | **Who may act.** Every operation in §11.2 requires a signed-in user with membership `APPROVED`, acting on their own permissions. That includes suspend and cancel. Otherwise it fails with `permission-not-allowed` and nothing changes. The owner and community come from the session, never from the input. Another resident's permission ID gives `permission-not-found`, so the server does not reveal that it exists | FR-03, AC-10.2, AC-10.6, PD-F02-8 |
| FD-02.02 | **One set of limits.** The validator and the local repository read `PermissionLimits` (`lib/core/rules/permission_limits.dart`). It is the single source of the numbers in the app, and P-F06's sanitiser reads it too. The backend later enforces the same numbers on its own; the app's checks are advisory | NFR-04, architecture §3.1, §7 |
| FD-02.03 | **Form defaults.** On the manual form, the only active gate is pre-selected when the community has exactly one. The limit is 2 (one-time) or 20 (recurring). A draft gets no defaults: every field that is `null` in the draft stays empty as "please choose" | FR-06, FR-07, FR-41, S-03 |
| FD-02.04 | **One-time validation.**<br>• Guest name: 1–60 characters after trimming.<br>• Gate: active in the caller's community.<br>• End after start.<br>• **End − start ≤ 168 hours of elapsed time** (`Duration(days: 7)`; PD-F02-4).<br>• End later than now.<br>• The start may already have passed.<br>• Limit: a whole number from 1 to 20. | FR-06, `validateNewOneTimePermission` (architecture §3.5) |
| FD-02.05 | **Recurring validation.**<br>• Guest name and gate: as FD-02.04.<br>• First date ≤ last date, at most 365 dates including both ends.<br>• At least one weekday.<br>• Start time before end time on the same day.<br>• Limit: 1–500.<br>• **At least one window falls inside the range, and the last window ends after now** (PD-F02-5).<br>• `daysOfWeek` uses `DateTime.monday` (1) to `DateTime.sunday` (7), the same as P-F06's `Draft`. The Sunday-to-Saturday chip order on S-03 is display only. | FR-07, Q-08, `Draft.daysOfWeek` |
| FD-02.06 | **Local time to instant.**<br>• The resident enters wall-clock times in the community time zone (E-01 `timeZone`; seed: `Asia/Jerusalem`). Draft date-times are wall-clock values too.<br>• P-F02 converts one-time start and end to instants in the app, with an IANA time-zone library (§11.4), **before** calling the repository. The repository and the backend receive instants (architecture §3.5, PD-F02-10).<br>• A local time that does not exist (clocks jump forward) is a field error and is not sent.<br>• A local time that occurs twice is converted to its first occurrence.<br>• Recurring dates and times are sent and stored as local values. The server evaluates them in the community time zone. | FR-06, FR-07, R-07 |
| FD-02.07 | **Idempotent create.**<br>• The form creates one `clientRequestId` (`newClientRequestId()`) when it opens and sends it on every retry. A repeat returns the first result.<br>• For a draft, the request ID is the draft's ID (PD-F02-12), so converting the same draft twice still creates one permission.<br>• A new permission is stored as `ACTIVE` with `usedOpenings = 0`. | FR-16, AC-01.5, architecture §3.5, §7 |
| FD-02.08 | **Derived status and the meaning of start and end** (PD-F02-5, PD-F02-6).<br>• **One-time:** start = `validFrom`, end = `validUntil`. The end is inclusive, as in Master Diagram 3 check 6 ("now is not after the end"): at exactly `validUntil` the permission is still valid, and after it, it is `EXPIRED`.<br>• **Recurring:** start = the start of the **first window**, meaning the first selected weekday on or after the first date, at the start time. End = the end of the **last window**, meaning the last selected weekday on or before the last date, at the end time. It is **not** 24:00 on the last date: once the last window has closed, the permission is `EXPIRED` and no longer "active with no next window".<br>• Status in precedence order: `CANCELLED` → `SUSPENDED` → `EXPIRED` (now after end) → `EXHAUSTED` (used = limit) → `SCHEDULED` (now before start) → `ACTIVE`.<br>• In the local slice, display uses the injected `Clock`. With the backend, the server clock decides, and the app shows what the server returns. | FR-13, Master Diagram 2, NFR-12 |
| FD-02.09 | **Remaining openings and next window.** Remaining = limit − used, never below 0 (`Permission.remainingOpenings`). The next window is the open window now, or else the next one that starts inside the validity period. Suspended and ended permissions show no next window | FR-14, FR-19 |
| FD-02.10 | **Lifecycle transitions** (PD-F02-7).<br>• Suspend is accepted when the derived status is `ACTIVE` or `SCHEDULED`.<br>• Resume is accepted when the stored status is `SUSPENDED`. It sets `ACTIVE`; the window and the counter stay as they were.<br>• Cancel is accepted from any status, after the confirmation dialog.<br>• **A request whose target stored status is already the current stored status returns success and changes nothing:** suspend on suspended, resume on active, cancel on cancelled.<br>• Any other request fails with `permission-invalid-transition` and changes nothing.<br>• With the backend, each action locks the permission row, so a concurrent gate-open request sees either the old state or the new one. | FR-10, FR-11, AC-04.2, S-04 |
| FD-02.11 | **The counter and the status belong to the server.** The app never writes `usedOpenings` or `storedStatus`. With the backend, row-level rules deny those writes, and only the server functions change them | FR-08, NFR-04 |
| FD-02.12 | **List.** Only the caller's permissions, **newest first** (`listMyPermissions`, architecture §3.5). The filter opens on Active. Filters map to derived status as in FR-14 | FR-14 |
| FD-02.13 | **No editing.** No operation changes guest, gate, dates, days, hours or limit after saving. The only changes are suspend, resume, cancel and `notifyOnEntry`, which is a preference (FR-29) | FR-11, D-29 (Proposed) |
| FD-02.14 | **Offline.** Cached list and details are read-only, with the banner "Offline: last updated hh:mm". Create, suspend, resume and cancel are blocked with a message, the entered data is kept, and Retry is offered. The status shown changes only after a confirmed result | NFR-14, AC-01.4, AC-03.2 |
| FD-02.15 | **Later changes to the gate or membership.** An inactive gate leaves the permission unchanged, and P-F04 denies requests with `GATE_INACTIVE`. A `REMOVED` owner's permissions are denied with `SUSPENDED` (Master Diagram 3, check 4). The removed owner can no longer call any P-F02 operation (FD-02.01) | FR-04, FR-05, AC-10.6 |

### 8.2 Notifications default

`notifyOnEntry` defaults to **on**, as FR-29 says ("default on"). The architecture proposal (§3.5, `notifyOnEntry = false`) is corrected to `true` in the contract PR (PD-F02-11). The Master PRD wins.

### 8.3 P-F06 hand-off: from draft to permission

P-F06 owns drafts (D-48). P-F02 owns the conversion (integration guide §4.2; P-F06 AC-13.7). Flow:

1. The Draft editor (S-13b, P-F06) shows "Create permission" **only when a P-F02 provider is registered** in the composition (AC-13.23 stays true without P-F02). It shows it only for a **complete** draft; an incomplete draft cannot be converted (AC-13.4).
2. S-03 opens with the route parameter `draftId`. It loads the draft with `DraftRepository.get(id:, ownerUserId:)`. A missing draft, or one owned by someone else, shows "This draft no longer exists" and a blank form.
3. **Answer to OQ-F06-5 (PD-F02-13):** a mapper in `permissions/` fills S-03 from `Draft`. The F06 draft editor does not become S-03. `permissions/` imports `ai_draft/domain/`, never the other way round.
4. **Gate:** `Draft.gateName` is matched to `GateRepository.listActiveGates(communityId)` by **exact name**. Names are unique in a community (FR-04). If nothing matches (for example, the gate was made inactive after the draft was saved), the gate is left as "please choose".
5. **Times:** wall-clock values are converted to instants as in FD-02.06. A time that does not exist becomes a field error on S-03.
6. **`createdVia` (PD-F02-9):** stored values are **`FORM` and `AI_DRAFT`** (Master E-04; architecture `PermissionCreatedVia.form` / `.aiDraft`). Draft source `GEMINI` or `LOCAL_ENGINE` gives `AI_DRAFT`. Source `MANUAL` gives `FORM`. P-F06 AC-13.7 and §11.4 say "MANUAL" for the stored value; that is a follow-up for the P-F06 owner (Lior) to align with E-04.
7. **Save:** the request ID is the draft ID (FD-02.07). The repository validates as for manual input.
8. **After a successful create:** the draft is deleted with `DraftRepository.delete(id:, ownerUserId:)`. If the delete fails, the permission stays, the resident sees "Permission created; the draft could not be removed", and converting the draft again returns the same permission (FD-02.07).
9. **Next screen:** until P-F03 exists, S-04 (details) opens. With P-F03, S-05 opens instead (AC-13.7, step 2).

---

## 9. User Stories and Use Scenarios

Types: **H** happy path · **E** error · **X** edge case. Master criteria are summarised; their full text is in Master PRD §9.1. New criteria are numbered under their story and marked *new*. Layers: unit, widget, backend, integration, E2E, manual. "Backend" tests run when the adapter exists (after Q-09). Until then, the same case is a unit test against the local repository.

**US-01** — As a resident, I want to create a one-time permission for my guests, so that they can enter on the evening of the visit without me opening the gate.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-01.1 | H | Valid one-time permission → saved, shown as SCHEDULED (or ACTIVE if the start has passed), in the list with "2 of 2 openings left". The link part needs P-F03 | widget + unit; link: integration (P-F03) |
| AC-01.2 | E | End ≤ start, or more than 7 days after it → inline error on End, Save disabled, nothing saved | unit (validator) + widget |
| AC-01.3 | X | Empty or space-only name, or no gate → "required", nothing saved | widget |
| AC-01.4 | E | Offline Save → "No connection. Your permission was not saved.", data kept, Retry | widget (fake repository that fails as unavailable) |
| AC-01.5 | X | Double tap on a slow connection → one permission. Same request ID → first result | unit (repository) + widget; backend (unique constraint) |
| AC-01.6 *new* | X | Given start Sun 17 Jan 2027 10:00 and end Sun 24 Jan 2027 10:00 (168 h, no clock change), then it saves. With end 10:01, the End field shows the 7-day error | unit |
| AC-01.7 *new* | X | Given start Sun 24 Oct 2027 10:00 and end Sun 31 Oct 2027 10:00 in Asia/Jerusalem, which is **169 h** because the clocks go back, then End shows "at most 7 days (168 hours)" and nothing is saved. Given Tue 23 Mar → Tue 30 Mar 2027 10:00 (167 h, across the spring change), then it saves | unit (time-zone conversion + validator) |
| AC-01.8 *new* | E | Given the local start Fri 26 Mar 2027 02:30 (does not exist in Asia/Jerusalem), then Start shows that the time does not exist because of the clock change, and no request is sent | unit + widget |
| AC-01.9 *new* | X | Given the local start Sun 31 Oct 2027 01:30 (occurs twice), then the stored instant is the first one (UTC+3), and S-04 shows 01:30 | unit |
| AC-01.10 *new* | X | Limits 0, 21 and a non-whole number are rejected; 1 and 20 save. A guest name of 60 characters saves; 61 is rejected | unit |
| AC-01.11 *new* | X | One active gate → pre-selected. Two active gates → none pre-selected, and Save shows "required" until one is chosen | widget |
| AC-01.12 *new* | E | A user with membership PENDING, REJECTED or REMOVED calls create, suspend, resume or cancel, also directly on the repository or server → `permission-not-allowed`, nothing changes | unit (local) + backend (rules) |
| AC-01.13 *new* | E | Resident B calls get, suspend, resume or cancel with resident A's permission ID → `permission-not-found`, nothing changes. An administrator gets the same result | unit + backend |
| AC-01.14 *new* | E | A client writes `usedOpenings` or `storedStatus` directly → denied | backend (row-level rule test) |
| AC-01.15 *new* | H | Given a complete AI draft (source LOCAL_ENGINE) for gate "Main gate", when the resident taps "Create permission" and confirms S-03, then exactly one permission is created with `createdVia = AI_DRAFT`, the draft is deleted, and S-04 opens (S-05 once P-F03 exists). A MANUAL-source draft gives `createdVia = FORM` | widget + integration (with P-F06 fakes) |
| AC-01.16 *new* | X | Given a draft whose gate name no longer matches an active gate, when it opens in S-03, then the gate is "please choose" and Save stays disabled until a gate is chosen | widget |
| AC-01.17 *new* | X | Given a draft that was converted but whose deletion failed, when it is converted again, then the same permission is returned and no second one is created | unit |
| AC-01.18 *new* | X | Given an incomplete draft, then "Create permission" is not offered (AC-13.4). In a composition without P-F02 providers, it is not shown at all (AC-13.23) | widget |

**US-02** — As a resident, I want to give my cleaner recurring access on Tuesdays 08:00–12:00, so that I don't have to be home to let them in.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-02.1 | H | Tuesdays 08:00–12:00, 1 Dec 2026–31 Mar 2027, limit 40; request Tue 1 Dec 09:15 → granted, used 1 | backend (P-F04 suite) |
| AC-02.2 | E | Wednesday, or Tuesday 12:01 → `OUTSIDE_HOURS`, "Next: Tue 8 Dec 08:00", count unchanged | backend + manual (W-01) |
| AC-02.3 | X | Window crossing midnight, or no weekday → explained, nothing saved (Q-08) | unit + widget |
| AC-02.4 | X | 08:00:00 granted, 12:00:00 denied (start-inclusive, end-exclusive) | unit (window function) + backend |
| AC-02.5 *new* | H | Tuesdays 08:00–12:00 from 1 Mar to 30 Apr 2027; requests on Tue 23 Mar and Tue 30 Mar at 09:00 local time, before and after the clock change → both inside the window | unit (window function) + backend |
| AC-02.6 *new* | X | Range Tue 1 Dec–Tue 29 Dec 2026, Tuesdays 08:00–12:00: Tue 1 Dec 09:00 and Tue 29 Dec 09:00 are inside. At 29 Dec 12:00:01 the status is `EXPIRED` (end of the last window, FD-02.08). Before 1 Dec 08:00 it is `SCHEDULED` | unit (status function) |
| AC-02.7 *new* | E | A range whose last window has already ended, or a range with no selected weekday in it (for example Mon–Tue with only Friday selected) → explained, nothing saved (PD-F02-5) | unit + widget |
| AC-02.8 *new* | X | A range of 365 dates (1 Jan–31 Dec 2027) saves; 366 dates are rejected. Limit 500 saves; 501 is rejected | unit |
| AC-02.9 *new* | X | `daysOfWeek` stores `DateTime.tuesday` (2) for Tuesday, and a draft's `[2]` pre-fills the Tuesday chip | unit (mapper) |

**US-03** — As a resident, I want to suspend a permission and resume it later, so that I can block access temporarily without recreating anything.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-03.1 | H | ACTIVE with 3 of 5 used → suspend → denied with `SUSPENDED` → resume → granted, 4 of 5; the counter is not reset | unit (lifecycle) + backend (P-F04 suite) |
| AC-03.2 | E | Suspend while offline → status unchanged, "Not suspended: no connection", Retry | widget |
| AC-03.3 *new* | H | SCHEDULED → suspend → `SUSPENDED` → resume before the start → `SCHEDULED` | unit |
| AC-03.4 *new* | X | Resume after the end → `EXPIRED`. Resume with used = limit → `EXHAUSTED`. The counter is unchanged in both | unit |
| AC-03.5 *new* | E | Suspend on an EXPIRED, EXHAUSTED or CANCELLED permission (for example from an old screen) → `permission-invalid-transition`, nothing changes | unit + backend |
| AC-03.6 *new* | X | Suspend on a SUSPENDED permission, or resume on an ACTIVE one → success, nothing changes | unit |
| AC-03.7 *new* | E | A REMOVED resident tries to resume (AC-10.6), suspend or cancel → `permission-not-allowed` | unit + backend |

**US-04** — As a resident, I want to cancel a permission permanently, so that a guest I no longer trust can't get in.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-04.1 | H | Confirm Cancel → `CANCELLED` within 2 s. The link page shows "cancelled by your host", and requests are denied. **Measured** from the tap on the dialog's confirm button to S-04 showing CANCELLED, on a mid-range Android phone (2022 or later) on an ordinary Wi-Fi or mobile-data connection, at the 95th percentile of 20 trials. The local slice has no network, so the timing is measured only with the backend adapter. The link page part needs P-F04 | widget (local); manual timing (backend); E2E (P-F04) |
| AC-04.2 | X | Cancelled → no Suspend or Resume. A repeated cancel → success, no change | widget + unit |
| AC-04.3 | X | Cancel → dialog → "Keep" → nothing changes | widget |
| AC-04.4 *new* | X | A cancel and a gate-open request at the same moment → either the grant commits first and is counted once, or the request is denied with `CANCELLED`. A grant is never counted after the cancel has committed | backend (concurrency test, with P-F04) |

**FR-13 and FR-14 (status precedence and filters).** These criteria are numbered under US-03, which implements FR-13, and US-01, whose AC-01.1 covers the list.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-03.8 *new* | X | Precedence table test of the status function:<br>• cancelled and expired → `CANCELLED`<br>• suspended and expired → `SUSPENDED`<br>• expired and used = limit → `EXPIRED`<br>• used = limit and before start → `EXHAUSTED`<br>• before start → `SCHEDULED`<br>• otherwise → `ACTIVE` | unit |
| AC-01.19 *new* | H | Given one permission in each derived status, the Active filter shows ACTIVE and SCHEDULED, Suspended shows SUSPENDED, and Ended shows EXPIRED, EXHAUSTED and CANCELLED, newest first. With no permissions, the empty state explains how to create the first one | widget |
| AC-03.9 *new* | X | Given the device clock is two days ahead, the statuses on S-02 and S-04 match the server's time. Backend only: in the local slice the status comes from the injected `Clock` | backend + widget |

**Related criteria owned by other features:** AC-10.2 and AC-10.6 (P-F01, via FD-02.01); AC-13.4 server part and AC-13.7 (P-F06, via §8.3); AC-05.4 (P-F03: cancel-and-create-new gives a new link); AC-08.2 and AC-08.4 (P-F04: the counter never exceeds the limit).

**Use scenarios.**

- **A (local slice):** sign in → S-02 empty state → new permission → S-03 one-time → save → S-04 → suspend → resume → cancel → filter Ended.
- **B (hand-off):** S-13 describes "Noa Friday 19–23" → draft saved → "Create permission" → S-03 pre-filled → save → S-04 (S-05 later) → the draft is gone from the list.
- **C (later):** recurring permission for the cleaner → guest requests inside and outside the window (P-F04).

---

## 10. Screens and User Experience

Screens (Master PRD §10): **S-02** Resident home (list and filters, FR-14), **S-03** Create permission (FR-06, FR-07, FR-41), **S-04** Permission details (FR-10, FR-11, FR-13). Wireframes: Master PRD Diagrams 5a and 5b; they are not redrawn. The changes from them are:

- S-03 shows "From draft" with the draft's name when opened from a draft (§8.3).
- Times are labelled with the community time zone.
- S-04 opens after create until P-F03 adds S-05.

| Screen | State | What the resident sees | Source |
|---|---|---|---|
| S-02 | Loading | Progress indicator; cached items shown meanwhile | NFR-03, NFR-14 |
| S-02 | Empty / empty filter | How to create the first permission / no permission has this status | FR-14 |
| S-02, S-04 | Offline | Cached data read-only; banner "Offline: last updated hh:mm"; actions show a message instead of running | NFR-14 |
| S-03 | Field error | Inline error on the field and Save disabled. The text says what to change: 7 days (168 hours), the time does not exist because of the clock change, the same-day window, the weekday, the range has already ended | AC-01.2, AC-01.7, AC-01.8, AC-02.3, AC-02.7 |
| S-03 | Saving / failed / rejected | Save disabled with progress. When offline: AC-01.4 message, data kept, Retry. When rejected by the backend: the field errors from `permission-invalid` | AC-01.4, AC-01.5 |
| S-03 | From draft | Draft banner; flagged fields empty as "please choose"; Save enabled only when every field is filled | AC-13.4, FR-41 |
| S-04 | Actions by status | Active or scheduled: Share, QR (P-F03), Suspend, Cancel. Suspended: Resume, Cancel. Expired or exhausted: Cancel. Cancelled: none | S-04, FD-02.10 |
| S-04 | Action in progress / failed | The button is disabled with progress. On failure the status is unchanged, with a message and Retry | AC-03.2 |
| S-04 | Cancel dialog | "Keep" and "Cancel permission". The dialog explains "To change details or replace a shared link, cancel and create a new permission" | FR-11, AC-04.3 |

**RTL and accessibility** (NFR-15, NFR-17):

- Hebrew right-to-left layout.
- Times, counts and ranges (`08:00–12:00`, `9 / 40`) are isolated as one left-to-right unit.
- Weekday chips run Sunday to Saturday from right to left, each with a full spoken label, and wrap 4 + 3 when needed.
- Touch targets are ≥ 48×48 dp; text contrast is ≥ 4.5:1.
- Status always has a text label, never colour alone.
- Layouts work at 200% font size.

---

## 11. Data and External Interfaces

### 11.1 Entities

| Entity | Use in P-F02 | Notes |
|---|---|---|
| E-04 Permission | Written (create, lifecycle) and read | Fields as in Master §11.1. `createdVia` is `FORM` or `AI_DRAFT` (PD-F02-9). `usedOpenings` and `storedStatus` are written only by the server (FD-02.11). Unique `(residentId, createRequestId)` |
| E-06 RecurrenceRule | Written with a recurring permission | `daysOfWeek` uses ISO weekdays 1–7, Monday = 1 (FD-02.05). `startTime` and `endTime` are local times. One rule per recurring permission |
| E-01 Community | Read | `timeZone` for conversion and evaluation |
| E-02 User | Read | Membership status for FD-02.01 |
| E-03 Gate | Read through `GateRepository.listActiveGates` | Gate choice and draft name matching |
| E-07 Invitation | Created with the permission | P-F03; not in the local slice (tokens come from the server, NFR-05) |
| E-08 AccessEvent | Read for S-04's recent activity | P-F05; later |
| `PermissionDraft` (local, P-F06) | Read, then deleted after conversion | §8.3 |

### 11.2 Interfaces

**Which contract wins (PD-F02-10).** `docs/architecture/BACKEND_ARCHITECTURE.md` §3.5 is the baseline for names, types and failure codes. Revision 1's API-02 table is withdrawn.

- **Inputs are instants:** `validFrom` and `validUntil` are `DateTime` instants. Local-to-instant conversion happens in the app before the call (FD-02.06).
- **Failure codes** are those of §3.5: `permission-invalid` (carrying the `PermissionFieldError` list), `permission-not-allowed` and `permission-unavailable`.
- **P-F02 adds members and codes without breaking existing ones.** These are listed below. They are made in one contract PR that changes §3.5 and `domain/` together and tags Lior (integration guide §4.3). That PR is High tier (D-42: shared interface, another contributor's scope).

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| `createOneTimePermission` (§3.5) | `NewOneTimePermission` (instants, `createdVia`, `notifyOnEntry` default **true**), `clientRequestId` | `Permission` | `permission-invalid`, `permission-not-allowed`, `permission-unavailable` | S-03 controller |
| `createRecurringPermission` *(added)* | `NewRecurringPermission` (name, gateId, startDate, endDate, `daysOfWeek` 1–7, startTime, endTime, maxOpenings, notifyOnEntry, createdVia), `clientRequestId` | `Permission` (with the recurrence fields added as nullable fields) | as above | S-03 controller (S3) |
| `listMyPermissions` (§3.5) | — | `List<Permission>`, newest first | `permission-not-allowed`, `permission-unavailable` | S-02 controller |
| `getPermission` *(added)* | `permissionId` | `Permission` | `permission-not-found` *(added)*, `permission-not-allowed`, `permission-unavailable` | S-04 controller |
| `suspendPermission` / `resumePermission` / `cancelPermission` *(added)* | `permissionId` | updated `Permission` (repeats return it unchanged, FD-02.10) | `permission-invalid-transition` *(added)*, `permission-not-found`, `permission-not-allowed`, `permission-unavailable` | S-04 controller |
| `derivePermissionStatus` *(added, pure function in `domain/`)* | `Permission`, recurrence rule, `now`, time zone | `PermissionStatus` (6 values) | — | S-02, S-04 (local slice). With the backend, the server sends the status |
| `GateRepository.listActiveGates` (§3.3, unchanged) | `communityId` | active gates | `gates-unavailable` | S-03, draft mapper |
| `DraftRepository.get` / `delete` (§3.4, unchanged) | `id`, `ownerUserId` | `PermissionDraft?` / — | `draft-storage` | draft mapper (§8.3) |

**Later, with the backend (after Q-09; Supabase if D-34 is confirmed):** one RPC per operation (for example `create_one_time_permission`), owner from `auth.uid()`, the same limits in the function, row-level rules denying client writes to the counter and status, and the unique constraint for idempotency (architecture §7, §8).

### 11.3 Before the backend exists (PD-F02-3)

Until Q-09 is decided, P-F02 runs on a **`LocalPermissionRepository`** in `lib/features/permissions/data/local/`, the same way P-F01 does under D-46 and D-53:

- **Demo builds only.** It exists only in development and demo flavors. A production release build cannot reach it (architecture §5, AC-14.17).
- **Imitates the server.** It sets the owner and community from the session and keeps the counter and stored status itself. It checks `PermissionLimits` through the shared validator and applies FD-02.01, FD-02.07 and FD-02.10. Storage is app-private (`shared_preferences`), keyed by owner.
- **`usedOpenings` stays 0.** Gate opening (P-F04) never runs in the app (architecture §7), so EXHAUSTED and the counter rules are tested with fixtures.
- **Not security.** It is a demo stand-in, not a security boundary. Every rule must be enforced again by the server (§7 of the architecture).
- **The swap changes no screen.** The backend adapter replaces it in `lib/app/dependencies.dart` only. The `PermissionRepository` field is optional, so the composition without P-F02 keeps working (AC-13.23; integration guide §4.1).

### 11.4 Dependencies

- **P-F01:** session, role, membership, and the community time zone.
- **Shared community read model:** gates.
- **P-F06:** drafts (§8.3).
- **P-F03:** invitation on create and S-05 (later).
- **P-F04:** checks 2, 3, 5, 6, 7 and 9, and the counter (later).
- **P-F05:** recent activity and `notifyOnEntry` (later).
- **Library:** the free pub.dev package `timezone` (IANA database), for FD-02.06. Adding a dependency is Medium tier by type (D-42); this PR is High anyway (another contributor's scope).

**Zero cost (D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| Local slice: no external service | — | — | No account, no network | Not applicable |
| `timezone` package (library, not a service) | Open source on pub.dev, no account | Not applicable | No account, no network calls | Not applicable. The time-zone data ships with the app and is updated with the package |
| Later: Supabase Free (D-34, **Proposed**, Q-09) | Free plan: Postgres, Auth, database functions | Three developers and demo users, far below the free limits. Re-checked in the console when Q-09 is decided | No billing account is attached; Firebase Blaze is excluded | The project pauses after about a week without activity (R-05): regular use and a day-before demo check (NFR-13). If not viable: Cloudflare Workers Free + D1, or a scope decision. Never a paid plan |

---

## 12. Platforms and Device Capabilities

- Flutter app. **Android is the only verified platform** (D-36). Minimum Android 8.0 / iOS 15 is Proposed (D-37); iOS is a target only.
- **Capabilities used:**
  - Local storage: the cache and the local repository.
  - The date and time pickers.
- **Capabilities not used:** camera, location, deep links.
- **Indirect use:**
  - Notifications: only the preference is stored. P-F05 sends.
  - The share sheet: P-F03, S-05.
- **No runtime permission is needed.**
- **When a capability is missing:**
  - If local storage cannot be read, the list loads from the repository again. In the local slice, an unreadable record is skipped and reported, as P-F06 does with drafts (AC-13.24).
  - If the time-zone data cannot resolve the community zone, S-03 refuses to save, with "Time zone not available", instead of guessing.

---

## 13. Non-Functional Requirements

| NFR | Requirement (Master PRD §13) | How it is checked |
|---|---|---|
| NFR-03 | Cold start to an interactive home ≤ 3 s; S-02 shows cached items first | 10 timed launches |
| NFR-04 | Server decides; no client writes to counters and status | Row-level rule tests and manual attempts (AC-01.12–AC-01.14), after Q-09 |
| NFR-07 | Atomic counter; each request ID processed at most once | AC-01.5, AC-01.17; P-F04 concurrency tests |
| NFR-12 | Status from the server clock | AC-03.9 (backend) |
| NFR-14 | Offline: cached read-only, actions blocked, data kept | AC-01.4, AC-03.2, airplane-mode test |
| NFR-15, NFR-17 | Accessibility; Hebrew RTL; dd/MM 24-hour; zone labelled | Widget semantics tests + TalkBack pass + visual review |
| NFR-16 | Recurring permission created and shared in a median of ≤ 90 s; every error says what happened and what to do | Usability test (Sprint 4) |
| NFR-18 | Every P-F02 branch of Diagram 3 has an automated test | Test report (with P-F04) |
| NFR-22 | DartDoc, `dart format`, `flutter analyze`, tests in CI | CI |

**Testing requirements**

- **Who writes them:** the feature owner (Daniel), with Claude Code. Lior reviews.
- **Unit tests:**
  - the validator (FD-02.04, FD-02.05)
  - time-zone conversion (AC-01.7–AC-01.9, AC-02.5)
  - the status function and precedence (AC-02.6, AC-03.8)
  - lifecycle transitions (AC-03.3–AC-03.7)
  - the local repository (idempotency, owner, not-found)
  - the draft mapper (gate, times, weekdays, `createdVia`)
- **Widget tests:** S-02 filters and empty state, S-03 errors and draft banner, S-04 actions per status and the cancel dialog. These use fake repositories.
- **Integration tests:** draft → permission with the real P-F06 local repositories, and a composition without P-F02 (AC-13.23).
- **Backend tests** (after Q-09):
  - row-level rules
  - the create and lifecycle functions
  - unique constraint
  - removed and pending callers
- **E2E** (with P-F04): the lifecycle test S2-10.
- **Negative cases that must be covered:** invalid, expired, suspended, cancelled, exhausted, removed owner, another resident's ID, double submission, concurrent cancel and grant.
- **Review level** (`WORKFLOW.md` §5):
  - **Focused** for the local slice: application logic, no server.
  - **Deep** for the contract PR and every backend part: authorisation, counters, database rules, concurrency. Findings go to `REVIEW_LOG.md`.

---

## 14. Assumptions, Constraints, Dependencies and Risks

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Assumption | A-02 | One community per user | Owner and community from the session |
| Assumption | A-09 | Defaults 2 and 20 fit entry and exit | Revisit after Q-02 |
| Assumption | A-10 | Demo communities use Asia/Jerusalem, stored per community | Conversion always uses the stored zone (FD-02.06) |
| Constraint | D-38 | $0 | §11.4 zero-cost table |
| Constraint | D-36 | Android only | No iOS claims |
| Constraint | D-45 | P-F02 on hold | No code before PD-F02-1 |
| Dependency | Q-09 | Backend not chosen | Local repository (§11.3) |
| Dependency | Q-18 | Owner not recorded | §1 |
| Risk | R-07 | Time-zone or DST bugs | Conversion in one helper; 168-hour rule (PD-F02-4); DST criteria AC-01.7–01.9, AC-02.5 |
| Risk | R-15 | Contract mismatch with P-F06 or the backend | Architecture §3.5 wins (PD-F02-10); one contract PR; hand-off spelled out (§8.3) |
| Risk | R-03 | Double counting | Idempotent create (FD-02.07); counter only in P-F04's transaction |
| Risk | *new* | The local repository is mistaken for security | §11.3 says so; demo-only guard; deep review before the backend goes live |
| Risk | *new* | The app's checks and the server's drift apart | `PermissionLimits` and shared test vectors; the server stays authoritative |

**Errors and edge cases**

| Situation | Handling | Covered by |
|---|---|---|
| Offline / backend unreachable | `permission-unavailable`; data kept; Retry; status unchanged | AC-01.4, AC-03.2 |
| Slow network | Button disabled with progress; one request; same ID on retry | AC-01.5 |
| Double submission | Same `clientRequestId`, or the draft ID for drafts | AC-01.5, AC-01.17 |
| Concurrent cancel and grant | Row lock, first commit wins | AC-04.4 |
| Invalid input | Field errors, nothing sent | AC-01.2, AC-01.10, AC-02.3, AC-02.7, AC-02.8 |
| Not allowed (pending, rejected, removed) | `permission-not-allowed` | AC-01.12, AC-03.7 |
| Another resident's permission | `permission-not-found` | AC-01.13 |
| DST: missing or repeated local time; 7 days across the change | Field error / first occurrence / 168-hour rule | AC-01.7–AC-01.9 |
| End reached while the form is open | Rejected on Save, error on End | FD-02.04 |
| Draft deleted or gate gone | Message / "please choose" | §8.3, AC-01.16 |

---

## 15. Milestones and Open Questions

### 15.1 Milestones (proposal for sprint planning)

| Sprint | Planned deliverable | Status |
|---|---|---|
| S2 (13–26 Dec) | This PRD approved. If D-45 is lifted for P-F02: local slice (§7), contract PR, and the one-time draft hand-off | Waiting for PD-F02-1, Q-18 and approval |
| S3 (27 Dec–9 Jan) | Recurring permissions and DST, recurring drafts, `notifyOnEntry`. The backend adapter if Q-09 is decided | Planned |
| S4 (10–23 Jan) | Hardening, DST tests, security review (G6), usability (G3). Feature freeze 23 Jan | Planned |
| M2 (30 Jan 2027, proposed) | All P-F02 Must criteria pass (G1) | — |

### 15.2 Open questions

| ID | Question | Owner · needed by |
|---|---|---|
| Q-18 | The split of P-F02–P-F05 between Daniel and Avishag. The team's answer (Daniel: P-F02 and P-F04) needs recording | Daniel and Avishag, recorded by Lior · before implementation |
| Q-09 | Which free backend (D-34, Proposed) | Team · overdue |
| Q-08 | Overnight windows: same-day windows only for v1.0 | Team |
| OQ-F02-1 | May an administrator create permissions for their own guests? Master §4 gives administrators no such right, while §10 says they use the resident app. Until decided: no | Team · before the backend role rules |

Questions closed by this revision (as proposed decisions below): revision 1's FQ-02.01 → PD-F02-5; FQ-02.03 → PD-F02-6; FQ-02.04 → FD-02.12; FQ-02.05 → PD-F02-7. FQ-02.06 is Q-18.

### 15.3 Proposed decisions (Proposed; Confirmed only when Lior merges this PR)

Each one is recorded in `docs/decisions/DECISION_LOG.md` with the next free D-number at merge time (run the `git grep` in the log's numbering note first).

| ID | Proposed decision | Why |
|---|---|---|
| PD-F02-1 | **Lift D-45 for P-F02 only.** P-F03–P-F05 stay on hold; P-F04 stays held (see its PRD) | Lets P-F02 start on the local repository without widening the rest of the scope. **Lior's decision** |
| PD-F02-2 | Record the Q-18 outcome: Daniel Benfusi owns P-F02 and P-F04 | Team agreement; makes §1 final. **Recorded by Lior** |
| PD-F02-3 | A local `PermissionRepository` under D-53 until Q-09, with `PermissionLimits` as the single source of the limits | Same path as P-F01 (D-46) and P-F06 |
| PD-F02-4 | "At most 7 days" = **168 hours of elapsed time** between the instants | Matches `PermissionLimits.oneTimeMaxWindow` and FR-06's "absolute points in time"; one rule for the app and the server. Consequence: across the autumn change, Sun 10:00 → next Sun 10:00 (169 h) is rejected (AC-01.7) |
| PD-F02-5 | Recurring start and end = first and last **window**. A range must contain at least one window, and its last window must end after now | Honest status after the last window (EXPIRED, not "active with no next window"). Mirrors FR-06's "end in the future" |
| PD-F02-6 | The one-time end is **inclusive**: valid at exactly `validUntil`, EXPIRED after it | Keeps Master Diagram 3 check 6 unchanged; no Master amendment needed |
| PD-F02-7 | A repeated suspend, resume or cancel returns success with no change. Other disallowed transitions → `permission-invalid-transition` | Extends FR-11's rule for cancel to the other two actions |
| PD-F02-8 | Every P-F02 operation requires an approved member; REMOVED users cannot suspend or cancel either | One rule. Their permissions are already denied by check 4, and they only see the "Membership removed" screen (P-F01) |
| PD-F02-9 | `createdVia` stored as `FORM` / `AI_DRAFT` (Master E-04). A MANUAL-source draft → `FORM` | Master wins; the P-F06 owner aligns AC-13.7 and §11.4 |
| PD-F02-10 | Architecture §3.5 wins for the P-F02 contract (instants, failure codes); P-F02 extends it additively | One contract for app, local and backend implementations |
| PD-F02-11 | `notifyOnEntry` defaults to on | FR-29 says "default on"; the §3.5 default changes in the contract PR |
| PD-F02-12 | Converting a draft uses the draft's ID as `clientRequestId` | Exactly one permission per draft (AC-13.7), even if the draft deletion failed |
| PD-F02-13 | OQ-F06-5: a mapper fills S-03 from the draft; the F06 draft editor stays F06's | Keeps P-F06 independent of P-F02 (D-48, AC-13.23) |
