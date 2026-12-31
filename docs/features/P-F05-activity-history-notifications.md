# P-F05 — Activity history and notifications

> Feature PRD, 15-section structure (D-41). Cites Master PRD v2.2 instead of repeating it; if the two disagree, the Master PRD wins. Revision 2 (15 Dec 2026): addresses Lior's review on PR #18. **Revision 4 (30 Dec 2026) brings the progress up to date (§15).** **Revision 3 (15 Dec 2026): records the local slice that is now implemented (§15.1)**, for the course assignment of 15 Dec, which asks every student to specify and implement features in the shared app. **Owner: Avishag Yonatan** (D-57, 15 Dec 2026; Q-18 resolved). D-45 (Confirmed) put P-F02–P-F05 on hold for the current scope; the slice is built on P-F02's local slice (PR #20) and, like every PR, waits for Lior's review (`AGENTS.md` §4.1).
>
> **Server or app.** Access events are written **only by the server**, inside P-F04's gate-open transaction, and pushes are sent **only by the server** (FR-20, NFR-04, PD-F04-9, PD-F04-10). P-F05 owns the read side (S-06, `listMine`), the E-08 shape, the global notification switch and the device tokens. Any in-app event recorder is a local demo-only stand-in (D-53).
>
> **Writer rule (Lior, 21 Dec 2026, CONTRACTS §9.6).** Where this document says that P-F04's SQL writes E-08, read: Avishag's `porta_private` recording functions are the only writer, and P-F04's gate functions call them inside their own transaction. Details: `P-F05.2-server-activity-log.md`.

| Field | Value |
|---|---|
| Feature ID | P-F05 |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `APPROVED` by Lior on 31 Dec 2026 (D-61). Revision 4 brought the progress up to date and changed no requirement. The work is specified and approved in the sub-feature PRDs (§15) |
| Feature owner | **Avishag Yonatan (B), confirmed by D-57** (Lior, 15 Dec 2026; resolves Q-18). Daniel owns P-F02 and P-F04. Each feature owner implements their own feature and writes its database migrations, coordinated with Lior on the shared schema (D-57). Written confirmations: Daniel ([#23 comment](https://github.com/Lior-Karayev/porta/issues/23#issuecomment-7750756313)) and Avishag ([#23 comment](https://github.com/Lior-Karayev/porta/issues/23#issuecomment-7762805086)); recorded in D-62 (PR #35) |
| GitHub Issues | #47 (epic) · #63 (P-F05.2) · #64 (P-F05.5) · #65 (P-F05.3) · #71 (P-F05.4) |
| Last updated | 2026-12-31 |

## 1. Project Details and Team Members

P-F05 — Activity history and notifications. Old feature IDs covered: F-13, F-14 (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Avishag Yonatan (B), confirmed (D-57) | The E-08 event shape and the read-only `AccessEventRepository.listMine`. S-06 Activity with filters, loading, error, empty and offline states. The S-12 global switch. E-09 device-token registration, refresh and deletion. Tests | Claude Code |
| Contributing developer | Daniel Benfusi (A), owner of P-F02 and P-F04 (D-57) | P-F04's gate-open SQL writes every E-08 row, receipts and rate-limit summaries, inside the transaction (PD-F04-9, FD-04.11). P-F04's `gate-open` Edge Function sends the push after the commit (PD-F04-10). P-F02 owns the per-permission `notifyOnEntry` flag on E-04 and its toggles on S-03 and S-04 (PD-F02-18) | Claude Code |
| Contributing developer | Lior Karayev (C) | Home screen: the dismissible "enable notifications" tip (AC-06.2) is an integration point with Lior. S-12 Settings shell and sign-out (P-F01), where P-F05 deletes the device token. Review | Omnigent |

## 2. Product Summary and Vision

The resident sees who entered with their permissions and when, including refused attempts, and can get a notification when a guest enters. The history works fully even with notifications off.

## 3. Problem and Need

After handing out access, residents don't know whether the guest arrived or whether someone tried a dead link. The need: a trustworthy record of every attempt that nobody can edit, and an optional alert on entry.

## 4. Target Audience and User Types

| User type | May | May not |
|---|---|---|
| Resident | See events of their own permissions; filter; turn entry notifications on or off per permission (S-03, S-04) and all at once (S-12) | See other residents' events; write, edit or delete events |
| Administrator | See the recent events of their community's gates in S-10 (P-F04, FR-25) | Browse residents' Activity history (S-06) |
| Guest | — | See any history |
| System (server) | Write one receipt per gate-open request and the rate-limit summaries, inside the gate-open transaction; send the push after a granted commit | Change an event, except the summary's attempt count (system-only upsert) and the NFR-10 anonymisation of the guest name |

## 5. Existing Solutions and Differentiation

Gate systems log openings for the operator, not for the resident who invited the guest. Porta gives each resident their own history and an entry notification.

## 6. Goals and Success Metrics

| Goal | How P-F05 contributes |
|---|---|
| G1 | Every Must criterion in §9 passes its test |
| G2 | Contributes to G2: S-06 shows every stored receipt with its result and reason code. A replay (DUPLICATE_REQUEST) adds no receipt, rate-limited attempts appear as one summary per minute, and attempts with unresolvable links store no permission or gate (AC-06.5 to AC-06.8) |
| G6 | Contributes to G6: the app has no write path to events (NFR-04), and rule tests prove clients cannot write them |

## 7. Product Scope and Prioritization

| Item | Priority | Sprint slice or later |
|---|---|---|
| E-08 `AccessEvent` shape, agreed with P-F04, and the read-only `AccessEventRepository.listMine` | Must | **Done in the local slice (15 Dec)** |
| S-06 Activity: newest first, filter by permission and result; loading, error with Retry, empty and no-results states | Must | **Done in the local slice** (brought forward from S3-04) |
| Reading and showing rate-limit summary rows (written by P-F04's SQL, FD-04.11) | Must | **Shown** in the local slice (one row with the attempts); the server function that records it is done (P-F05.2) and P-F04.3 will call it |
| Offline: cached list read-only with "Offline: last updated hh:mm" (NFR-14) | Must | **Done** on S-06 in P-F05.5 (#64) |
| S-12 global switch for entry notifications; E-09 device tokens | Should | Switch **done** (on the server in the Supabase build, P-F05.4; on the device in the demo build); device tokens: the server part is **done** (P-F05.3), the app part waits for Firebase |
| Push on a granted opening, sent by P-F04's Edge Function (FCM HTTP v1, server-held credential) | Should | The sending module is **done** (P-F05.3); P-F04.3 will call it |
| Local demo-only event recorder (seed events), only in demo and development builds (D-53) | Demo only | **Done:** "Simulate entry" on S-06 in demo builds (PD-F05-5) |

Milestone: **M2 (30 Jan 2027, proposed)**. M1 (12 Dec 2026) passed without P-F05 (D-45).

Cut order if time runs out (Master §7.2): push notifications (FR-29, Should) are second on the list, after deep links. The activity history stays.

Out of scope: export of history; administrators browsing residents' history; the retention period (Q-11, answered in D-71).

## 8. Functional Requirements

| FR | Summary | Priority |
|---|---|---|
| FR-26 | The system records every gate-open request, granted and denied, with time, permission, gate, channel, result and reason code. Consecutive RATE_LIMITED denials are recorded as one summary event per invitation (or per client IP for invalid links) per minute, with the number of attempts. Nobody can edit or delete these records through the app. **Writer: P-F04's SQL** (PD-F04-9); the per-IP key follows PD-F04-4 | Must |
| FR-27 | The resident sees their own history, newest first, filterable by permission and result; works without notifications | Must |
| FR-29 | Push when a guest is granted an opening; toggle per permission (default on) on S-03 and later S-04, and all at once in S-12; a preference only, not an edit of the permission. **Sender: P-F04's Edge Function** (PD-F04-10) | Should |

## 9. User Stories and Use Scenarios

US-06 — As a resident, I want to see who entered with my permissions and be notified when they do, so that I know my guests arrived.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-06.1 | H | Given a granted opening for "Noa" at "Main", when the resident opens Activity (S-06), then the event is at the top with time, guest, gate and "Granted" | widget (local repository with seed events) |
| AC-06.2a | H (Should) | Given notifications allowed on a test Android phone, when a guest is granted an opening, then the general notification of P-F05.3 §10 arrives within 10 s in at least 19 of 20 trials | manual on device |
| AC-06.2 | E | Given the resident refused notifications, when a guest enters, then no push is sent, the event still appears in Activity, and Home shows a dismissible tip about enabling notifications (Home: Lior) | widget + manual |
| AC-06.3 | X | Given no events yet, when the resident opens Activity, then it shows "No entries yet. Activity appears here after your guests use their invitations." | widget |
| AC-06.4 *new* | H | Given granted and denied events on two permissions, when the resident filters by one permission and by "Denied", then only matching events show, newest first | unit + widget |
| AC-06.5 *new* | E | Given a request denied with `CANCELLED`, when the resident opens Activity, then one "Denied" row shows with that reason | backend + widget |
| AC-06.6 *new* | X | Given a request already answered, when the same (invitationId, requestId) is sent again, then no new receipt is stored and Activity shows one row | backend |
| AC-06.7 *new* | X | Given a request with an unresolvable link, then any stored row has no community, permission or gate, and it never appears in a resident's Activity | backend |
| AC-06.8 *new* | E | Given 40 open requests on one invitation in one clock minute (NFR-06 allows 10), then 10 are processed and 30 are RATE_LIMITED, stored as **one** summary with attemptCount 30; requests straddling a minute boundary give two summaries. S-06 shows each summary as one row | backend + widget |
| AC-06.9 *new* | X | Given the app, then there is no app operation that writes, edits or deletes an event, and a direct client write is denied by the database rules | unit (API test) + backend rule test |
| AC-06.10 *new* | H (Should) | Given a new permission on S-03, then "Notify me on entry" is on by default and is saved in E-04 `notifyOnEntry` | widget (with P-F02) |
| AC-06.11 *new* | X (Should) | Given the S-12 switch is off, when a guest is granted an opening on a permission whose toggle is on, then no push is sent; turning S-12 back on restores each permission's own setting | backend (with P-F04) + widget |
| AC-06.12 *new* | X | Given a cancelled permission, when the resident opens S-04, then the "Notify me on entry" toggle is hidden | widget (with P-F02) |
| AC-06.13 *new* | H (Should) | Given notifications allowed, when the resident signs in, then one E-09 token is stored for the device; when the token changes it is replaced; when the resident signs out, it is deleted and no further push reaches that device | unit + manual |
| AC-06.14 *new* | E | Given S-06 is loading, then a loading indicator shows; given loading fails, then an error with Retry shows and no stale data is presented as current | widget |
| AC-06.15 *new* | X | Given filters that match no events, then S-06 says nothing matches and offers to clear the filters (different from the AC-06.3 empty state) | widget |

## 10. Screens and User Experience

- **S-06 Activity:** list of events, newest first: time, guest name, gate, result (Granted / Denied with a short reason, shown as text and icon, not by colour alone). Rate-limit summaries are one row with the attempt count. Filters: permission, result. States: loading, error with Retry (AC-06.14), empty (AC-06.3), no results (AC-06.15), offline banner (NFR-14). Tap an event → its permission's details (S-04).
- **S-03 Create permission (P-F02):** "Notify me on entry" toggle, default on (FR-29).
- **S-04 Permission details (P-F02):** "Notify me on entry" toggle, hidden when the permission is cancelled; recent activity of that permission.
- **S-12 Settings (Lior's shell):** one switch for all entry notifications; while off it overrides every per-permission toggle. Link to the phone's notification settings.
- **Home (Lior):** dismissible tip about enabling notifications when the phone permission is refused (AC-06.2). Integration point with Lior.
- Hebrew right to left (NFR-17); accessibility per NFR-15.

## 11. Data and External Interfaces

Entities:
- **E-08 AccessEvent** (Master): id, kind (RECEIPT / RATE_LIMIT_SUMMARY), communityId?, permissionId?, requestedGateId?, invitationId?, requestId?, guestNameSnapshot?, occurredAt, channel (WEB / APP), result, reasonCode, remainingAfter, attemptCount (summaries only). A receipt is unique on **(invitationId, requestId)**; a retry replays the stored result. Append-only, with two system-only exceptions: the summary's attemptCount upsert and the NFR-10 anonymisation of guestNameSnapshot. Reason codes: the single list in P-F04 §8.
- **E-04 `notifyOnEntry`** (owned by P-F02, PD-F02-18): the per-permission toggle. P-F05 keeps no copy.
- **Global switch:** one per resident, stored on the server so P-F04's sender can read it (proposed field, PD-F05-4).
- **E-09 DeviceToken:** userId, platform, pushToken, sessionId (P-F05.3 rule 8), updatedAt.

| Interface | Side | Input | Output | Errors | Called by |
|---|---|---|---|---|---|
| Event writes (receipts and summaries) | Server only: P-F04's gate-open SQL | — | E-08 rows | — | P-F04 (PD-F04-9) |
| `AccessEventRepository.listMine({permissionId?, result?})` | App, read-only | signed-in resident, filters | events newest first | server error, offline (cached, read-only) | S-06, S-04 |
| `NotificationSettings.setAllEntries(on)` | App | switch value | saved | offline, server error | S-12 |
| `DeviceTokenRepository.register(token)` / `delete()` | App | FCM token | saved / deleted | permission refused, offline | sign-in, token refresh, sign-out |
| Push sender | Server only: P-F04's `gate-open` Edge Function, FCM HTTP v1 | granted receipt | push sent or skipped | — (a failure never undoes the opening) | P-F04 (PD-F04-10) |

There is no `record`, no `notifyEntry` and no `NotificationPrefs` store in the app contract.

Device tokens: registered after sign-in once the notification permission is granted; replaced when FCM reports a new token; deleted on sign-out (P-F01's sign-out calls P-F05) and when the account is deleted (NFR-10).

Local demo only (D-53): an in-app recorder with seed events may stand in for the server so S-06 can be shown before the backend exists. It runs only in demo and development builds.

Packages (proposed, PD-F05-3): `firebase_messaging` (FCM) for push. Free.

**Zero cost (mandatory, D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| None in the first slice (local, on device) | — | — | No external service is called | — |
| Firebase Cloud Messaging (push, Should, later) | Free (no paid tier for messaging) | Demo pushes only | No billing account linked | Push is skipped; history still works (AC-06.2) |
| Backend for events | Supabase Free (D-34) | Demo traffic only | No payment method attached | The request fails with an error; no paid fallback (D-34, D-38) |

## 12. Platforms and Device Capabilities

Android is the only verified platform (D-36). Device capability: push notifications and the Android 13+ notification permission prompt. Everything else works without them.

## 13. Non-Functional Requirements

| NFR | Requirement | How it is checked |
|---|---|---|
| NFR-04 | No client writes to access events; all writes happen in the server transaction | Rule tests and manual attempts |
| NFR-06 | Rate limit 10 open requests per invitation per minute; excess attempts summarised (AC-06.8) | Backend burst test (with P-F04) |
| NFR-09 | Administrators see guest names only in S-10's recent events, not in residents' history | UI review |
| NFR-10 | Events kept for a limited period (Q-11); guest name anonymised on account deletion; E-09 rows deleted | Deletion test when the backend exists |
| NFR-14 | Offline: cached activity read-only with "Offline: last updated hh:mm" | Airplane-mode test |
| NFR-15 | Accessibility: touch targets ≥ 48×48 dp; TalkBack labels on rows, filters and switches; layout works at 200% system font; result never shown by colour alone | Accessibility checklist and TalkBack pass |
| NFR-17 | Hebrew UI, full right to left; times in the community time zone, dd/MM, 24-hour | Visual review |

Testing: backend tests (with P-F04) for receipts, replays, unresolvable links, summaries and client-write denial; unit tests for filters and ordering; widget tests for S-06 (list, filters, loading, error, empty, no results, offline) and the toggles; manual push test on an Android phone. Review level: focused.

## 14. Assumptions, Constraints, Dependencies and Risks

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Dependency | PD-F04-9 | P-F04's SQL writes all E-08 rows (Daniel, D-57) | Agree the E-08 shape and reason codes; seed fake events until then |
| Dependency | PD-F04-10 | P-F04's Edge Function sends the push | It reads E-04 `notifyOnEntry`, the global switch and E-09 |
| Dependency | PD-F02-18 | P-F02 owns `notifyOnEntry` and its toggles | P-F05 reads the flag only |
| Dependency | — | Home tip (Lior's screen) and sign-out (P-F01) | Integration points with Lior |
| Dependency | Q-09, #65 | Backend decided: Supabase Free (D-34). Push on a phone waits for the Firebase Android app and the sending credential (Lior) | The history works without push (AC-06.2) |
| Constraint | D-45 | The hold on P-F02–P-F05 was lifted by D-61 (Lior, 15 Dec 2026) | A feature starts once its own PRD is approved (D-61) |
| Constraint | D-38, D-36 | $0; Android only | FCM free tier only, no billing |
| Proposal | R-18 | R-18 today covers only Lior's scope. **Proposal:** Daniel and Avishag each have two features (D-57, Q-18 resolved), so the same three-features gap may apply to them | Raise under Q-19; not agreed |
| Edge case | — | S-06 loading or failing to load | AC-06.14: loading indicator; error with Retry |
| Edge case | — | Filter with no results | AC-06.15 |
| Edge case | — | Notification permission refused | AC-06.2: no push, history works, Home tip |
| Edge case | — | Offline | NFR-14: cached list read-only |
| Edge case | — | Double submit or retry of a gate-open request | AC-06.6: one receipt |
| Edge case | — | Burst of requests | AC-06.8: one summary per minute |

## 15. Milestones and Open Questions

State on 30 Dec 2026. Each sub-feature has its own PRD, and its §15 is the source for its state.

| Feature | What | PRD | State |
|---|---|---|---|
| P-F05.1 | Local slice: S-06 with filters and every state, the S-12 switch, the demo recorder and a demo notification | This document, §15.1 | Submitted 15 Dec, merged 16 Dec (PR #21) |
| P-F05.2 (#63) | Every attempt is recorded on the server; S-06 reads it | `P-F05.2-server-activity-log.md`, approved 23 Dec | On `develop`. Real entries appear once P-F04.3 calls the recording functions |
| P-F05.3 (#65) | Push on a granted entry | `P-F05.3-push-notification-on-a-granted.md`, approved 24 Dec | Server part on `develop`. The app part needs the Firebase Android app and credential (Lior) |
| P-F05.4 (#71) | Notification switches on the server | `P-F05.4-notification-preferences-on-the-server.md`, approved 24 Dec | Both switches on `develop`. Left: the Android setting on S-12 |
| P-F05.5 (#64) | Saved history without a connection; recent activity on S-04 | `P-F05.5-offline-activity.md`, approved 24 Dec | Saved history on `develop`. Recent activity is PR #292, open |

§15.1 describes the slice of 15 Dec only. What it lists as waiting for the backend belongs to the features above.

Open questions (proposed numbers, to be recorded by Lior):

| ID | Question | Owner · needed by |
|---|---|---|
| Q-18 | ~~Record the split~~ **Resolved 15 Dec 2026 by Lior (D-57):** Daniel: P-F02, P-F04; Avishag: P-F03, P-F05 | Lior · resolved |
| Q-19 | The third feature per student (R-18) | Lior and the team |
| Q-09 | ~~Which free backend~~ **Resolved 15 Dec 2026 by Lior (D-34):** Supabase Free. The sender is an Edge Function module with a server-held FCM credential (P-F05.3) | Lior · resolved |
| Q-11 | Retention period. **Answered in D-71** | Resolved |
| Q-29 | Dart signatures with sealed failure types, as in P-F01 and P-F06 | Avishag · **done:** `AccessEventRepository.listMine`, `NotificationSettings` and the sealed `AccessEventFailure` (§15.1) |
| Q-30 | S-06 reason labels (Hebrew and English) and the design of a summary row | Avishag · **first version implemented** ("Denied: too many attempts · 30 attempts"); UX review open |
| Q-31 | Where the global switch is stored. **Answered in D-66:** a field on the user's record, `profiles.notifications_enabled` | Resolved |
| Q-32 | NFR-10 account deletion: delete the user's E-09 rows in the setup script | Lior · open in the decision log |

Proposed decisions (each stays Proposed until Lior approves it and it is recorded in `DECISION_LOG.md`):

| ID | Proposed decision | Why |
|---|---|---|
| PD-F05-1 | The app's `AccessEventRepository` is read-only (`listMine`); P-F04's SQL is the only writer | FR-20, NFR-04; matches PD-F04-9 |
| PD-F05-2 | Rate-limit windows are fixed clock minutes | Deterministic tests; matches PD-F04-3 |
| PD-F05-3 | `firebase_messaging` (FCM) for push, sent only by the server | Free; server-held credential |
| PD-F05-4 | One global entry-notification switch per resident, stored on the server; while off it overrides every per-permission toggle | FR-29, S-12; the server sender must read it |
| PD-F05-5 | In demo and development builds only, S-06 has "Simulate entry": it records what P-F04 would record (the decision follows the permission's status), or a burst of 40 attempts as one summary row. It is a stand-in, not part of the app contract | S-06 can be tried end to end before P-F04 exists (D-53); AC-06.9 still holds for the contract |
| PD-F05-6 | Until push exists, the demo shows the entry notification as an in-app message, using the same rule as the server (`shouldNotifyEntry`: granted, permission toggle on, global switch on) | Shows FR-29 and AC-06.11 without FCM, at $0 |

### 15.1 Implementation status (local slice, revision 3)

Built on P-F02's local slice (PR #20), in the demo backend only (D-53): no network, no real gate.

| Part | Where in the code |
|---|---|
| E-08 `AccessEvent` and the P-F04 reason codes, the sealed `AccessEventFailure`, the read-only `AccessEventRepository.listMine` | `lib/features/activity/domain/` |
| Filtering and newest-first order (`filterAccessEvents`); the notification rule (`shouldNotifyEntry`) | `activity_rules.dart` |
| S-12 switch contract (`NotificationSettings`) | `notification_settings.dart` |
| Demo history and demo recorder (one list per resident), demo gate decision | `data/local/local_access_event_store.dart`, `demo_gate_decision.dart` |
| Demo storage of the S-12 switch | `data/local/local_notification_settings.dart` |
| S-06 with filters and states, "Simulate entry" (demo) | `presentation/activity_screen.dart`, `activity_controller.dart`, `activity_labels.dart` |
| S-12 switch | `presentation/entry_notifications_tile.dart`, shown by `SettingsScreen` (Lior's shell; small additive change) |
| The Activity tab shows S-06 when P-F05 is wired | `lib/app/router.dart` |

| Criterion | Result | Test |
|---|---|---|
| AC-06.1 a granted entry at the top with time, guest, gate and "Granted" | pass | `activity_screen_test` |
| AC-06.3 empty state | pass | `activity_screen_test` |
| AC-06.4 filters by permission and result, newest first | pass | `activity_rules_test`, `local_access_event_store_test`, `activity_screen_test` |
| AC-06.5 a `CANCELLED` denial is one "Denied" row with the reason | pass (local decision) | `activity_rules_test`, `activity_screen_test` |
| AC-06.8 a summary is one row with its attempts | display pass; the counting is P-F04's SQL | `local_access_event_store_test`, `activity_screen_test` |
| AC-06.9 no app operation writes events | by design: the contract has only `listMine`; the demo recorder is a separate demo-only class | `access_event_repository.dart` |
| AC-06.11 the global switch overrides the permission toggle | rule pass; demo notification hidden when off | `activity_rules_test`, `activity_screen_test` |
| AC-06.12 toggle hidden on a cancelled permission | pass (P-F02's S-04) | `permission_screens_test` |
| AC-06.14 loading, error with Retry, no stale list | pass | `activity_screen_test` |
| AC-06.15 no results with "Clear filters" | pass | `activity_screen_test` |
| AC-06.2, AC-06.2a, AC-06.6, AC-06.7, AC-06.10 (server part), AC-06.13 | not run: need the backend, P-F04 or push (Q-09) | — |

**Not done in this slice:** push (FCM) and E-09 device tokens (blocked by Q-09), the offline cache (NFR-14; the local store is never offline), recent activity on S-04, and the Home tip (Lior's screen).

