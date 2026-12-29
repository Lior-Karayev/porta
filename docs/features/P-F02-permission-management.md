# P-F02 — Permission management

> Feature PRD with the Master PRD's 15 section headings (D-41, `FEATURE_PRD_TEMPLATE.md`). It cites Master PRD v2.2 (`docs/prd/`) by ID instead of copying it. If this document and the Master PRD disagree, the Master PRD wins until a decision changes both.
>
> **Revision 4 (15 Dec 2026)** answers the CEO's consolidated follow-up review of PR #17 (findings N-1–N-6 and N-m1–N-m21; the answer to each is listed in the corrective PR's description). Revision 3 answered the second review (B-1–B-3, M-1–M-17, m-1–m-20, Q-1–Q-7), revision 2 the first one; revision 1 was a PDF.
>
> **Proposed decisions (§15.3) are not confirmed by merging this PRD.** Each one stays `Proposed` until Lior approves it individually and it is recorded in `docs/decisions/DECISION_LOG.md` through a separate PR (High tier, `AGENTS.md` §4.2).

| Field | Value |
|---|---|
| Feature ID | P-F02 |
| Feature title | Permission management |
| Old feature IDs covered | F-01–F-04 (Master PRD §7.1, §7.6) |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `DRAFT`, revision 4. **Implementation authorised** by Lior's comment on PR #17 (15 Dec 2026) for the full P-F02 and P-F04 scope. This is not an approval of the PRD, and every PD-F02-n stays `Proposed`. The local implementation of P-F02 is in PR #20 |
| Approval | Written by the feature owner, reviewed by at least one other contributor (Avishag Yonatan is asked to review), and merged by Lior (SPRINT_PLAN §2; `AGENTS.md` §4.1 rule 4) |
| Feature owner | **Daniel Benfusi (A), confirmed by D-57** (Lior, 15 Dec 2026; resolves Q-18). Avishag owns P-F03 and P-F05 (PR #18, merged). Each feature owner implements their own feature and writes its database migrations, coordinated with Lior on the shared schema (D-57) |
| GitHub Issues | None yet |
| Last updated | 2026-12-15 |

---

## 1. Project Details and Team Members

P-F02 — Permission management. Old feature IDs covered: F-01 to F-04 (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Daniel Benfusi (A), confirmed (D-57) | Builds the feature end to end (D-39):<br>• the domain model, the window and status functions, and the `PermissionRepository` contract extension (§11.2)<br>• the local repository (§11.3)<br>• the S-02 list panel, S-03 and S-04<br>• the P-F06 hand-off (§8.3)<br>• tests<br>• later, the backend adapter, the SQL create, lifecycle and window functions, and the row-level rules<br>Keeps this PRD current | Claude Code |
| Contributing developer | None assigned (D-57) | — | — |
| Reviewer and merger; owner of shared code | Lior Karayev (C) | Reviews and merges every PR of this feature (`AGENTS.md` §4.1 rule 4). Builds no P-F02 code (D-39; D-54 is superseded).<br>His shared code needs small coordinated changes, each a separate PR that he reviews (§11.5):<br>• the Home screen (S-02)<br>• the router<br>• the composition root<br>• the community read model<br>• the P-F06 hook | — |

---

## 2. Product Summary and Vision

P-F02 lets an approved resident:

- create **one-time** and **recurring** guest permissions, each limited by time and by a cumulative opening count (FR-06–FR-08);
- see them in a filtered list with details;
- suspend, resume or cancel them (FR-10, FR-11, FR-13, FR-14);
- choose per permission whether to be notified on entry (FR-29).

It also turns a saved P-F06 draft into a real permission through the same form and validation (FR-41, D-48). It is the core of Porta's first differentiator: a date range, weekly days and hours, and an opening limit together (Master PRD §2, §5).

---

## 3. Problem and Need

Master PRD §3: residents must be present when visitors arrive, or they hand out permanent access that cannot be limited to a visit or a number of uses and is often never revoked. P-F02 replaces that with access that ends by itself: by date, by count, or when it is cancelled. No user research has been done yet; the Sprint 4 validation round (Q-02) checks the defaults of 2 and 20 openings (A-09).

---

## 4. Target Audience and User Types

From the Master PRD §4 role table. The server enforces every row (FR-03).

| User type | May | May not |
|---|---|---|
| Resident (role `RESIDENT`, membership `APPROVED`) | Create one-time and recurring permissions (manually or from their own P-F06 draft). List, filter and open their own permissions. Suspend, resume and cancel them. Turn notifications on or off per permission | See or change other residents' permissions. Edit a saved permission (D-29, Proposed: cancel and create a new one). Change the counter or the stored status |
| User with membership `NONE`, `PENDING`, `REJECTED` or `REMOVED` | Nothing in P-F02 | Any P-F02 operation, including list, get, suspend and cancel → `permission-not-allowed` (PD-F02-8) |
| Community administrator (role `ADMIN`) | Nothing in P-F02 (PD-F02-23, matching `AppUser.isApprovedResident`) | Create permissions, including for their own guests. Read residents' permissions or links |
| Guest | Nothing. P-F04 shows them the status, window and remaining openings defined here | Any change |
| System | Increase `usedOpenings` by 1 on a grant, only inside P-F04's gate-open transaction (FR-08, FR-20) | Decrease or reset the counter |

---

## 5. Existing Solutions and Differentiation

Master PRD §5: none of the reviewed products documents recurring weekly days and hours or a total opening limit per permission. Porta combines both with a time window, and lets the resident grant and revoke without an administrator.

---

## 6. Goals and Success Metrics

| Goal | Success metric for P-F02 |
|---|---|
| G1 | Done is measured per slice (§9, "Earliest" column, which names the slice):<br>• **S2 slice done** = every criterion, or part of a criterion, marked "local (S2)" passes.<br>• **S3 slice done** = the same for "local (S3)".<br>• **Feature done** = every criterion passes, at its earliest level or later. |
| G2 | The P-F02 checks of Master Diagram 3 (2, 3, 5, 6, 7 and 9) and the window vectors (AC-02.10) are in P-F04's backend suite, with 0 incorrect grants (P-F04 §13.1) |
| G3 | Median ≤ 90 s, n ≥ 5, for a participant to create a recurring permission and share its link (Sprint 4). Needs P-F03 |
| G6 | 0 open critical or high findings on the P-F02 functions, the row-level rules and the local repository's authorisation logic |

---

## 7. Product Scope and Prioritization

Milestone: **M2 (Porta v1.0, 30 Jan 2027, proposed)**. D-45 put the original Sprint 2 tasks (S2-04–S2-06) on hold. The slices below are a **proposal for sprint planning**. The S2 slice is **trimmed**: the draft hand-off and recurring permissions move to S3 (Q-2 of the review).

| Item | Priority | Sprint slice or later (sprint) |
|---|---|---|
| Contract PR: `PermissionView`, the new members and the new error codes (§11.2) | Must | S2 slice, if D-45 is lifted for P-F02 (PD-F02-1) |
| `CommunityContext` with the community time zone (§11.5, PD-F02-20) | Must | S2 slice. Shared scope: coordinated with Lior |
| Local `PermissionRepository` behind the demo-only guard (D-53, Proposed; PD-F02-3) | Must | S2 slice |
| One-time permission on S-03, validated with `PermissionLimits` and time-zone conversion (FR-06) | Must | S2 slice |
| Status, next-window and remaining-openings functions (FR-13, FR-14) | Must | S2 slice |
| S-02 list panel with filters, and S-04 details (FR-14) | Must | S2 slice |
| Suspend, resume and cancel (FR-10, FR-11) | Must | S2 slice |
| Recurring permissions and DST rules (FR-07, PD-F02-15) | Must | Later: S3 |
| P-F06 draft → permission, with the `DraftConversionLauncher` hook (§8.3) | Must (FR-41) | Later: S3 |
| `notifyOnEntry` toggle on S-03 and S-04 (FR-29, PD-F02-18) | Should | Later: S3. P-F05 sends the push |
| Backend: SQL create (with the invitation, PD-F02-17), lifecycle, window and status functions, row-level rules, unique request key | Must | Later: after Q-09 (earliest S3) |
| S-05 share sheet after create | Must | Later: with P-F03 and the backend (§8.4) |
| Counter increases on grants | Must | Not P-F02: P-F04 (FR-20) |

**Implementation status (15 Dec 2026).** PR #20 (merged) implements every local item above: the contract, `CommunityContext`, the local repository, one-time **and recurring** permissions with the DST rules, the status functions, S-02's panel, S-04, the lifecycle, the draft hand-off and `notifyOnEntry`. Still open: the backend items (provider decided: Supabase Free, D-34 Confirmed; waiting for the shared Supabase project setup and GitHub issue #23), S-05 (P-F03) and counter increases (P-F04).

**Out of scope:**

- Editing a saved permission, link regeneration, and more than one gate per permission (D-29, Proposed).
- Overnight windows (Q-08).
- Permissions created by administrators (PD-F02-23).
- Tokens (P-F03).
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
| FR-13 | Derived status. Precedence: cancelled → suspended → expired → exhausted → scheduled → active (Master Diagram 2) | Must | S2 |
| FR-14 | Own list with guest, type, status, gate, next window and remaining openings. Filters: Active, Suspended, Ended. Empty state. Opens S-04 | Must | S2 |
| FR-29 (P-F05) | Notify on entry, default on, per permission and globally. P-F02 owns the per-permission flag only | Should | S3 |
| FR-41 (P-F06) | A draft is reviewed in the regular form and saved through the same validation | Must | S3 |

### 8.1 Rules that make the requirements precise

These rules implement the FRs above and add no new requirement. The **PD-F02** items close questions that revision 1 left open (§15.3).

| ID | Rule | Source |
|---|---|---|
| FD-02.01 | **Who may act.**<br>• Every operation in §11.2 requires role `RESIDENT` and membership `APPROVED`, and acts only on the caller's own permissions. That covers list, get, the toggle, suspend and cancel too.<br>• Any other caller gets `permission-not-allowed`, and nothing changes.<br>• The owner and the community come from the session, never from the input.<br>• Another resident's permission ID and an ID that does not exist both give `permission-not-found`: the same code and the same response shape. | FR-03, AC-10.2, AC-10.6, PD-F02-8, PD-F02-23 |
| FD-02.02 | **One set of limits.** The validator and the local repository read `PermissionLimits`. The backend enforces the same numbers in its SQL functions. Both are checked against the shared test vectors (§13.2). The app's checks are advisory | NFR-04, architecture §3.1, §7 |
| FD-02.03 | **Form defaults.** On the manual form, the only active gate is pre-selected when there is exactly one. The limit defaults to 2 (one-time) or 20 (recurring), and `notifyOnEntry` to **on**. A draft gets no defaults for empty fields | FR-06, FR-07, FR-29, FR-41 |
| FD-02.04 | **One-time validation.**<br>• Guest name: 1–60 **Unicode code points** after trimming (PD-F02-22; Dart `runes.length`, Postgres `char_length`).<br>• Gate: active, in the caller's community.<br>• End after start.<br>• End − start ≤ **168 hours** of elapsed time (PD-F02-4).<br>• End later than now, where `end = now` fails, and at most 1096 days from now (it catches a mistyped year; the calendar of S-03 ends at 732 days).<br>• The start may already have passed.<br>• Limit: a whole number from 1 to 20. | FR-06, PD-F02-4, PD-F02-22 |
| FD-02.05 | **Recurring validation.**<br>• Guest name and gate: as FD-02.04.<br>• First date ≤ last date, at most 365 dates including both ends. The first date may be in the past (PD-F02-24).<br>• At least one weekday.<br>• Start time before end time on the same day. The end may be **24:00** ("end of day"), but the start may not (PD-F02-14).<br>• Limit: 1–500.<br>• At least one window falls inside the range, and the end of the last window is after now (PD-F02-5).<br>• `daysOfWeek` uses ISO weekdays: Monday = 1 … Sunday = 7 (`DateTime.monday`…`sunday`, and Postgres `isodow`, **never** `dow`). | FR-07, Q-08 |
| FD-02.06 | **One-time: local time to instant.**<br>• The resident enters wall-clock times in the community time zone, from `CommunityContext.timeZone` (PD-F02-20).<br>• The app converts them to instants with the pinned `timezone` package before calling the repository.<br>• A local time that does not exist is a field error.<br>• A local time that occurs twice becomes its **first** occurrence.<br>• The backend receives instants only, so the database never converts local time to an instant.<br>• If the zone is missing or unknown, S-03 refuses to save ("Time zone not available"). | FR-06, R-07, M-10 |
| FD-02.07 | **Recurring: local wall-clock evaluation only** (PD-F02-15).<br>• Recurring dates and times are stored as local values.<br>• To evaluate, the system converts **now** to the community's local date and time, and never converts a local time to an instant.<br>• A moment is **inside a window** when its local weekday is selected, its local date is in the range, and window start ≤ local time < window end.<br>• On a spring-forward day, window times that do not exist are simply never reached. On an autumn day, a repeated local hour is inside both times it occurs.<br>• In SQL: `(t AT TIME ZONE community.time_zone)` with `isodow`. In Dart: `TZDateTime.from(t, location)`. | FR-07, M-12 |
| FD-02.08 | **Status: start and end.**<br>• **One-time:** start = `validFrom`, end = `validUntil`, and the **end is inclusive**: at exactly `validUntil` the permission is valid, one millisecond later it is `EXPIRED` (PD-F02-6).<br>• **Recurring:** start = the local start of the first window; end = the local end of the last window, and the **end is exclusive**, like the windows themselves (PD-F02-15). `EXPIRED` when local(now) ≥ the end of the last window, so at 29 Dec 12:00:00 it is `EXPIRED`, not "active with no next window". `SCHEDULED` when local(now) < the start of the first window.<br>• Master Diagram 3 check 6 ("now is not after the end") reads the same way: for recurring permissions, reaching the exclusive end counts as "after the end", so the status and the denial reason agree.<br>• **Precedence:** `CANCELLED` → `SUSPENDED` → `EXPIRED` → `EXHAUSTED` → `SCHEDULED` → `ACTIVE`. | FR-13, Master Diagram 2, Diagram 3 |
| FD-02.09 | **Next window and remaining openings.**<br>• **One-time:** the next window is [`validFrom`, `validUntil`] while the status is `SCHEDULED` or `ACTIVE` (review N-5).<br>• **Recurring:** the window that is open now, or else the next one that starts inside the validity period, or none. A window that starts inside the spring clock gap is **shown** from the moment the clocks jump (display only; FD-02.07 still decides).<br>• Both types: none for `SUSPENDED`, `EXPIRED`, `EXHAUSTED` and `CANCELLED`.<br>• Remaining = limit − used, never below 0.<br>• With the backend, the server computes these values (FD-02.17). | FR-14, FR-19 |
| FD-02.10 | **Lifecycle transitions** (PD-F02-7). Suspend decides on the **derived** status, resume on the **stored** status, cancel on nothing. Each action is atomic: the local repository runs calls one after another, and the backend locks the permission row.<br><br>**Matrix** (row = status before the call; review N-m2):<br>• `ACTIVE` or `SCHEDULED`: suspend → `SUSPENDED`; resume → success, no change (the stored status is already active); cancel → `CANCELLED`.<br>• `SUSPENDED`: suspend → success, no change; resume → stored `ACTIVE`, and the status is derived again (it may become `SCHEDULED`, `ACTIVE`, `EXPIRED` or `EXHAUSTED`); cancel → `CANCELLED`.<br>• `EXPIRED` or `EXHAUSTED` (stored active): suspend → `permission-invalid-transition`; resume → success, no change; cancel → `CANCELLED`.<br>• `CANCELLED`: suspend and resume → `permission-invalid-transition`; cancel → success, no change.<br>• Every refused call leaves the status and the counter unchanged. | FR-10, FR-11, AC-04.2 |
| FD-02.11 | **The counter and the status belong to the server.** The app never writes `usedOpenings` or `storedStatus`. Row-level rules deny those writes | FR-08, NFR-04 |
| FD-02.12 | **List.**<br>• The list holds only the caller's permissions.<br>• **Order:** `createdAt` descending (newest first); when two are equal, `id` descending (review N-m15).<br>• The filter opens on **Active**.<br>• Active = `ACTIVE` + `SCHEDULED`; Suspended = `SUSPENDED`; Ended = `EXPIRED` + `EXHAUSTED` + `CANCELLED`. | FR-14 |
| FD-02.13 | **No editing.**<br>• Guest, gate, dates, days, hours and limit never change after saving.<br>• The only changes are suspend, resume, cancel, and `setNotifyOnEntry`, which is a preference (FR-29).<br>• The toggle is hidden for cancelled permissions, and the server rejects it there with `permission-invalid-transition`. | FR-11, FR-29, D-29 |
| FD-02.14 | **Offline.** With the backend, the cached list and details are read-only, with the banner "Offline: last updated hh:mm". Every action is blocked with a message, the entered data is kept, and Retry is offered. The status shown changes only after a confirmed result.<br>• **The cache belongs to the backend adapter** (review N-m18). The adapter writes it after each successful read, keyed by owner; the connectivity signal is the adapter's own request failure (`permission-unavailable`). The local repository is never offline, so AC-01.26 is `+backend`.<br>• In every slice, a failed action keeps the status shown and offers Retry (AC-01.4, AC-03.2). | NFR-14 |
| FD-02.15 | **Later changes to the gate or the owner.** An inactive gate leaves the permission unchanged, and P-F04 denies requests with `GATE_INACTIVE`. A `REMOVED` owner's permissions are denied with `SUSPENDED` (check 4), and the owner cannot call P-F02 at all | FR-04, FR-05, AC-10.6 |
| FD-02.16 | **Idempotent create** (PD-F02-16).<br>• The key is (`residentId`, `createRequestId`), so two residents never collide.<br>• Same key and **same payload** → the first result.<br>• Same key and a **different payload** → `permission-request-reused`, and nothing changes. The server compares the request with the **stored columns**; there is no payload hash (D-66). `notifyOnEntry` is the only field that can change later, so its first value is kept in a **server-only** column `created_notify_on_entry` on E-04, and that value is compared (confirmed by Daniel, 26 Dec 2026). **Payload fields:** type; the guest name trimmed of whitespace on both sides; the gate ID; for one-time, `validFrom` and `validUntil` as UTC ISO-8601; for recurring, the first and last date (`yyyy-MM-dd`), the sorted ISO weekdays, and the start and end minute of the day; the limit; `notifyOnEntry`; `createdVia`.<br>• The form creates a **new** request ID whenever a field changes after a failed save.<br>• **Drafts:** the key is the draft ID (PD-F02-12). If a permission already exists for it, the existing permission is returned whatever the payload; the app shows "This draft was already turned into a permission", deletes the draft and opens S-04. | FR-16, AC-01.5, M-13 |
| FD-02.17 | **Server-computed view** (PD-F02-19).<br>• Every read and write returns a `PermissionView`: the `Permission`, plus `status` (**never null**, review N-m7), `nextWindowStart`, `nextWindowEnd`, `remainingOpenings` and `serverTime`.<br>• With the backend, SQL functions compute them. **Every time-dependent SQL function takes the instant `t` as an explicit parameter**, and its callers pass `porta_now()` (P-F04 §13.1). The test clock then drives P-F02 logic, and the status instant equals the decision instant (review N-3). A plain table select cannot do this.<br>• In the local repository, `derivePermissionStatus` and `nextWindow` compute them with the injected `Clock`. | FR-13, NFR-12, M-9 |
| FD-02.18 | **Invitation together with the permission** (PD-F02-17).<br>• With the backend, `create_*_permission` calls P-F03's SQL routine `create_invitation(permission_id)` **inside the same transaction**. There is exactly one invitation per permission, unique on `permissionId`.<br>• Either both rows exist or neither does.<br>• The owner reads the link only through P-F03's `linkFor`.<br>• **The local slice creates no invitation and no link.** A token made in the app would be for demos only and never reaches a guest page (NFR-05, architecture §7). | FR-15, AC-01.4, M-3 |

### 8.2 Notifications: who owns what (PD-F02-18)

- **P-F02** owns the **per-permission flag** `notifyOnEntry`, stored on E-04 (default on, FR-29). It is set on S-03 and changed on S-04 through `setNotifyOnEntry` (§11.2). The authorisation and not-found rules are the same as the other operations.
- **P-F05** owns the **global switch** (S-12) and the device tokens. It reads the E-04 flag and keeps **no** per-permission copy, so there is one source of truth. **Done** in PR #18 (merged; P-F03 and P-F05 revision 3): the P-F05 app contract has no `NotificationPrefs` store.
- **P-F04** sends the push from its server function after a GRANTED commit (P-F04 PD-F04-10).

### 8.3 P-F06 hand-off: from draft to permission (S3)

P-F06 owns drafts (D-48). P-F02 owns the conversion (integration guide §4.2; P-F06 AC-13.7).

1. **Hook (PD-F02-21).**
   - The composition root gets an optional `DraftConversionLauncher`: a nullable callback that opens S-03 with a draft ID. P-F02 registers it.
   - P-F06's draft editor shows "Create permission" only when the hook is set **and** the draft is complete (AC-13.4).
   - `ai_draft/` never imports `permissions/` (AC-13.23).
   - The hook is one small cross-owner PR in Lior's code, which he reviews.
2. **Opening S-03.** `/permissions/new?draftId=…` opens S-03 and loads the draft with `DraftRepository.get(id:, ownerUserId:)`. A missing draft, or one that belongs to another user, shows "This draft no longer exists" and a blank form.
3. **Mapper (PD-F02-13, answers OQ-F06-5).** A mapper in `permissions/` fills S-03 from `Draft`. The F06 draft editor does not become S-03.
4. **Gate.** `Draft.gateName` is matched **exactly** against `listActiveGates`. With no match, the gate is "please choose".
5. **Times.** One-time times are converted as in FD-02.06. Recurring times are kept as local values. P-F06 checks the 7-day limit in the device time zone, so a "complete" draft can still fail the 168-hour rule here. S-03 is authoritative (note for P-F06, review m-19).
6. **`createdVia` (PD-F02-9).**
   - The stored values are `FORM` and `AI_DRAFT` (Master E-04).
   - Draft source `GEMINI` or `LOCAL_ENGINE` → `AI_DRAFT`. Source `MANUAL` → `FORM`.
   - P-F06's AC-13.7 and §11.4 still say "MANUAL"; aligning them is a follow-up for Lior.
7. **Save.** The request key is the draft ID (FD-02.16).
8. **After success.** The draft is deleted. If the deletion fails, the permission stays, the app shows "Permission created; the draft could not be removed", and converting the draft again returns the same permission.
9. **Next screen.** See §8.4.

### 8.4 After saving: S-04 or S-05 (answers Q-7)

**P-F02 owns the navigation** from S-03 and S-04 to S-05. It uses a route constant that P-F03 provides. Lior builds no P-F02 code. **Done** in PR #18 (merged; P-F03 and P-F05 revision 3): P-F03 §8 gives this navigation to P-F02 (PD-F02-25).

- **Local slice, and until P-F03's S-05 exists:** S-04 opens after create. There is no Share or QR, because there is no link.
- **With the backend and P-F03:** S-05 opens after create.

---

## 9. User Stories and Use Scenarios

Types: **H** happy path · **E** error · **X** edge case.

**Layers:**

- **unit**: domain functions and the local repository.
- **widget**.
- **integration**: in-app composition.
- **backend**: SQL functions and row-level rules, using P-F04 §13.1's harness.
- **E2E**.
- **manual**.

**Earliest** is the first level at which a criterion can run:

- **local**: the S2 or S3 slice on the local repository;
- **+backend**: after Q-09 and the backend adapter;
- **+P-F03**;
- **+P-F04**.

**Slice** (review N-4): "local (S2)" and "local (S3)" name the sprint slice a local criterion belongs to. Where one criterion has parts in both, each part is named.

**Vectors** (review N-m20): criteria written as arrows (input → result) are test vectors; where a row exists in the shared fixture (§13.2) the test reads it from there. Rewriting them as Given/When/Then is deferred to a later revision.

Master criteria keep their full text (Master PRD §9.1). If part of one cannot run in the local slice, that part is marked *deferred*, and the criterion that carries it is named. New criteria are marked *new*. Tests assert error **codes and message keys**, not English text (architecture §4).

**US-01** — As a resident, I want to create a one-time permission for my guests, so that they can enter on the evening of the visit without me opening the gate.

| ID | Type | Criterion | Test layer | Earliest |
|---|---|---|---|---|
| AC-01.1 | H | Given an approved resident and an active gate "Main", when they create a one-time permission for "Noa" on Fri 19:00–23:59 at "Main" with limit 2, then it is saved and displayed as `SCHEDULED` (or `ACTIVE` if the start has already passed), its link is generated, and it appears in the list (S-02) with "2 of 2 openings left". *Deferred part:* "its link is generated" is carried by AC-01.20 | unit + widget | local (S2; link: +backend +P-F03) |
| AC-01.2 | E | Given the creation form, when the end time is before or equal to the start, or more than 7 days after it, then the form shows an inline error on the end field, the Save button stays disabled, and nothing is saved | unit + widget | local (S2) |
| AC-01.3 | X | Given the creation form, when the guest name is empty or only spaces, or no gate is selected, then an inline "required" message is shown and nothing is saved | widget | local (S2) |
| AC-01.4 | E | Given no internet connection, when the resident taps Save, then the app shows "No connection. Your permission was not saved.", keeps everything entered, and offers Retry. No link exists until the save succeeds. *(Local slice: simulated with a fake repository that throws `permission-unavailable`. The "no link" part is carried by AC-01.20)* | widget | local (S2) |
| AC-01.5 | X | Given a slow connection, when the resident taps Save twice quickly, then exactly one permission is created: the button is disabled while the save is in progress, and a repeated save with the same request ID returns the first result without creating another permission or link (FR-16) | widget + unit; backend for the unique key | local (S2) |
| AC-01.6 *new* | X | Start Sun 17 Jan 2027 10:00, end Sun 24 Jan 2027 10:00 (168 h, no clock change) → saves. End 10:00:00.001 → `validUntil` / `windowTooLong` | unit | local (S2) |
| AC-01.7 *new* | X | Asia/Jerusalem:<br>• Sun 24 Oct 2027 10:00 → Sun 31 Oct 2027 10:00 is **169 h** → `windowTooLong`, nothing saved.<br>• Sun 24 Oct 10:00 → Sun 31 Oct **09:00** (exactly 168 h across the change) → saves.<br>• Tue 23 Mar → Tue 30 Mar 2027 10:00 (167 h) → saves. | unit | local (S2) |
| AC-01.8 *new* | E | Local start Fri 26 Mar 2027 02:30 → `validFrom` / `timeDoesNotExist`. No request is sent | unit + widget | local (S2) |
| AC-01.9 *new* | X | Local start Sun 31 Oct 2027 01:30 → the stored instant is the first one (22:30Z on 30 Oct); S-04 shows 01:30 | unit | local (S2) |
| AC-01.10 *new* | X | **Limits:** 0, 21 and 2.5 are rejected (`outOfRange`); 1 and 20 save.<br>**Guest name:** 60 code points saves, 61 is rejected (`tooLong`). The vectors include Hebrew with niqqud (each mark counts) and an emoji (one code point = 1). | unit | local (S2) |
| AC-01.11 *new* | X | One active gate → pre-selected. Two → none pre-selected, and Save shows "required" until one is chosen | widget | local (S2) |
| AC-01.12 *new* | E | A caller with role `ADMIN`, or with membership `NONE`, `PENDING`, `REJECTED` or `REMOVED`, calls any of the operations below, also directly on the repository or server → `permission-not-allowed`, nothing changes:<br>• create, list, get<br>• `setNotifyOnEntry`<br>• suspend, resume, cancel | unit; backend | local (S2; the `setNotifyOnEntry` row: S3) |
| AC-01.13 *new* | E | Resident B uses resident A's permission ID, and separately an ID that does not exist → both give `permission-not-found` with the same response shape; nothing changes | unit; backend | local (S2) |
| AC-01.14 *new* | E | A client writes `usedOpenings` or `storedStatus` directly → denied | backend | +backend |
| AC-01.15 *new* | H | A complete draft (source `LOCAL_ENGINE`, gate "Main gate") → "Create permission" → S-03 → Save → exactly one permission with `createdVia = AI_DRAFT`, the draft deleted, S-04 opened. A `MANUAL`-source draft gives `FORM`. Uses P-F06's real `LocalDraftRepository` over in-memory storage | integration | local (S3) |
| AC-01.16 *new* | X | A draft whose gate name matches no active gate → gate "please choose"; Save disabled until a gate is chosen | widget | local (S3) |
| AC-01.17 *new* | X | A draft that was already converted (its deletion failed) is converted again → the existing permission is returned, "This draft was already turned into a permission" is shown, the draft is deleted, S-04 opens; there is still one permission | unit + widget | local (S3) |
| AC-01.18 *new* | X | An incomplete draft → no "Create permission". In a composition without the hook → no button at all (AC-13.23) | widget | local (S3) |
| AC-01.19 *new* | H | One permission in each derived status:<br>• S-02 opens on **Active**, which shows `ACTIVE` and `SCHEDULED`.<br>• Suspended shows `SUSPENDED`. Ended shows `EXPIRED`, `EXHAUSTED` and `CANCELLED`.<br>• Order is newest first; equal `createdAt` values are ordered by `id`.<br>• With no permissions, the empty state explains how to create the first one. | widget | local (S2) |
| AC-01.20 *new* | E | Backend. **Without a fault:** a create gives exactly one permission and one invitation, and `linkFor` returns its link (the positive part of AC-01.1, review N-m9). **With the fault hook** after the permission insert and before the invitation insert:<br>• nothing is stored and no link exists;<br>• a retry with the same request ID gives exactly one permission and one invitation (unique on `permissionId`). | backend | +backend +P-F03 |
| AC-01.21 *new* | X | FakeClock: end = now → `validUntil` / `endInPast`. End = now + 1 ms → saves | unit | local (S2) |
| AC-01.22 *new* | E | A save that committed but whose answer was lost, then the resident edits a field and retries:<br>• the form uses a **new** request ID, so a second permission is created on purpose.<br>A crafted retry with the **same** ID and a different payload → `permission-request-reused`, nothing changes. | unit + widget; backend | local (S2) |
| AC-01.23 *new* | X | Residents A and B use the same request ID → two independent permissions | unit; backend | local (S2) |
| AC-01.24 *new* | E | A crafted `gateId` sent directly to the repository → `permission-invalid` (`gate` / `gateInactive`), nothing saved. Cases:<br>• unknown<br>• inactive<br>• another community's | unit; backend | local (S2) |
| AC-01.25 *new* | X | Two concurrent creates with the same request ID on the local repository → one permission | unit | local (S2) |
| AC-01.26 *new* | E | Offline:<br>• S-02 and S-04 show the cached data read-only, with the banner message key and the last update time.<br>• Create, suspend, resume, cancel and the toggle are blocked with a message.<br>• Entered data is kept. | widget | +backend (FD-02.14) |
| AC-01.27 *new* | E | A production release build with the local backend refuses to start, so `LocalPermissionRepository` is never reachable there (the guard of AC-14.17, review N-m3) | unit (composition root) | local (S2) |
| AC-01.28 *new* | E | One stored record is unreadable (damaged JSON or another schema version) → it is skipped and the other permissions load. Damaged storage as a whole → an empty list, not a crash (like P-F06's AC-13.24, review N-m3) | unit | local (S2) |
| AC-01.29 *new* | E | A draft is converted, but deleting the draft fails → the permission stays, "Permission created; the draft could not be removed" is shown, and converting the draft again returns the same permission (§8.3 step 8, review N-m16) | unit + widget | local (S3) |
| AC-01.30 *new* | X | Routes (review N-m17):<br>• `/permission/:permissionId` opens S-04; an unknown or foreign ID shows "This permission no longer exists".<br>• After a successful create on `/permissions/new`, S-04 replaces S-03.<br>• `/permissions/new?draftId=…` opens S-03 filled from that draft; a missing draft shows "This draft no longer exists" and a blank form.<br>• Without P-F02 in the composition root, `/permission/:permissionId` does not exist and S-03 is a placeholder | widget | local (S2; `draftId`: S3) |

**US-02** — As a resident, I want to give my cleaner recurring access on Tuesdays 08:00–12:00, so that I don't have to be home to let them in.

| ID | Type | Criterion | Test layer | Earliest |
|---|---|---|---|---|
| AC-02.1 | H | Given a recurring permission for Tuesdays 08:00–12:00 from 1 Dec 2026 to 31 Mar 2027 with limit 40, when the guest requests an opening on Tue 1 Dec 2026 at 09:15 (community time zone), then it is granted and the used count becomes 1. *(The window part is also unit-tested in AC-02.10)* | backend (P-F04 suite) | +backend +P-F04 |
| AC-02.2 | E | Given the same permission, when the guest requests an opening on a Wednesday, or on a Tuesday at 12:01, then it is denied with `OUTSIDE_HOURS`, the page shows "Your access is on Tuesdays 08:00–12:00. Next: Tue 8 Dec 08:00", and the used count does not change. *(The next-window value is unit-tested in AC-02.13)* | backend + E2E | +P-F04 |
| AC-02.3 | X | Given the creation form, when the resident sets a window that crosses midnight (e.g. 22:00–02:00) or selects no weekday, then the form explains that the window must start and end on the same day (current limitation, Q-08) or that a weekday is required, and nothing is saved. *(Message keys: `endTime` / `windowCrossesMidnight`; `daysOfWeek` / `required`)* | unit + widget | local (S3) |
| AC-02.4 | X | Given a window 08:00–12:00, when a request is made at exactly 08:00:00 or exactly 12:00:00, then 08:00:00 is granted and 12:00:00 is denied (the window is start-inclusive and end-exclusive). *(The window function is unit-tested; the request is tested with P-F04)* | unit; backend | local (S3) |
| AC-02.5 *new* | H | Tuesdays 08:00–12:00, 1 Mar–30 Apr 2027: Tue 23 Mar and Tue 30 Mar at 09:00 local time (before and after the change) → both inside | unit; backend | local (S3) |
| AC-02.6 *new* | X | Range Tue 1 Dec–Tue 29 Dec 2026, Tuesdays 08:00–12:00:<br>• 29 Dec 11:59:59.999 → inside, `ACTIVE`.<br>• 29 Dec **12:00:00** → `EXPIRED`, and a request then is denied with `EXPIRED`.<br>• 1 Dec 07:59:59.999 → `SCHEDULED`. | unit; backend | local (S3) |
| AC-02.7 *new* | E | Errors that leave nothing saved:<br>• the end of the last window is in the past → `endDate` / `rangeEnded`;<br>• the range contains no selected weekday → `daysOfWeek` / `noWindowInRange`. | unit + widget | local (S3) |
| AC-02.8 *new* | X | 365 dates (1 Jan–31 Dec 2027) save, and 366 are rejected (`rangeTooLong`). Limit 500 saves, and 501 is rejected | unit | local (S3) |
| AC-02.9 *new* | X | Monday = 1 and Sunday = 7, both in Dart and in SQL (`isodow`). A draft's `[2]` pre-fills the Tuesday chip | unit; backend | local (S3) |
| AC-02.10 *new* | X | **DST window vectors** (§13.2) for windows 01:30–02:30 and 02:00–04:00. Expected results:<br>**Fri 26 Mar 2027:**<br>• local 01:59 → inside 01:30–02:30<br>• the next instant is local 03:00 → inside 02:00–04:00<br>• 04:00 → inside neither<br>**Sun 31 Oct 2027:**<br>• first 01:30 → inside 01:30–02:30<br>• second 01:30 → inside 01:30–02:30<br>• 02:00 → inside both<br>• 02:30 → inside 02:00–04:00 only<br>• 04:00 → inside neither | unit; backend | local (S3) |
| AC-02.11 *new* | X | A range whose first date was yesterday and whose last window is in the future → saves; the status follows FD-02.08 | unit | local (S3) |
| AC-02.12 *new* | X | Window 20:00–24:00: local 23:59:59.999 → inside; 00:00 the next day → outside. A start of 24:00 is rejected | unit | local (S3) |
| AC-02.13 *new* | X | `nextWindow` and remaining openings, table-driven:<br>**One-time** (S2):<br>• `SCHEDULED` or `ACTIVE` → [`validFrom`, `validUntil`]<br>• `EXHAUSTED`, `SUSPENDED`, `CANCELLED`, `EXPIRED` → none<br>**Recurring**, Tuesdays 08:00–12:00, 1 Dec 2026 – 31 Mar 2027, limit 40 (S3):<br>• inside a window → the current one<br>• Wednesday → Tue 8 Dec 08:00–12:00<br>• last window passed → none<br>• suspended, exhausted or cancelled → none<br>• used 9 of 40 → 31<br>• a window 02:30–04:00 on Fri 26 Mar 2027 (spring gap) → shown from 03:00 (00:00Z) | unit | local (one-time rows: S2; recurring rows: S3) |

**US-03** — As a resident, I want to suspend a permission and resume it later, so that I can block access temporarily without recreating anything.

| ID | Type | Criterion | Test layer | Earliest |
|---|---|---|---|---|
| AC-03.1 | H | Given an `ACTIVE` permission with 3 of 5 openings used, when the resident suspends it, then any request is denied with `SUSPENDED`. After the resident resumes it, a request inside the window is granted and the count becomes 4 of 5. The count was not reset. *(Lifecycle part: local. Grants: P-F04)* | unit; backend | local (S2; grants: +P-F04) |
| AC-03.2 | E | Given the resident suspends a permission while the device is offline, when the action fails, then the status shown does not change, "Not suspended: no connection" is displayed, and Retry is offered | widget | local (S2) |
| AC-03.3 *new* | H | `SCHEDULED` → suspend → `SUSPENDED` → resume before the start → `SCHEDULED` | unit | local (S2) |
| AC-03.4 *new* | X | Resume after the end → `EXPIRED`. Resume with used = limit → `EXHAUSTED`. The counter is unchanged | unit | local (S2) |
| AC-03.5 *new* | E | Rejected with `permission-invalid-transition`, with the status and the counter unchanged:<br>• suspend on `EXPIRED`, `EXHAUSTED` or `CANCELLED`;<br>• **resume on `CANCELLED`**. | unit; backend | local (S2) |
| AC-03.6 *new* | X | Suspend on `SUSPENDED`, or resume on `ACTIVE` → success, no change | unit | local (S2) |
| AC-03.7 *new* | E | A `REMOVED` resident calls resume (AC-10.6), suspend or cancel → `permission-not-allowed` | unit; backend | local (S2) |
| AC-03.8 *new* | X | Precedence table for the status function:<br>• cancelled + expired → `CANCELLED`<br>• suspended + expired → `SUSPENDED`<br>• expired + used = limit → `EXPIRED`<br>• used = limit + before start → `EXHAUSTED`<br>• before start → `SCHEDULED`<br>• otherwise → `ACTIVE`<br>One-time at exactly `validUntil` → `ACTIVE`; 1 ms later → `EXPIRED` | unit | local (S2) |
| AC-03.9 *new* | X | Device clock two days ahead → the statuses on S-02 and S-04 match the server's `status` and `serverTime` | backend + widget | +backend |
| AC-03.10 *new* | X | A suspend and a cancel arrive at the same moment on the local repository. The calls run one after the other, so the final state is always `CANCELLED`:<br>• suspend first → both calls succeed;<br>• cancel first → the suspend returns `permission-invalid-transition`.<br>Each call returns a consistent view | unit | local (S2) |

**US-04** — As a resident, I want to cancel a permission permanently, so that a guest I no longer trust can't get in.

| ID | Type | Criterion | Test layer | Earliest |
|---|---|---|---|---|
| AC-04.1 | H | Given an active permission, when the resident confirms Cancel, then the status becomes `CANCELLED` within 2 s. Its link page shows "This invitation was cancelled by your host", and any open request is denied with `CANCELLED`. **Measurement:**<br>• from the tap on the dialog's confirm button to S-04 showing `CANCELLED`;<br>• on the NFR-01 device, whose model is recorded in `TEST_REPORTS.md`, with the NFR-01 network profile;<br>• 95th percentile of 50 trials.<br>*(The link page and denial parts are carried by P-F04 AC-08.8)* | widget (local); manual timing | local (S2; timing: +backend; link page: +P-F04) |
| AC-04.2 | X | Given a cancelled permission, when the resident looks at it, then the Suspend and Resume actions are not available. A repeated cancel request (e.g. from a second device) changes nothing and returns success | widget + unit | local (S2) |
| AC-04.3 | X | Given the resident taps Cancel, when the confirmation dialog appears and they tap "Keep", then nothing changes | widget | local (S2) |
| AC-04.4 *new* | X | A cancel and a gate-open request race (P-F04 concurrency harness, ≥ 100 repeats). Either the grant commits first and is counted once, or the request is denied with `CANCELLED`. No grant is counted after the cancel has committed | backend | +backend +P-F04 |

**FR-29, P-F02's part** (story US-06 belongs to P-F05; these criteria are feature-scoped, like PR #18's `AC-F0x`):

| ID | Type | Criterion | Test layer | Earliest |
|---|---|---|---|---|
| AC-F02.1 | H | A new permission has `notifyOnEntry = true` unless the resident turned it off on S-03 | unit + widget | local (S3) |
| AC-F02.2 | H | On S-04, turning the toggle off persists after a reload. The stored flag is the one P-F05 reads | unit + widget | local (S3) |
| AC-F02.3 | E | For a cancelled permission the toggle is hidden. A direct `setNotifyOnEntry` call → `permission-invalid-transition`. Another resident's ID → `permission-not-found` | unit; backend | local (S3) |

**Related criteria owned by other features:**

- AC-10.2 and AC-10.6 (P-F01): through FD-02.01.
- AC-13.4 (server part) and AC-13.7 (P-F06): through §8.3.
- AC-05.4 (P-F03).
- AC-07.x and AC-08.x (P-F04).

**Use scenarios:**

- **A (S2 slice):** S-02 empty → S-03 one-time → save → S-04 → suspend → resume → cancel → filter Ended.
- **B (S3):** draft → "Create permission" → S-03 pre-filled → save → S-04 → the draft is gone.
- **C (with P-F04):** a recurring permission for the cleaner; requests inside and outside the window.

---

## 10. Screens and User Experience

Wireframes: Master PRD Diagrams 5a and 5b; they are not redrawn.

| Screen | P-F02 part | Integration point (shared code is Lior's; §11.5) |
|---|---|---|
| S-02 Resident home | The permission list panel with filters (FR-14) | Lior's Home screen embeds `PermissionListPanel` when a `PermissionRepository` is registered; otherwise it keeps its current placeholder |
| S-03 Create permission | One-time (S2) and recurring (S3) form; draft pre-fill; `notifyOnEntry` | The existing route `/permissions/new`, plus an optional `draftId` query parameter |
| S-04 Permission details | Status, remaining openings, next window, actions by status, the **"Notify me on entry" toggle** (hidden when cancelled), the cancel dialog, recent activity (P-F05, later) | **New route `/permission/:permissionId`** (singular). It cannot shadow `/permissions/new` or `/permissions/describe` |

| Screen | State | What the resident sees | Source |
|---|---|---|---|
| S-02 | Loading / empty / empty filter | Progress, with cached items meanwhile; how to create the first permission; "no permission has this status" | FR-14, NFR-14 |
| S-02, S-04 | Offline | Read-only cache, banner "Offline: last updated hh:mm", actions blocked with a message | FD-02.14, AC-01.26 |
| S-03 | Field error | An inline error with a message key (§11.2, error codes), and Save disabled | AC-01.2, AC-01.7, AC-01.8, AC-02.3, AC-02.7 |
| S-03 | Saving / failed / rejected / already converted | Progress with Save disabled; the AC-01.4 text with Retry; the server's field errors; the AC-01.17 message | AC-01.4, AC-01.5, AC-01.17 |
| S-03 | Time zone missing | "Time zone not available", Save disabled | FD-02.06 |
| S-04 | Actions by status | Active or scheduled: Suspend, Cancel, and Share/QR when P-F03 exists. Suspended: Resume, Cancel. Expired or exhausted: Cancel. Cancelled: none, and no toggle | FD-02.10, FD-02.13 |
| S-04 | Action in progress / failed | The button disabled with progress; on failure the status is unchanged, with a message and Retry | AC-03.2 |
| S-04 | Cancel dialog | "Keep" and "Cancel permission". The text explains: cancel and create a new permission to change details | FR-11, AC-04.3 |

**RTL and accessibility** (NFR-15, NFR-17):

- Hebrew right-to-left layout.
- Times, counts and ranges are isolated left-to-right units.
- Weekday chips run Sunday→Saturday from right to left, with spoken labels, wrapping 4 + 3 when needed.
- 24:00 is spoken and shown as "end of day".
- Touch targets ≥ 48×48 dp; contrast ≥ 4.5:1.
- Status is never shown by colour alone; layouts work at 200% font size.

---

## 11. Data and External Interfaces

### 11.1 Entities

| Entity | Use in P-F02 | Notes |
|---|---|---|
| E-04 Permission | Written (create, lifecycle, `notifyOnEntry`) and read | `createdVia` is `FORM` or `AI_DRAFT` (PD-F02-9). The server writes the counter and the status. Unique (`residentId`, `createRequestId`), with the server-only `created_notify_on_entry` (FD-02.16). `notifyOnEntry` is the only per-permission notification flag (PD-F02-18) |
| E-06 RecurrenceRule | Written with a recurring permission | `daysOfWeek` ISO 1–7. `startTime` 00:00–23:59; `endTime` up to 24:00 (Postgres `time` accepts `24:00:00`) |
| E-07 Invitation | Created with the permission, in the same server transaction (FD-02.18) | P-F03's routine; none in the local slice |
| E-01 Community | Read through `CommunityContext` | `timeZone` (PD-F02-20) |
| E-02 User | Read | Role and membership (FD-02.01) |
| E-03 Gate | Read through `GateRepository.listActiveGates` | |
| E-08 AccessEvent | Read for S-04's recent activity | P-F05's read side; later |
| `PermissionDraft` (P-F06, local) | Read, then deleted | §8.3 |

### 11.2 Interfaces

**Which contract wins (PD-F02-10).** `BACKEND_ARCHITECTURE.md` §3.5 is the baseline:

- instants for `validFrom` and `validUntil`;
- the failure codes `permission-invalid` (with its `PermissionFieldError` list), `permission-not-allowed` and `permission-unavailable`.

P-F02 extends it **additively** in one contract PR. That PR changes §3.5 and `domain/` together and tags Lior (integration guide §4.3); it is High tier.

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| `createOneTimePermission` (§3.5, return type widened) | `NewOneTimePermission` (instants; `notifyOnEntry` default **true**, PD-F02-11; `createdVia`), `clientRequestId` | `PermissionView` | `permission-invalid`, `permission-not-allowed`, `permission-unavailable`, `permission-request-reused` *(added)* | S-03 |
| `createRecurringPermission` *(added, S3)* | `NewRecurringPermission` (local dates, ISO `daysOfWeek`, local `startTime`, `endTime` ≤ 24:00, …), `clientRequestId` | `PermissionView` | as above | S-03 |
| `listMyPermissions` (§3.5, return type widened) | — | `List<PermissionView>`, newest first (FD-02.12) | `permission-not-allowed`, `permission-unavailable` | S-02 panel |
| `getPermission` *(added)* | `permissionId` | `PermissionView` | `permission-not-found` *(added)*, `permission-not-allowed`, `permission-unavailable` | S-04 |
| `suspendPermission`, `resumePermission`, `cancelPermission` *(added)* | `permissionId` | `PermissionView` | `permission-invalid-transition` *(added)*, `permission-not-found`, `permission-not-allowed`, `permission-unavailable` | S-04 |
| `setNotifyOnEntry` *(added, S3)* | `permissionId`, `bool` | `PermissionView` | the same as suspend | S-04 |
| `PermissionView` *(added type)* | — | `permission`, `status` (never null), `nextWindowStart`, `nextWindowEnd`, `remainingOpenings`, `serverTime` | — | all of the above |
| `derivePermissionStatus`, `nextWindow`, `isInsideWindow` *(added, pure functions in `permissions/domain/`)* | permission, recurrence rule, `now`, time-zone location | status / window / bool | — | local repository; tests. SQL twins in the backend (§11.3) |
| `CommunityContext.current` *(added, shared, PD-F02-20)* | — | `id`, `name`, `timeZone` | `community-unavailable` | S-03, the mapper, status display |
| `GateRepository.listActiveGates` (§3.3, unchanged) | `communityId` | active gates | `gates-unavailable` | S-03, the mapper |
| `DraftRepository.get` / `delete` (§3.4, unchanged) | `id`, `ownerUserId` | `PermissionDraft?` / — | `draft-storage` | the mapper |

**New field error codes** (added to `PermissionFieldErrorCode`; `PermissionField` gains `startDate`, `endDate`, `daysOfWeek`, `startTime` and `endTime`). Every one has a message key in Hebrew and English:

- `timeDoesNotExist`
- `windowCrossesMidnight`
- `rangeEnded`
- `rangeTooLong`
- `noWindowInRange`
- `timeZoneUnavailable`

The existing codes (`required`, `tooLong`, `gateInactive`, `endNotAfterStart`, `windowTooLong`, `endInPast`, `outOfRange`) are reused.

### 11.3 Before and after the backend

- **Local (S2/S3; PD-F02-3; D-53, Proposed).** `LocalPermissionRepository` in `lib/features/permissions/data/local/`:
  - **Demo-only.** Development and demo flavors only; a production release build cannot reach it.
  - **Authorisation and idempotency.** It applies FD-02.01, FD-02.10 and FD-02.16. It serialises its writes, so concurrent calls are atomic (AC-01.25, AC-03.10).
  - **Storage.** `shared_preferences`, keyed by owner.
  - **No invitation and no link.** `usedOpenings` stays 0: gate opening never runs in the app (architecture §7). `EXHAUSTED` is tested with fixtures.
  - **Not security.** It is a stand-in. Every rule is enforced again by the server.
  - **Test seams** (review N-m19). The repository receives its collaborators: storage, `Clock`, a `currentUser` function, the `GateRepository`, the `CommunityContext` and a permission-ID source. S-03's controller receives the request-ID source (`newClientRequestId` by default). Fault doubles are plain test classes: a repository whose actions fail with `permission-unavailable` (AC-03.2), and a draft repository whose delete fails (AC-01.29). AC-01.22's "committed but the answer was lost" is modelled by a double that saves through the real repository and then throws `permission-unavailable`.
- **Backend (Supabase Free, D-34 Confirmed; after the shared Supabase project setup and the open items of GitHub issue #23).**
  - One RPC per operation, and the owner from `auth.uid()`.
  - The create functions call `create_invitation` in the same transaction.
  - The window, status and next-window SQL functions mirror the Dart ones. Each takes the instant `t` explicitly, and callers pass `porta_now()` (FD-02.17, review N-3). They are **owned by P-F02** and also called by P-F04's gate-open function. Both versions are checked against the shared vectors.
  - Row-level rules deny client writes to the counter and the status.
  - The swap changes only `lib/app/dependencies.dart`.

### 11.4 Dependencies and zero cost

**Dependencies:**

- **P-F01:** the session, role and membership.
- **The shared community read model (Lior):** gates and `CommunityContext`.
- **P-F06:** drafts.
- **P-F03:** the `create_invitation` SQL routine, `linkFor`, and S-05.
- **P-F04:** grants and the counter.
- **P-F05:** recent activity, the global notification switch, the push.
- **Library:** the free pub.dev package `timezone`, **pinned to an exact version** (no caret) when it is added, with a canary unit test that fails if its Asia/Jerusalem data is stale (§13.2). Adding a dependency is Medium by type; this PR is High anyway.

**Zero cost (D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| Local slice: none | — | — | No account, no network | — |
| `timezone` package | Open-source library, no account | — | No network calls | Not applicable |
| Later: Supabase Free (D-34, **Confirmed** 15 Dec 2026, Q-09 resolved) | Free plan: Postgres, Auth, functions. The pricing page (checked Dec 2026) lists unlimited API requests and 5 GB egress | A few hundred calls a day for three developers and demo users. Quotas are re-checked when the shared Supabase project is set up | No billing account is attached; Firebase Blaze is excluded | The project pauses after a week without activity (R-05): regular use and a day-before check (NFR-13). If not viable: Cloudflare Workers Free + D1, or a scope decision. Never a paid plan |

### 11.5 Changes in shared code (Lior's scope; each is a small PR that he reviews)

1. **`CommunityContext`** (`lib/features/community/domain/`), with `id`, `name` and `timeZone`. Its local implementation reads `LocalSeed`. It is added to the composition root.
2. **`DraftConversionLauncher`**: an optional hook in the composition root, read by P-F06's draft editor (§8.3).
3. **S-02:** Home embeds `PermissionListPanel`.
4. **Router:** the route `/permission/:permissionId` and the `draftId` query parameter on `/permissions/new`.
5. **Integration guide §2:** register `lib/features/permissions/` with its owner.

**Status (15 Dec 2026).** All five are written in PR #20 (merged), as small additive changes that Lior reviewed there (his implementation approval on PR #17). Q-5, who writes them, is still for Lior to record.

---

## 12. Platforms and Device Capabilities

- **Platform:** a Flutter app. **Android is the only verified platform** (D-36). Minimum Android 8.0 / iOS 15 is Proposed (D-37).
- **Capabilities used:** local storage (the cache and the local repository) and the date and time pickers.
- **Capabilities not used:** camera, location, deep links.
- **Used indirectly:** notifications (only the flag; P-F05 sends) and the share sheet (P-F03).
- **No runtime permission is needed.**
- **When something is missing:**
  - **Unreadable cache:** the list is fetched from the repository again; an unreadable local record is skipped and reported.
  - **Unknown time zone:** S-03 refuses to save.

---

## 13. Non-Functional Requirements

| NFR | Requirement (Master PRD §13) | How it is checked |
|---|---|---|
| NFR-03 | Cold start ≤ 3 s; S-02 shows cached items first | 10 timed launches |
| NFR-04 | The server decides; no client writes to the counter or the status | AC-01.12–AC-01.14, AC-01.24 |
| NFR-07 | Each request ID is processed at most once | AC-01.5, AC-01.20, AC-01.22, AC-01.25 |
| NFR-12 | Status from the server clock | AC-03.9 |
| NFR-14 | Offline: read-only, actions blocked, data kept | AC-01.4, AC-01.26, AC-03.2 |
| NFR-15, NFR-17 | Accessibility; Hebrew RTL; dd/MM 24-hour; zone labelled | Widget semantics tests, a TalkBack pass, visual review |
| NFR-16 | Create and share a recurring permission in a median of ≤ 90 s; every error says what to do | Usability test, Sprint 4 |
| NFR-18 | Every P-F02 branch of Diagram 3 has an automated test | P-F04 §13.1 suite |
| NFR-22 | DartDoc, `dart format`, `flutter analyze`, tests in CI | CI |

### 13.1 Testing requirements

**Who writes the tests:** the feature owner, with Claude Code. Lior reviews.

**Conventions (m-12):**

- **Locations.** Tests go in `test/features/permissions/{domain,data,presentation}/`, and the shared vectors in `test/fixtures/` (§13.2).
- **Helpers.** Reuse `test/helpers/fake_clock.dart` and `pump_app.dart`.
- **Time-zone data.** Every test that uses time zones calls `tz.initializeTimeZones()` in `setUpAll`.
- **Assertions.** Tests assert codes and message keys.
- **Integration tests.** They use P-F06's real local repositories over in-memory storage, not fakes (AC-01.15).

**What is tested at each layer:**

- **Unit:**
  - the validator
  - the time-zone conversion
  - the window, status and next-window functions
  - lifecycle transitions
  - idempotency and the payload rule
  - the local repository's authorisation and concurrency
  - the draft mapper
- **Widget:** S-02 filters, empty and offline states; S-03 errors, draft banner, "time zone not available"; S-04 actions by status, the toggle, the cancel dialog.
- **Backend** (after the shared Supabase project setup and the open items of GitHub issue #23, using **P-F04 §13.1's harness**: test clock, fault hook, concurrency runner):
  - row-level rules
  - the create and lifecycle functions
  - the invitation-in-the-same-transaction rule
  - the SQL window, status and next-window twins against the shared vectors

**Negative cases:**

- invalid, expired, suspended, cancelled and exhausted permissions
- a removed or pending caller, an administrator
- another resident's ID, a crafted gate
- a reused request ID with another payload
- double submission
- a concurrent cancel and grant

**Review level (m-13):** **deep** for everything in P-F02, including the local slice. The local repository enforces authorisation and idempotency, which `AGENTS.md` §9 lists as critical logic. Findings go to `REVIEW_LOG.md`.

### 13.2 Shared rule vectors (m-14)

**File:** `test/fixtures/permission_rule_vectors.json`. It is the single source of rule cases for the Dart unit tests now, and for the SQL tests later (loaded by the backend runner). It holds:

- **Limits:** the numbers of `PermissionLimits`, checked against the constant.
- **Weekdays:** `{"monday": 1, …, "sunday": 7}`. SQL must use `isodow`.
- **One-time cases:** {`zone`, `startLocal`, `endLocal`, `expect`: `ok` | error code}. These are AC-01.6–AC-01.9 and AC-01.21, including the exact-168 h autumn case (Sun 24 Oct 2027 10:00 → Sun 31 Oct 09:00, which is 07:00Z → 07:00Z).
- **Name cases:** strings with their code-point counts, including Hebrew with niqqud and an emoji (AC-01.10).
- **Window cases:** {`id`, `zone`, `firstDate`, `lastDate`, `days`, `start`, `end`, `nowUtc`, `inside`}. These are the AC-02.10 rows at the UTC instants 25 Mar 23:59Z, 26 Mar 00:00Z, 00:59Z and 01:00Z, and 30 Oct 22:30Z, 23:30Z, 31 Oct 00:00Z, 00:30Z, 01:59Z and 02:00Z, plus the 12:00:00 and 12:00:00.001 edges and the 24:00 end.
- **A time-zone canary:** 2027-03-26T00:00Z must be 03:00 (+03:00) in Asia/Jerusalem.
- **Formats** (review N-m16):
  - dates `yyyy-MM-dd`; local date-times `yyyy-MM-ddTHH:mm` with no zone; instants UTC ISO-8601 with `Z`;
  - time of day `HH:mm`, 24-hour, from `00:00` to `24:00`; `24:00` is valid only as an end (PD-F02-14);
  - a start equal to the end → `endTime` / `windowCrossesMidnight`; a start of `24:00` → `startTime` / `outOfRange`;
  - **trim** = remove Unicode whitespace on both sides. Dart's `String.trim()` and a Postgres `regexp_replace` on `[[:space:]]` must agree on every name vector; the exact definition waits for Q-7.

---

## 14. Assumptions, Constraints, Dependencies and Risks

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Assumption | A-02 | One community per user | Owner and community from the session |
| Assumption | A-09 | The defaults 2 and 20 fit entry and exit | Revisit after Q-02 |
| Assumption | A-10 | Demo communities use Asia/Jerusalem, stored per community | `CommunityContext` (PD-F02-20) |
| Constraint | D-38 | $0 | §11.4 |
| Constraint | D-36 | Android only | No iOS claims |
| Constraint | D-45 | P-F02 was on hold | Lifted for implementation by Lior's comment on PR #17 (15 Dec 2026); PD-F02-1 still to be recorded |
| Dependency | Supabase project setup, issue #23 | Provider chosen (D-34 Confirmed); project setup, write rules and shared interfaces still open | Local repository (§11.3) |
| Dependency | Q-18 | Resolved: D-57 (Daniel owns P-F02) | §1 |
| Dependency | P-F04 §13.1 | P-F02's backend tests (row-level rules, SQL twins, the create and lifecycle functions) run on P-F04's test harness: test clock, fault hook, concurrency runner (review N-m4) | Build the harness with the first backend PR |
| Dependency | P-F03 (PR #18) | `create_invitation` runs inside P-F02's create transaction. The token is server-side only. `findByToken` is not an app call. `linkFor` is for owners only | PD-F02-17. Cross-PR notes done in PR #18 (merged) |
| Dependency | P-F05 (PR #18) | P-F05 reads the E-04 flag and keeps no per-permission copy | PD-F02-18; done in PR #18 (merged) |
| Dependency | Shared code (Lior) | §11.5 | Small coordinated PRs |
| Risk | R-07 | Time-zone or DST bugs | Local-only recurring evaluation (PD-F02-15); the 168-hour rule; shared vectors and canary; a pinned package |
| Risk | R-15 | Contract mismatch with P-F03, P-F05, P-F06 or the backend | Architecture §3.5 wins; one contract PR; §8 and §11 spell out the hand-offs |
| Risk | R-03 | Double counting | FD-02.16; counting only in P-F04's transaction |
| Risk | **R-21** | M2 (six feature groups) is at risk while P-F02–P-F05 are on hold | Trimmed S2 slice; earliest-testable levels; Done measured per slice (G1) |
| Risk | **R-18 / Q-19** | The course requires three features per student | Daniel owns P-F02 and P-F04 (D-57); the third feature is for Lior and the team to settle (Q-19) |
| Risk | *new* | The local repository is mistaken for security | §11.3; deep review |
| Risk | *new* | The app's checks and the server's drift apart | Shared vectors (§13.2) run against both |

**Errors and edge cases**

| Situation | Handling | Covered by |
|---|---|---|
| Offline / backend unreachable | `permission-unavailable`; data kept; Retry | AC-01.4, AC-01.26, AC-03.2 |
| Double submission / lost answer | The same request ID returns the first result; an edited retry uses a new ID; a reused ID with another payload is rejected | AC-01.5, AC-01.22 |
| Concurrent actions | Atomic local writes; server row lock | AC-01.25, AC-03.10, AC-04.4 |
| Invalid input / crafted gate | Field errors; nothing saved | AC-01.2, AC-01.10, AC-01.24, AC-02.3, AC-02.7, AC-02.8 |
| Not allowed / not found | `permission-not-allowed` / `permission-not-found` | AC-01.12, AC-01.13 |
| DST | Instants for one-time; local wall-clock for recurring | AC-01.7–AC-01.9, AC-02.10 |
| Time zone missing | Save refused | FD-02.06 |
| Draft deleted, gate gone, or already converted | Message, "please choose", existing permission | AC-01.16, AC-01.17 |

---

## 15. Milestones and Open Questions

### 15.1 Milestones (proposal for sprint planning)

| Sprint | Planned deliverable | Status |
|---|---|---|
| S2 (13–26 Dec) | The contract, `CommunityContext`, the local repository, one-time create, the status functions, S-02 panel, S-04, lifecycle | **Implemented locally in PR #20** (merged); PRD still `DRAFT` |
| S3 (27 Dec–9 Jan) | Recurring permissions and DST, the draft hand-off, `notifyOnEntry`. The backend adapter once the shared Supabase project is set up (D-34 Confirmed) | Local parts **implemented early in PR #20** (Lior's authorisation); backend adapter waits for the Supabase project setup and issue #23 |
| S4 (10–23 Jan) | Hardening, the security review (G6), usability (G3). Feature freeze 23 Jan | Planned |
| M2 (30 Jan 2027, proposed) | **Feature done** (G1) | At risk (R-21) |

### 15.2 Open questions

| ID | Question | Owner · needed by |
|---|---|---|
| Q-18 | ~~Record the split~~ **Resolved 15 Dec 2026 by Lior (D-57):** Daniel: P-F02, P-F04; Avishag: P-F03, P-F05 | Lior · resolved |
| Q-19 | The third feature per student (R-18) | Lior and the team |
| Q-09 | ~~Which free backend?~~ **Resolved 15 Dec 2026 by Lior:** Supabase Free, no payment method, no paid fallback (D-34 Confirmed) | Lior · resolved |
| Q-08 | Overnight windows: same-day only for v1.0 (24:00 allowed as an end, PD-F02-14) | Team |
| Q-7 (review) | Guest-name length unit and the definition of "trim" (PD-F02-22). The local implementation counts code points and trims with Dart's `trim()` | Lior |
| Q-8 (review) | A recurring permission whose last window ends inside the repeated autumn hour: does `EXPIRED` latch, or can the second occurrence of that hour make it valid again? The local implementation does **not** latch (it re-evaluates the wall clock). Recommendation: latch, with vectors | Lior / Daniel |
| Q-9 (review) | After an unconfirmed save, an edited retry creates a second permission on purpose (AC-01.22). Recommendation: accept, and warn "An earlier attempt may have been saved" before an edited retry | Lior |

Closed in this revision (as proposals in §15.3):

- **OQ-F02-1** and review Q-3 → PD-F02-23.
- **Review Q-4** → PD-F02-24 and PD-F02-14.
- **Review Q-7** → §8.4 (PD-F02-25).

### 15.3 Proposed decisions

Each stays **Proposed** until Lior approves it **individually** and it is recorded in `DECISION_LOG.md` through a separate High PR (review Q-1). Merging this PRD confirms none of them.

| ID | Proposed decision | Why |
|---|---|---|
| PD-F02-1 | **Lift D-45 for P-F02 only.** P-F03–P-F05 stay on hold; P-F04 stays held | Lets P-F02 start locally without widening the scope. **Lior's decision** |
| PD-F02-2 | Record Q-18: Daniel owns P-F02 and P-F04 (Avishag: P-F03 and P-F05, as in PR #18) | Makes §1 final. **Done: D-57** (Lior, 15 Dec 2026) |
| PD-F02-3 | A local `PermissionRepository` under D-53 (Proposed) until the backend adapter exists (provider decided, D-34); `PermissionLimits` is the single source of the limits | Same path as P-F01 and P-F06 |
| PD-F02-4 | "At most 7 days" = 168 hours of elapsed time | Matches `PermissionLimits`; one rule for app and server |
| PD-F02-5 | A recurring range must contain a window, and its last window must end after now | Honest status; mirrors "end in the future" |
| PD-F02-6 | The one-time end is inclusive | Keeps Master check 6 unchanged |
| PD-F02-7 | A repeated action → success with no change; other disallowed transitions → `permission-invalid-transition` | Extends FR-11 to suspend and resume |
| PD-F02-8 | Every operation requires an approved resident; `REMOVED` users can do nothing | One rule |
| PD-F02-9 | `createdVia` = `FORM` / `AI_DRAFT`; a `MANUAL` draft → `FORM` | Master E-04 wins |
| PD-F02-10 | Architecture §3.5 wins; P-F02 extends it additively | One contract |
| PD-F02-11 | `notifyOnEntry` defaults to on | FR-29 |
| PD-F02-12 | A draft conversion uses the draft ID as the request key | One permission per draft |
| PD-F02-13 | OQ-F06-5: a mapper fills S-03; the F06 editor stays F06's | P-F06 stays independent |
| PD-F02-14 | A recurring window may end at 24:00 (end of day); a start may not | Windows such as 20:00–24:00 without losing the last minute; Postgres `time` supports 24:00 |
| PD-F02-15 | Recurring permissions are evaluated in local wall-clock time only; the recurring end is exclusive; a repeated autumn hour is inside both times | No local-to-instant conversion in the database; status and denial reason agree at the end boundary |
| PD-F02-16 | Idempotency key (resident, request ID); **E-04 amendment:** a server-only column `created_notify_on_entry`; the stored columns are compared, no payload hash (FD-02.16, D-66); a different payload with the same ID → `permission-request-reused`; an edited retry uses a new ID; a draft returns the existing permission | No silently dropped edits |
| PD-F02-17 | The server create function creates the invitation in the same transaction, unique on `permissionId`; the local slice has no link | FR-15, AC-01.4 |
| PD-F02-18 | P-F02 owns the per-permission `notifyOnEntry` flag on E-04 (`setNotifyOnEntry`); P-F05 owns the global switch and reads the flag | One source of truth |
| PD-F02-19 | Every read and write returns a `PermissionView` computed by the server | NFR-12 needs a contract |
| PD-F02-20 | A shared `CommunityContext` (`id`, `name`, `timeZone`) in the composition root | The session has no time zone |
| PD-F02-21 | An optional `DraftConversionLauncher` hook in the composition root | The button appears without `ai_draft/` importing `permissions/` |
| PD-F02-22 | Guest name length is counted in Unicode code points | Dart and Postgres agree. P-F06's sanitiser counts UTF-16 units, which is stricter for emoji; aligning it is a follow-up for Lior |
| PD-F02-23 | Administrators cannot create permissions, even for their own guests | Master §4; `isApprovedResident` |
| PD-F02-24 | A recurring range may start in the past | Like one-time permissions, whose start may have passed |
| PD-F02-25 | P-F02 owns the navigation to S-05 | D-39: Lior builds no P-F02 code |
