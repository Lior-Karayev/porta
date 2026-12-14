# P-F01 — Authentication and user management

> Feature PRD, 15-section structure (same headings as the Master PRD). It cites Master PRD v2.2 (`docs/prd/`) instead of repeating it. If this document and the Master PRD disagree, the Master PRD wins until a decision changes both. Every deviation is listed in §15.3 as a **Proposed** decision.

---

## 1. Project Details and Team Members

| Field | Value |
|---|---|
| Feature ID | P-F01 |
| Feature title | Authentication and user management |
| Old feature IDs covered | F-07 Role-based access control (Master PRD §7.6) |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `DRAFT` (written; awaiting review in LIO-10 and Lior's merge) |
| Scope of this version | **Full feature**, with the **Sprint 01 MVP slice** marked separately (§7.2) |
| GitHub Issues | None yet (`docs/team/CONTRIBUTORS.md`, "Current GitHub Issues") |
| Last updated | 2026-12-14 |

**Owner (human coordinator): Lior Karayev (Contributor C).** Lior confirmed feature-based ownership for P-F01 and P-F06 on 14 Dec 2026. The owner keeps this Feature PRD current and checks that the parts fit together. This differs from the proposed coordinator in `docs/team/CONTRIBUTORS.md` (Avishag, B), so the registry needs an update (Proposed decision PD-F01-1, §15.3).

**Contributing developers:**

| Contributor | Component / tasks | AI agent |
|---|---|---|
| Lior Karayev (C) — owner | Sprint 01 slice: `AuthRepository` interface, local implementation, session persistence, route guard, sign-in and sign-out UI, tests. Integration and E2E tests across sprints. | Claude Code (via Paperclip / Omnigent) |
| Unassigned | Sprint 2: server-side auth, roles and rules (FR-01 sign-up, FR-02, FR-03, FR-05), join-code rate limit (NFR-06) | — |
| Unassigned | Sprint 2: S-01 sign-up / join / state screens, S-08 approval screen | — |

Other contributors (Daniel Benfusi, A; Avishag Yonatan, B) are deliberately left unassigned here. Assigning them is their decision with Lior, not this document's.

---

## 2. Product Summary and Vision

P-F01 gives every Porta app user a verified identity, a community membership and a role, and makes the server enforce that role on every operation. It is the foundation the other five feature groups rely on: only an approved resident may create permissions (P-F02), ask for an AI draft (P-F06) or see their own history (P-F05).

Vision for this feature: signing in is quick and is remembered across app restarts, joining a community needs only a code, and a community administrator decides who becomes a resident. Administration stays deliberately minimal (D-31).

---

## 3. Problem and Need

Gate access must only be granted by real residents of the community. Without accounts, membership and server-enforced roles, anyone with the app could create invitations for any gate. The need is therefore:

- **Identity:** each person has exactly one account per email (FR-01).
- **Membership:** a new user is not a resident until an administrator approves them (FR-02, FR-05, US-10).
- **Authorisation on the server, not the UI:** a disallowed operation is rejected and changes nothing, even if the client is bypassed (FR-03, NFR-04, AC-10.2).
- **Continuity:** a resident should not have to sign in at every launch (FR-01, NFR-08).

Supports Master PRD goals **G1** (every Must passes its ACs), **G6** (no open critical or high security findings) and, for the Sprint 01 slice, **G9** (working first MVP).

---

## 4. Target Audience and User Types

From Master PRD §4 (role table). P-F01 only changes who is signed in and what their membership state is.

| User type | May (in P-F01) | May not |
|---|---|---|
| **Resident** (approved) | Sign in and out; stay signed in; use resident features | Approve or reject others; change their own role; act for another community |
| **Pending / rejected / removed user** | Sign in; see the matching state screen; cancel a pending request; enter another code; sign out (FR-02, FR-05) | Create permissions or AI drafts (AC-10.2, AC-10.6) |
| **Community administrator** | Everything a signed-in user can; approve (with confirmation) or reject pending residents (FR-05, S-08); open the simulator | Manage gates, remove residents in the app, administer another community, make anyone an administrator (D-31) |
| **Guest** | Nothing in P-F01: guests never sign in (P-F04) | — |
| **System / project team** | Provision communities, gates, join codes and the first administrator with the setup script; set REMOVED (A-11, D-31, NFR-20) | — |

**Sprint 01 slice:** only seeded demo users exist: at least one approved resident and one administrator in the single seeded community. No pending or rejected users are seeded in Sprint 01.

---

## 5. Existing Solutions and Differentiation

Master PRD §5 compares Porta with existing gate and visitor apps. For authentication, Porta deliberately does **not** build anything new:

- It uses a managed authentication service (recommended Supabase Free Auth, D-34 **Proposed**, Q-09) and stores no credentials itself (E-02).
- Onboarding is a community code plus administrator approval, instead of an operator-managed resident list. This keeps administration to one screen (S-08, D-31).
- Differentiation is in what auth protects (server-side role checks on permissions, the AI proxy and history), not in the sign-in UI.

For the Sprint 01 slice, sign-in sits behind a provider-independent `AuthRepository` (§11.2), so swapping the local implementation for the chosen backend changes no screen or business code.

---

## 6. Goals and Success Metrics

| Goal / metric | Target | Source |
|---|---|---|
| All P-F01 Must ACs pass in the scripted acceptance run | 100% (AC-14.1–14.4, AC-10.1–10.3, AC-10.5, AC-10.6, plus the Sprint 01 slice ACs in §8.3) | G1 |
| Critical or high findings in the security review for auth and roles | 0 | G6 |
| Sprint 01 slice: a seeded demo user signs in, stays signed in after restart, signs out, and protected routes are blocked when signed out | 4 of 4 behaviours demonstrated | G9 (sign-in step of the M1 slice) |
| Cold start to an interactive home screen for a signed-in user | ≤ 3 s on a mid-range Android device | NFR-03 |

---

## 7. Product Scope and Prioritization

### 7.1 Full feature (Master PRD §7.1)

| Part | Priority | FR |
|---|---|---|
| Sign-up, sign-in, sign-out, persistent sessions | Must | FR-01 |
| Database-backed accounts and community membership | Must | FR-01, FR-02 |
| Roles (Resident, Administrator) enforced on the server | Must | FR-03 |
| Gates provisioned by the setup script; only active gates selectable | Must | FR-04 |
| Join with a community code; administrator approves or rejects | Must | FR-02, FR-05 |
| Password reset by email | Could (third in the cut order, §7.2 of the Master PRD) | FR-01 |

### 7.2 Sprint 01 MVP slice (this submission)

**In the Sprint 01 slice:**

1. **Sign-in** for **seeded demo users** (email + password), part of FR-01 — Master PRD §7.2 "sign-in for seeded demo users".
2. A **persistent session** that survives an app restart until sign-out (part of FR-01; the 30-day expiry of NFR-08 is modelled but not yet time-tested).
3. **Sign-out** that removes the local session (part of FR-01, NFR-08).
4. A **route guard**: every resident or admin route redirects to S-01 when no session exists; an administrator-only route (S-08 placeholder) is not reachable by a resident.
5. All of the above behind a **provider-independent `AuthRepository`** interface with a **local / in-memory implementation** (seeded users, no network, no cost).

**Not in the Sprint 01 slice (Sprint 2 and later):** sign-up, join with community code, pending / rejected / removed screens, administrator approval (S-08 real list), server-side role enforcement (FR-03) against a real backend, join-code rate limit (NFR-06), password reset (Could). The real backend (Supabase Free, D-34) is still **Proposed** (Q-09), so the slice does not depend on it.

### 7.3 Out of scope (Master PRD §7.4)

Self-service community creation, gate management in the app, removing residents in the app, role transfer, multi-community membership (A-02), account deletion in the app (NFR-10), social or phone-number sign-in.

---

## 8. Functional Requirements

### 8.1 Requirements implemented

| FR | Summary | Priority | Sprint 01 slice? |
|---|---|---|---|
| FR-01 | Account with full name, unique email, password ≥ 8 chars; sign in and out; session persists across restarts until sign-out or expiry (NFR-08); password reset is Could | Must | **Partly:** sign-in, persistent session, sign-out for seeded users. Sign-up in Sprint 2 |
| FR-02 | Join a community with its code; membership Pending until an admin decides; pending users see only a waiting screen and can sign out | Must | No (Sprint 2) |
| FR-03 | Role table (Master PRD §4) enforced on every server-side operation; a disallowed operation is rejected and changes nothing | Must | **Client-side route guard only** in Sprint 01 (not a substitute for FR-03, see §13) |
| FR-04 | Gates created by setup script (name 2–40 chars, unique per community, active flag); only active gates selectable; inactive gate → GATE_INACTIVE | Must | Seed data only (one community, one gate), shared with P-F02/P-F04 |
| FR-05 | Admin sees pending list, approves (with confirmation) or rejects; decision stored with who and when (NFR-20); rejected user may re-apply or sign out; pending user may cancel; removal only by setup script → REMOVED, then SUSPENDED on every request | Must | No (Sprint 2) |

### 8.2 Behaviour of the Sprint 01 slice (plain language)

- On launch, the app asks `AuthRepository` for the current session. If one exists, the user goes to the resident home (S-02); otherwise to sign-in (S-01).
- Sign-in with a seeded email and the right password creates a session and stores it locally, so a restart goes straight to S-02.
- A wrong email or password shows one generic message ("Email or password is incorrect") and keeps the user on S-01.
- Sign-out (S-12) clears the stored session and returns to S-01. Back navigation cannot reach a protected screen afterwards.
- Navigating to any protected route without a session redirects to S-01. A resident cannot open the admin route.

### 8.3 Acceptance criteria

Types: **H** happy path · **E** error · **X** edge case. Test layers: unit / widget / backend / integration / E2E / manual. Master PRD AC IDs are reused; new ones continue the numbering of their story (US-14) and are marked *new*.

**Sprint 01 slice**

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-14.5 *(new)* | H | Given a seeded approved resident, when they sign in with the correct email and password, then a session is created and they see the resident home (S-02). | unit (`LocalAuthRepository`) + widget (S-01) |
| AC-14.6 *(new)* | H | Given a signed-in user, when the app is closed and reopened, then they land on S-02 without signing in again. | unit (session store) + integration |
| AC-14.7 *(new)* | H | Given a signed-in user on S-12, when they tap Sign out, then the local session is removed, S-01 is shown, and Back does not return to a protected screen. | widget + integration |
| AC-14.8 *(new)* | E | Given no session, when any protected route (S-02, S-03, S-12, S-08) is opened directly, then the user is redirected to S-01. | widget (router guard) |
| AC-14.9 *(new)* | E | Given a signed-in **resident**, when the admin route (S-08) is opened directly, then access is refused and the resident stays on S-02. | widget (router guard) |
| AC-14.2 | E | Given an existing account, when the user signs in with a wrong password, then "Email or password is incorrect" is shown, without saying which one was wrong, and the user stays on S-01. (Also applies to an unknown email.) | unit + widget |
| AC-14.10 *(new)* | X | Given the sign-in form, when the email or password field is empty, then an inline error is shown and `AuthRepository.signIn` is not called. | widget |
| AC-14.11 *(new)* | X | Given a sign-in request is in flight, when the user taps Sign in again, then only one request is made (button disabled while loading). | widget |
| AC-14.12 *(new)* | X | Given the stored session data is missing or unreadable at launch, when the app starts, then the user is sent to S-01 and no crash occurs (fail closed). | unit |

**Sprint 2+ (Master PRD ACs, unchanged)**

| ID | Type | Criterion (summary; full text in Master PRD §9.3) | Test layer |
|---|---|---|---|
| AC-14.1 | H | Sign-up with full name, new email, 8-char password → signed in, sees "Join community"; still signed in after restart | widget + integration |
| AC-14.3 | X | Sign-up with an existing email → "This email already has an account. Sign in instead."; no second account | backend + widget |
| AC-14.4 | X | Password < 8 chars or empty name → inline error, nothing submitted | widget |
| AC-10.1 | H | Approved user's next launch shows S-02 | integration |
| AC-10.2 | E | Pending user creating a permission (also by calling the server directly) → "not authorized", nothing created | backend (rules test) |
| AC-10.3 | X | Unknown community code → "Community code not found"; user stays unassigned | backend + widget |
| AC-10.5 | E | Rejected user's next launch shows "Your request to join was not approved", with re-apply or sign out; decision stored with who and when | backend + integration |
| AC-10.6 | E | Membership set REMOVED by setup script → both active permissions denied with SUSPENDED; cannot create or resume; next launch shows "Membership removed" | backend + E2E |

*Gap noted:* the Master PRD has no AC-10.4. This PRD does not invent one; see open question OQ-F01-3.

---

## 9. User Stories and Use Scenarios

| Story | Text (Master PRD §9.3) | Sprint |
|---|---|---|
| US-14 | As a new resident, I want to create an account and sign in, so that I can manage access for my guests from my phone. (FR-01, FR-02) | Sign-in part: **Sprint 01**. Sign-up and join: Sprint 2 |
| US-10 | As an administrator, I want to approve residents who join with our community code, so that only real residents can grant access. (FR-02, FR-03, FR-05) | Sprint 2 |

**Scenario A — Sprint 01 demo sign-in (M1 slice):** the demo resident opens the app → S-01 → signs in with the seeded account → S-02 → creates a one-time permission (P-F02) → closes and reopens the app → still on S-02 → Settings (S-12) → Sign out → S-01.

**Scenario B — Sprint 2 onboarding:** a new user signs up → enters the community code → sees "Waiting for approval" → the administrator approves in S-08 → the user's next launch shows S-02.

**Scenario C — Sprint 2 removal:** the team's setup script sets the membership to REMOVED → the resident's links return SUSPENDED → the next launch shows "Membership removed".

---

## 10. Screens and User Experience

| Screen | P-F01 role | Sprint 01 slice |
|---|---|---|
| S-01 Sign in · Sign up · Join community | Sign in; sign up; enter code; state screens Pending / Rejected / Removed (FR-01, FR-02, FR-05) | **Sign-in form only** (email, password, Sign in button, generic error) |
| S-02 Resident home | Target after sign-in (owned by P-F02) | Target route; protected |
| S-08 Community admin | Pending list, Approve (with confirmation) / Reject, empty state "No pending requests" | Route exists and is admin-only (guard test); list arrives in Sprint 2 |
| S-12 Settings | Sign out (FR-01); notification toggle belongs to P-F05 | **Sign out** only |

**States (Sprint 01):** S-01 idle → loading (button disabled, progress indicator, announced to screen readers) → error (generic message) or success (→ S-02).

**RTL and accessibility (NFR-15, NFR-17):** Hebrew UI with full right-to-left layout; the email and password fields are left-to-right (Master PRD S-01). Touch targets ≥ 48×48 dp, every control has a screen-reader label, errors are not conveyed by colour alone, layouts work at 200% font size.

Wireframes: Master PRD §10 (S-01, S-08, S-12). Not redrawn here.

---

## 11. Data and External Interfaces

### 11.1 Entities (Master PRD §11.1)

| Entity | Read / written by P-F01 | Fields used | Sprint 01 slice |
|---|---|---|---|
| E-01 Community | Read (written only by the setup script, A-11) | id, name, timeZone, joinCode | One seeded community (in memory) |
| E-02 User | Read and written | id, fullName, email, role (RESIDENT / ADMIN), communityId, membershipStatus (NONE / PENDING / APPROVED / REJECTED / REMOVED), decidedBy, decidedAt, createdAt | Seeded users with membershipStatus APPROVED; no credentials stored in E-02 |
| E-03 Gate | Read (written only by the setup script, FR-04) | id, communityId, name, active | One seeded active gate |

Credentials are handled by the authentication service and never stored by Porta (E-02). In the local implementation, the seeded demo passwords live only in the demo seed fixture used by the local repository and tests; they are demo-only values, not secrets, and are never real users' passwords.

### 11.2 Interface: `AuthRepository` (provider-independent)

Defined in Sprint 01 so the UI never depends on a specific backend. Names are a contract proposal for the implementation task; the code's DartDoc is authoritative once merged.

| Member | Input | Output | Errors |
|---|---|---|---|
| `signIn` | email, password | `AuthSession` (user id, role, membershipStatus, communityId) | `InvalidCredentials` (generic; never says which field), `AuthUnavailable` |
| `signOut` | — | — | none surfaced (local session is always cleared) |
| `currentSession` | — | `AuthSession?` (null when signed out or unreadable) | — (fails closed to null) |
| `sessionChanges` | — | stream of `AuthSession?` (drives the route guard) | — |

Sprint 2 adds `signUp`, `joinCommunity(code)`, `cancelJoinRequest`, and admin `listPending` / `approve` / `reject`, in the same interface.

**Implementations:**

| Implementation | Sprint | Notes |
|---|---|---|
| `LocalAuthRepository` | 01 | In-memory seeded users; session persisted locally (§12) so it survives restart; deterministic; no network |
| Backend implementation | 2 | Supabase Free Auth if D-34 is confirmed (Q-09), otherwise the approved free alternative. Selected by configuration, not by changing screens |

### 11.3 External services and zero cost (D-38)

| Service | Free plan | Quota vs. expected use | Charges impossible because | When the quota runs out or the offer changes |
|---|---|---|---|---|
| **Sprint 01: none.** The local implementation uses no external service. | — | — | No account, no network call | Not applicable |
| Sprint 2: Supabase Free Auth (D-34, **Proposed**, Q-09) | Supabase Free | Free plan auth limits (monthly active users) are far above a 3-person team plus demo users; to be re-checked in the console at decision time | Free plan with no billing account attached; Firebase Blaze excluded (D-38) | Inactivity pausing is risk R-05 (mitigation: regular CI / team use, day-before demo check, NFR-13). If Supabase Free is not viable: Cloudflare Workers Free + D1, or a team scope decision. Never a paid plan |

### 11.4 Dependencies on other features

- **P-F02** uses the signed-in resident's id and community; creating a permission requires an approved resident (AC-10.2).
- **P-F04** is independent of sign-in (guests never sign in), but removal (AC-10.6) changes gate-open results.
- **P-F05** uses the session for the activity history; sign-out removes the device push token (NFR-08).
- **P-F06** requires an approved resident to call the AI draft service (NFR-21).

---

## 12. Platforms and Device Capabilities

- Flutter app; **Android is the only verified platform** (D-36, Q-10). Minimum Android 8.0 (API 26), iOS 15 as a target only (D-37). Nothing iOS-specific is claimed as tested.
- **Local storage:** session data in the platform's secure storage (Master PRD §12). If secure storage is unavailable, the user signs in at each launch. The Sprint 01 local implementation persists only the session (user id, not the password).
- No runtime permission is needed for P-F01.
- Offline: an existing session still opens the app (read-only behaviour is P-F02/P-F05, NFR-14). Sign-in itself needs the auth service in Sprint 2; the local implementation works offline.

---

## 13. Non-Functional Requirements

| NFR | Requirement for P-F01 | Sprint 01 slice | Verified by |
|---|---|---|---|
| NFR-04 | Every authorisation decision is made on the server; database rules deny direct client writes to protected fields | **Not yet applicable** (no server). The client-side route guard is a UX convenience and is never presented as security. Server enforcement arrives with FR-03 in Sprint 2 | Rule tests (Sprint 2) |
| NFR-06 | Join-code attempts limited to 5 failures per account per hour | No (Sprint 2) | Scripted burst test |
| NFR-08 | Sessions expire after 30 days without authenticated use; sign-out removes local credentials and push token; no API secrets in the app | Sign-out clears the local session; no secrets in the app. 30-day expiry is a Sprint 2 backend setting | Unit test + code review |
| NFR-15 | Accessibility (touch targets, labels, 200% font) | S-01 sign-in form, S-12 sign-out | Widget tests (semantics) + manual TalkBack pass |
| NFR-17 | Hebrew RTL UI; email / password fields LTR | S-01 | Visual review |
| NFR-20 | Latest approve / reject / remove stored with who and when; not changeable in the app | No (Sprint 2) | Inspect records |
| NFR-22 | DartDoc on public classes; `dart format`, `flutter analyze`, tests in CI | Yes | CI |

### 13.1 Testing requirements

- **Sprint 01:** unit tests for `LocalAuthRepository` (correct sign-in, wrong password, unknown email, empty fields, sign-out, session restore, unreadable session); widget tests for S-01 states and the route guard (signed out, resident on admin route); one integration test for sign-in → restart → sign-out. Written by the owner (Lior / Contributor C) with Claude Code.
- **Sprint 2 negative cases:** pending, rejected and removed users calling protected server operations directly; unknown and rate-limited join codes; duplicate email; concurrent approve / reject of the same request.
- **Review level** (`docs/team/WORKFLOW.md` §5): Sprint 01 slice — **focused** review. Sprint 2 role rules and approval (S2-03) — **deep** review, as already planned in the sprint plan.

---

## 14. Assumptions, Constraints, Dependencies and Risks

**Assumptions:** A-02 (one community per user), A-03 (a free backend can host auth), A-07 (the admin knows residents personally), A-11 (setup script provisions communities, gates, first admin).

**Constraints:** $0 budget (D-38); no credentials stored by Porta; Android-only verification (D-36); minimal administration (D-31); client checks never replace server checks (AGENTS.md §7).

**Dependencies:** Q-09 backend decision (for Sprint 2); seed data shared with P-F02/P-F04; `docs/sprints/SPRINT_PLAN.md` tasks S1-07, S2-02, S2-03.

| Risk | Impact on P-F01 | Mitigation |
|---|---|---|
| R-05 Backend limits / Supabase Free pausing | Sign-in fails in a demo | Day-before check (NFR-13); `AuthRepository` lets the demo fall back to the local implementation if the backend is not ready |
| R-15 Components don't fit together | Auth contract mismatch between UI and backend | `AuthRepository` contract defined here before the backend exists |
| R-17 Agent acts outside policy | Out-of-scope auth features or a paid provider | AGENTS.md, this PRD's scope list, PR review |
| *New:* local sign-in mistaken for real security | A reviewer assumes Sprint 01 protects data | §13 states it plainly; the local implementation is labelled demo-only in its DartDoc |

---

## 15. Milestones and Open Questions

### 15.1 Milestones

| Milestone | Date | P-F01 content |
|---|---|---|
| **Sprint 01 academic submission** | internal Tue 15 Dec 2026 20:00 (academic deadline 23:59) | This Feature PRD + the Sprint 01 slice: seeded sign-in, persistent session, sign-out, route guard behind `AuthRepository` (local) |
| M1 First MVP | 12 Dec 2026 (Master PRD §7.2) | Sign-in for seeded demo users (same slice) |
| Sprint 2 | 13–26 Dec 2026 | Sign-up, join, approval, roles enforced on the server (S2-02, S2-03); backend `AuthRepository` |
| Sprint 4 | 10–23 Jan 2027 | Hardening, security review (G6); feature freeze 23 Jan |
| M2 Porta v1.0 | 30 Jan 2027 (proposed, Q-16) | All P-F01 Must ACs pass (G1) |

### 15.2 Open questions

| ID | Question | Owner · due |
|---|---|---|
| Q-09 | Which free backend (Supabase Free recommended, D-34 Proposed)? Blocks the Sprint 2 implementation of `AuthRepository` | Team · overdue (was 1 Dec 2026) |
| OQ-F01-1 | Seeded demo account details (emails, display names) for the Sprint 01 slice and the M1 demo script | Lior · before the slice PR |
| OQ-F01-2 | Is the 30-day session expiry (NFR-08) enforced by the backend's refresh-token setting, or by the app? Decide with Q-09 | Team · Sprint 2 planning |
| OQ-F01-3 | The Master PRD skips AC-10.4. Was a criterion lost, or is the gap intentional? | Lior · next Master PRD revision |

### 15.3 Decisions for Lior (Proposed; not recorded as Confirmed)

| ID | Proposed decision | Why |
|---|---|---|
| PD-F01-1 | Record in `docs/team/CONTRIBUTORS.md` that Lior (C) owns P-F01 (and P-F06), replacing the proposed coordinator Avishag (B) | Lior confirmed feature-based ownership on 14 Dec 2026; the registry still shows the earlier component-based proposal. This PRD does not edit the registry |
| PD-F01-2 | Sprint 01 sign-in uses a **local / in-memory `AuthRepository`** instead of "the backend's built-in authentication" named in S1-07 of the sprint plan | The backend decision (Q-09) is still open; the interface keeps the later swap to the backend to a configuration change, with no custom auth code reaching production |

Decisions taken that this PRD relies on: D-22, D-24, D-31, D-36, D-37, D-38. D-34 is relied on only as **Proposed**.
