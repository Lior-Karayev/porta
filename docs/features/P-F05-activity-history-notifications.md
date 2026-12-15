# P-F05 — Activity history and notifications

> Feature PRD, 15-section structure (D-41). Cites Master PRD v2.2 instead of repeating it. Draft written 14 Dec 2026. **Proposed owner: Avishag Yonatan** (her choice on 14 Dec; Q-18 until Daniel agrees). Under D-45 (Confirmed) P-F02–P-F05 are on hold for the current scope; this PRD prepares the feature for when it is picked up.

| Field | Value |
|---|---|
| Feature ID | P-F05 |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `DRAFT` |
| Feature owner | Avishag Yonatan (B), **proposed, pending Q-18** |
| GitHub Issues | None yet |
| Last updated | 2026-12-15 |

## 1. Project Details and Team Members

P-F05 — Activity history and notifications. Old feature IDs covered: F-13, F-14 (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Avishag Yonatan (B), proposed | Access event model (E-08), `AccessEventRepository` (local first), S-06 Activity screen with filters, empty and offline states, notification toggle and push (Should), tests | Claude Code |
| Contributing developer | Daniel Benfusi (A), proposed owner of P-F04 | The gate-open function writes one event per request (P-F04) | Claude Code |
| Contributing developer | Lior Karayev (C) | Navigation, S-12 Settings shell, shared infrastructure, review | Omnigent |

## 2. Product Summary and Vision

The resident sees who entered with their permissions and when, including refused attempts, and can get a notification when a guest enters. The history works fully even with notifications off.

## 3. Problem and Need

After handing out access, residents don't know whether the guest arrived or whether someone tried a dead link. The need: a trustworthy record of every attempt that nobody can edit, and an optional alert on entry.

## 4. Target Audience and User Types

| User type | May | May not |
|---|---|---|
| Resident | See events of their own permissions; filter; turn notifications on or off per permission and in Settings | See other residents' events; edit or delete events |
| Administrator | Own events as a resident | Read residents' events through the app |
| Guest | — | See any history |
| System | Append one event per gate-open request; summarise rate-limited attempts | Change an event (except anonymising the guest name on account deletion, NFR-10) |

## 5. Existing Solutions and Differentiation

Gate systems log openings for the operator, not for the resident who invited the guest. Porta gives each resident their own history and an entry notification.

## 6. Goals and Success Metrics

| Goal | Success metric |
|---|---|
| G1 | Every Must criterion in §9 passes its test |
| G2 | Every gate-check result, granted or denied, leaves exactly one event (or one rate-limit summary), and a granted opening appears at the top of S-06 the next time it loads |
| G6 | No app path can edit or delete an event (unit test on the repository) |

## 7. Product Scope and Prioritization

| Item | Priority | Sprint slice or later |
|---|---|---|
| `AccessEvent` model and append-only `AccessEventRepository` (local first) | Must | First slice |
| Recording an event for each request (called by P-F04) | Must | With P-F04 |
| S-06 Activity: newest first, filter by permission and result, empty state | Must | First slice (Sprint 3 in the plan, S3-04) |
| Rate-limit summary events (one per invitation per minute) | Must | Sprint 3 |
| Offline: cached list read-only with "Offline: last updated hh:mm" (NFR-14) | Must | Sprint 3 |
| Push notification on a granted opening, per-permission and global toggle | Should | Sprint 3 (S3-05) |
| Backend implementation `data/supabase/` | Must | After Q-09 |

Out of scope: export of history, admin view of residents' history, retention period (Q-11).

## 8. Functional Requirements

| FR | Summary | Priority |
|---|---|---|
| FR-26 | Record every gate-open request, granted and denied, with time, permission, gate, channel, result and reason code; consecutive rate-limited denials become one summary per invitation per minute; no editing or deleting in the app | Must |
| FR-27 | The resident sees their own history, newest first, filterable by permission and result; works without notifications | Must |
| FR-29 | Push notification when a guest is granted an opening; toggle per permission (default on) and all at once in Settings | Should |

## 9. User Stories and Use Scenarios

US-06 — As a resident, I want to see who entered with my permissions and be notified when they do, so that I know my guests arrived.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-06.1 | H | Given a granted opening for "Noa" at "Main", when the resident opens Activity (S-06), then the event is at the top with time, guest, gate and "Granted" | widget (local repository with seed events) |
| AC-06.2a | H (Should) | Given notifications allowed on a test Android phone, when a guest is granted an opening, then "Noa entered via Main" arrives within 10 s in at least 19 of 20 trials | manual on device |
| AC-06.2 | E | Given the resident refused notifications, when a guest enters, then no push is sent, the event still appears in Activity, and Home shows a dismissible tip about enabling notifications | widget + manual |
| AC-06.3 | X | Given no events yet, when the resident opens Activity, then it shows "No entries yet. Activity appears here after your guests use their invitations." | widget |
| AC-F05.1 | H | Given granted and denied events on two permissions, when the resident filters by one permission and by "Denied", then only matching events show, newest first | unit + widget |
| AC-F05.2 | X | Given the repository, when the app tries to change or delete an event, then no such operation exists | unit (API test) |
| AC-F05.3 | E | Given 30 rate-limited attempts on one invitation within a minute, then one summary event with attemptCount 30 is recorded | unit |

## 10. Screens and User Experience

- **S-06 Activity:** list of events, newest first: time, guest name, gate, result chip (Granted / Denied with a short reason). Filters: permission, result. Empty state per AC-06.3. Offline banner per NFR-14. Tap an event → its permission's details (S-04).
- **S-04 Permission details (P-F02):** "Notify me on entry" toggle and the recent activity of that permission.
- **S-12 Settings (Lior's shell):** one switch for all entry notifications and a link to the phone's notification settings.
- Hebrew right to left by default, English supported.

## 11. Data and External Interfaces

Entities: E-08 AccessEvent (id, kind RECEIPT / RATE_LIMIT_SUMMARY, permissionId?, requestedGateId?, invitationId?, requestId?, guestNameSnapshot?, occurredAt, channel, result, reasonCode, remainingAfter, attemptCount); E-09 DeviceToken (userId, platform, pushToken, updatedAt) for push.

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| `AccessEventRepository.record(event)` | one request's result | stored event; same requestId replays the first | storage failure | P-F04 gate-open function |
| `AccessEventRepository.listMine({permissionId?, result?})` | signed-in resident, filters | events newest first | storage failure, offline (cached) | S-06, S-04 |
| `NotificationService.notifyEntry(event)` | granted event | push sent or skipped | permission refused, no token | after the opening commits |
| `NotificationPrefs.set(permissionId?, on)` | toggle | saved preference | — | S-04, S-12 |

**Zero cost (mandatory, D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| None in the first slice (local, on device) | — | — | No external service is called | — |
| Firebase Cloud Messaging (push, Should, later) | Free (no paid tier for messaging) | Demo pushes only | No billing account linked | Push is skipped; history still works (AC-06.2) |

## 12. Platforms and Device Capabilities

Android is the only verified platform (D-36). Device capability: push notifications and the Android 13+ notification permission prompt. Everything else works without them.

## 13. Non-Functional Requirements

| NFR | Requirement | How it is checked |
|---|---|---|
| NFR-10 | Events kept for a limited period (Q-11); guest name anonymised on account deletion | Deletion test when the backend exists |
| NFR-14 | Offline: cached activity read-only with "Offline: last updated hh:mm" | Airplane-mode test |
| NFR-15 | Hebrew RTL and English | Widget test in both locales |

Testing: unit tests for recording, replay of the same requestId, filters, ordering and rate-limit summaries; widget tests for S-06 (list, filters, empty state, offline banner); manual push test on an Android phone. Review level: focused.

## 14. Assumptions, Constraints, Dependencies and Risks

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Dependency | — | Events come from the gate-open function in P-F04 (Daniel, proposed) | Agree the `record` call and reason codes together; seed fake events until then |
| Dependency | — | Guest name and gate come from P-F02's `Permission` | Use the architecture §3.5 contract |
| Dependency | Q-09 | Backend not decided | Local implementation first |
| Constraint | D-45 | P-F02–P-F05 on hold for the current scope | Raise with Lior when to start (Q-19) |
| Constraint | D-38, D-36 | $0; Android only | FCM free tier only, no billing |
| Risk | R-18 | Two features per student under D-39 | Raise with Lior (Q-19) |

## 15. Milestones and Open Questions

| Sprint | Planned deliverable | Status |
|---|---|---|
| Sprint 3 (to 9 Jan) | Event recording, S-06 with filters, push (Should) | Not started (on hold, D-45) |

Open questions: Q-18 — split with Daniel. Q-09 — backend. Q-11 — retention period. Reason-code list shared with P-F04.
Decisions: none new.
