# P-F01 — Authentication and user management

> Feature PRD, 15-section structure (same headings as the Master PRD, D-41). It cites Master PRD v2.2 (`docs/prd/`) instead of repeating it. If this document and the Master PRD disagree, the Master PRD wins until a decision changes both. Every deviation is listed in §15.3 (decisions D-44..D-50 and D-55 are Confirmed by Lior; the others stay Proposed).
>
> **Revision 2 (14 Dec 2026)** answers the QA Lead's review of revision 1 (PR #5 review, commit `c2314f4`, B-1..B-3, N-1..N-7) and records Lior's scope decisions of 14 Dec 2026 (D-44..D-48). The PR description maps every change to its section.
>
> **Depends on PR #3**, now merged into `main` (D-39 feature-based ownership, D-40 CP1, D-41 15-section template). The log entries of D-39..D-41 were set to Confirmed after that merge (LIO-57), per the condition in their own status text ("confirmed when Lior merges this PR"); D-39 still has an acknowledgement pending from Daniel and Avishag.
>
> **Revision 2.1 (14 Dec 2026, after Lior's review comment on LIO-17):** PD-F01-3 is **approved** (D-49): locally registered users become approved residents of the demo community, with a visible **Demo Mode** indication, no way to register as administrator, and no such mechanism in Production. The architecture keeps `AuthRepository` replaceable by an adapter (backend) without rewriting screens or business logic (AC-14.20).
>
> **Revision 2.2 (14 Dec 2026, follow-up LIO-22 after PR #5 merged):** D-44..D-50 are **Confirmed** by Lior. The QA Lead's non-blocking findings M-2 and M-4 are applied: how the demo flag is set (AC-14.17, §12), the layer at which sign-up cannot receive a role or community (AC-14.13, AC-14.19), what refreshes "last authenticated use" and the exact 30-day boundary (AC-14.16), and the positive case "an administrator reaches S-08" (AC-14.21). No requirement is added beyond these.

---

## 1. Project Details and Team Members

| Field | Value |
|---|---|
| Feature ID | P-F01 |
| Feature title | Authentication and user management |
| Old feature IDs covered | F-07 Role-based access control (Master PRD §7.6) |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `DRAFT`, revision 2.2 (PR #5 merged by Lior on 14 Dec 2026 after the QA Lead's approval at `3129015`; revision 2.2 is the follow-up LIO-22) |
| Scope of this version | **Full feature**, with the **15 Dec slice** marked separately (§7.2) |
| Depends on | PR #3 (merged: D-39, D-40, D-41) |
| GitHub Issues | None yet (`docs/team/CONTRIBUTORS.md`, "Current GitHub Issues") |
| Last updated | 2026-12-14 |

**Terminology.** There is **one** sprint system: the internal sprints of the Sprint Plan (D-25, D-30). The deliverable due on **15 Dec 2026** is called **"the 15 Dec course submission (within internal Sprint 2, 13–26 Dec)"**; there is no separate academic sprint (D-44). The 15 Dec slice is a **CP1 increment toward M2**; it is not the M1 deliverable (M1 was 12 Dec 2026).

**Owner (human coordinator): Lior Karayev (Contributor C)**, under D-39 (feature-based ownership; approved by Lior in Paperclip, LIO-2, 14 Dec 2026; PR #3 was merged on 14 Dec 2026 and the log entry is Confirmed, with the acknowledgement of Daniel and Avishag still pending). The owner keeps this Feature PRD current and checks that the parts fit together. `docs/team/CONTRIBUTORS.md` is updated by PR #3, not by this PRD.

**Contributing developers:**

| Contributor | Component / tasks | AI agent |
|---|---|---|
| Lior Karayev (C) — owner | 15 Dec slice: `AuthRepository` interface, local implementation (sign-up, sign-in, sign-out, session restore), route guard, S-01 and S-12 UI, tests. Later: backend implementation, join and approval, server-side roles (FR-02, FR-03, FR-05), join-code rate limit (NFR-06), S-08. Integration and E2E tests across sprints | Claude Code (via Paperclip / Omnigent) |
| Daniel Benfusi (A), Avishag Yonatan (B) | No P-F01 tasks. They consume the signed-in session in P-F02–P-F05 (D-39). Their acknowledgement of D-39 is still pending | — |

---

## 2. Product Summary and Vision

P-F01 gives every Porta app user a verified identity, a community membership and a role, and makes the server enforce that role on every operation. It is the foundation the other five feature groups rely on: only an approved resident may create permissions (P-F02), ask for an AI draft (P-F06) or see their own history (P-F05).

Vision for this feature: signing up and signing in are quick and remembered across app restarts, joining a community needs only a code, and a community administrator decides who becomes a resident. Administration stays deliberately minimal (D-31).

---

## 3. Problem and Need

Gate access must only be granted by real residents of the community. Without accounts, membership and server-enforced roles, anyone with the app could create invitations for any gate. The need is therefore:

- **Identity:** each person has exactly one account per email (FR-01).
- **Membership:** a new user is not a resident until an administrator approves them (FR-02, FR-05, US-10).
- **Authorisation on the server, not the UI:** a disallowed operation is rejected and changes nothing, even if the client is bypassed (FR-03, NFR-04, AC-10.2).
- **Continuity:** a resident should not have to sign in at every launch (FR-01, NFR-08).

Supports Master PRD goals **G1** (every Must passes its ACs) and **G6** (no open critical or high security findings). The 15 Dec slice is a CP1 increment toward **M2**; it does not claim G9 (the M1 first-MVP goal, 12 Dec).

---

## 4. Target Audience and User Types

From Master PRD §4 (role table). P-F01 only changes who is signed in and what their membership state is.

| User type | May (in P-F01) | May not |
|---|---|---|
| **Resident** (approved) | Sign up, sign in and out; stay signed in; use resident features | Approve or reject others; change their own role; act for another community |
| **Pending / rejected / removed user** | Sign in; see the matching state screen; cancel a pending request; enter another code; sign out (FR-02, FR-05) | Create permissions or AI drafts (AC-10.2, AC-10.6) |
| **Community administrator** | Everything a signed-in user can; approve (with confirmation) or reject pending residents (FR-05, S-08); open the simulator | Manage gates, remove residents in the app, administer another community, make anyone an administrator (D-31) |
| **Guest** | Nothing in P-F01: guests never sign in (P-F04) | — |
| **System / project team** | Provision communities, gates, join codes and the first administrator with the setup script; set REMOVED (A-11, D-31, NFR-20) | — |

**15 Dec slice:** one seeded community and seeded demo users (one approved resident, one administrator) exist. Users who sign up in the slice are created in the **local demo store** (§11.2) and, by the **Demo Mode rule approved by Lior (D-49)**, automatically become **Resident, Approved** in the demo community. Nobody can register as an administrator. A visible **Demo Mode** indication is shown, and the rule does not exist in Production. No pending or rejected users exist in the slice.

---

## 5. Existing Solutions and Differentiation

Master PRD §5 compares Porta with existing gate and visitor apps. For authentication, Porta deliberately does **not** build anything new:

- It uses a managed authentication service (Supabase Free Auth, D-34 **Confirmed** 15 Dec 2026, Q-09 resolved; no payment method, no paid fallback) and stores no credentials itself (E-02).
- Onboarding is a community code plus administrator approval, instead of an operator-managed resident list. This keeps administration to one screen (S-08, D-31).
- Differentiation is in what auth protects (server-side role checks on permissions, the AI proxy and history), not in the sign-in UI.

For the 15 Dec slice, authentication sits behind a provider-independent `AuthRepository` (§11.2), so swapping the local implementation for the chosen backend changes no screen or business code. A local implementation is acceptable until the backend adapter is written (the provider is decided: Supabase Free, D-34 Confirmed; D-46).

---

## 6. Goals and Success Metrics

| Goal / metric | Target | Source |
|---|---|---|
| All P-F01 Must ACs pass in the scripted acceptance run | 100% (AC-14.1–14.4, AC-10.1–10.3, AC-10.5, AC-10.6, plus the slice ACs in §9.2) | G1 |
| Critical or high findings in the security review for auth and roles | 0 | G6 |
| 15 Dec slice: a new user signs up, signs in, stays signed in after an app restart, signs out, and protected routes are blocked when signed out | 5 of 5 behaviours demonstrated (D-46) | CP1 increment toward M2 |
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

### 7.2 15 Dec slice (the 15 Dec course submission, within internal Sprint 2, 13–26 Dec)

Decision D-46 (Lior, 14 Dec 2026; **Confirmed**): the 15 Dec submission includes **registration (sign-up), sign-in, sign-out and persistent sign-in (session restore)**, implemented locally until the backend adapter is written (the provider was chosen on 15 Dec 2026: Supabase Free, D-34 Confirmed; Q-09 resolved).

**In the 15 Dec slice:**

1. **Sign-up** with full name, unique email and password ≥ 8 characters (FR-01; AC-14.1, AC-14.3, AC-14.4).
2. **Sign-in** with email and password (FR-01), for seeded demo users and for users who signed up locally.
3. A **persistent session (session restore)** that survives an app restart until sign-out or expiry (NFR-08). The 30-day inactivity expiry is implemented with an injectable clock so it can be unit-tested.
4. **Sign-out** that removes the local session (FR-01, NFR-08).
5. A **route guard**: every resident or admin route redirects to S-01 when no session exists; an administrator-only route (S-08 placeholder) is not reachable by a resident.
6. All of the above behind a **provider-independent `AuthRepository`** with a **local implementation** (§11.2): no network, no cost, demo-only, not selectable in a production release build (§12).

**Not in the 15 Dec slice (later internal sprints):** join with a community code, pending / rejected / removed screens, administrator approval (S-08 real list), server-side role enforcement (FR-03) against a real backend, join-code rate limit (NFR-06), password reset (Could), and the backend implementation (Supabase Free, D-34 Confirmed, Q-09 resolved). Until join and approval exist, a locally registered user is placed in the seeded community as an approved resident by a **demo-only rule** (PD-F01-3, approved as D-49); this is not FR-02 and is removed when join and approval are built.

### 7.3 Out of scope (Master PRD §7.4)

Self-service community creation, gate management in the app, removing residents in the app, role transfer, multi-community membership (A-02), account deletion in the app (NFR-10), social or phone-number sign-in.

---

## 8. Functional Requirements

### 8.1 Requirements implemented

| FR | Summary | Priority | 15 Dec slice? |
|---|---|---|---|
| FR-01 | Account with full name, unique email, password ≥ 8 chars; sign in and out; session persists across restarts until sign-out or expiry (NFR-08); password reset is Could | Must | **Yes** (local implementation): sign-up, sign-in, sign-out, session restore. Password reset: no |
| FR-02 | Join a community with its code; membership Pending until an admin decides; pending users see only a waiting screen and can sign out | Must | No (later); demo-only auto-approval stands in (PD-F01-3) |
| FR-03 | Role table (Master PRD §4) enforced on every server-side operation; a disallowed operation is rejected and changes nothing | Must | **Client-side route guard only** (not a substitute for FR-03, see §13) |
| FR-04 | Gates created by setup script (name 2–40 chars, unique per community, active flag); only active gates selectable; inactive gate → GATE_INACTIVE | Must | Seed data only (one community, one gate), shared with the other features |
| FR-05 | Admin sees pending list, approves (with confirmation) or rejects; decision stored with who and when (NFR-20); rejected user may re-apply or sign out; pending user may cancel; removal only by setup script → REMOVED, then SUSPENDED on every request | Must | No (later) |

### 8.2 Behaviour of the 15 Dec slice (plain language)

- On launch, the app asks `AuthRepository` for the current session. If a valid one exists, the user goes to the resident home (S-02); otherwise to sign-in (S-01).
- **Sign-up:** a new user enters full name, email and password. If the email is new and the password is long enough, the account is created, the user is signed in and sees S-02. An existing email shows "This email already has an account. Sign in instead." and creates nothing.
- **Sign-in** with an existing email and the right password creates a session. A wrong password or an unknown email shows one generic message ("Email or password is incorrect") and keeps the user on S-01.
- The persisted session holds **only the user id and the time of the last authenticated use** (§12). On restore, the role and membership status are **read again from the repository**, never from the stored session.
- Sign-out (S-12) clears the stored session and returns to S-01. Back navigation cannot reach a protected screen afterwards.
- Navigating to any protected route without a session redirects to S-01. A resident cannot open the admin route.

---

## 9. User Stories and Use Scenarios

### 9.1 User stories

| Story | Text (Master PRD §9.3) | Slice |
|---|---|---|
| US-14 | As a new resident, I want to create an account and sign in, so that I can manage access for my guests from my phone. (FR-01, FR-02) | Sign-up and sign-in: **15 Dec slice**. Join: later |
| US-10 | As an administrator, I want to approve residents who join with our community code, so that only real residents can grant access. (FR-02, FR-03, FR-05) | Later |

### 9.2 Acceptance criteria

(D-41 places acceptance criteria in §9.) Types: **H** happy path · **E** error · **X** edge case. Test layers: unit / widget / backend / integration / E2E / manual. Master PRD AC IDs are reused; new ones continue the numbering of their story (US-14) and are marked *new*.

**15 Dec slice**

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-14.1 | H | *Master PRD text:* sign-up with full name, new email, 8-character password → signed in, sees "Join community"; still signed in after restart. **Slice variant:** the account is created, the user is signed in and sees S-02 (the "Join community" screen arrives with FR-02; see AC-14.13), and is still signed in after an app restart (AC-14.6). | unit + widget |
| AC-14.3 | X | Sign-up with an existing email (compared after trimming and lower-casing) → "This email already has an account. Sign in instead."; no second account. | unit + widget |
| AC-14.4 | X | Password < 8 characters or empty name → inline error, `signUp` not called. | widget |
| AC-14.5 *(new)* | H | Given a seeded approved resident, when they sign in with the correct email and password, then a session is created and they see the resident home (S-02). | unit (`LocalAuthRepository`) + widget (S-01) |
| AC-14.6 *(new)* | H | Given a signed-in user, when the app is "reopened" — defined in the test as a **new app instance (new repository object and new provider container) over the same storage** — then they land on S-02 without signing in again. | unit (session store) + integration |
| AC-14.7 *(new)* | H | Given a signed-in user on S-12, when they tap Sign out, then the local session is removed, S-01 is shown, and Back does not return to a protected screen. | widget + integration |
| AC-14.8 *(new)* | E | Given no session, when any protected route (S-02, S-03, S-12, S-08) is opened directly, then the user is redirected to S-01. | widget (router guard) |
| AC-14.9 *(new)* | E | Given a signed-in **resident**, when the admin route (S-08) is opened directly, then access is refused and the resident stays on S-02. | widget (router guard) |
| AC-14.2 | E | Given an existing account, when the user signs in with a wrong password, then "Email or password is incorrect" is shown, without saying which one was wrong, and the user stays on S-01. (Also applies to an unknown email.) | unit + widget |
| AC-14.10 *(new)* | X | Given the sign-in form, when the email or password field is empty, then an inline error is shown and `AuthRepository.signIn` is not called. | widget |
| AC-14.11 *(new)* | X | Given a sign-in or sign-up request is in flight, when the user taps the button again, then only one request is made (button disabled while loading). | widget |
| AC-14.12 *(new)* | X | Given the stored session data is missing or unreadable at launch, when the app starts, then the user is sent to S-01 and no crash occurs (fail closed). | unit |
| AC-14.13 *(new)* | H | Given the local demo store and a new email, when sign-up succeeds, then the new user has role RESIDENT, the demo community and membershipStatus APPROVED (Demo Mode rule, D-49), and the app offers no way to choose another role. **Two checks at two layers:** (a) *interface level:* `AuthRepository.signUp` has exactly the parameters `fullName`, `email`, `password` and no role, community or status parameter (a unit test on the interface, for example a compile-time call with exactly these three arguments plus a review of the signature), so a role cannot be passed through it; (b) *store level:* given the local store's own write function (the DTO / record the repository saves), when it is called with role ADMIN or another community id through the demo sign-up path, then the stored user is still RESIDENT in the demo community, or the call is rejected. | unit (interface) + unit (store / DTO) |
| AC-14.14 *(new)* | E | Given a signed-in resident whose stored session data is edited so that it claims role ADMIN, when the app restarts, then the role and status in use are those read from the repository for the stored user id, and the admin route stays refused (AC-14.9). If the stored user id no longer exists, the user is sent to S-01. *Amended by P-F01.2 (21 Dec 2026, Q-F012-5):* with a backend, when the server cannot be reached the app may show the last display copy of role and status that it read from the server for that user id; a network error never signs the user out, the copy is not authority and the server re-checks every call (NFR-04), and the values are read again once online (P-F01.2 AC-14.41). | unit + widget |
| AC-14.15 *(new)* | E | Given the local `AuthRepository`, when the persisted data is inspected, then no password is stored in plaintext (only a salted hash) and the session record contains only the user id and the last-authenticated time. | unit |
| AC-14.16 *(new)* | X | **"Last authenticated use"** is the time of the last successful `signUp`, `signIn` or session restore **that found a valid session** (the same time is rewritten to the session record each time). Merely opening the app on S-01, a failed sign-in, or a view that does not call restore does not refresh it. **Boundary:** with an injected clock, the session is valid while `now − lastAuthenticatedAt ≤ 30 × 24 h` (exactly 30 days still restores) and expired when it is greater (30 days and one second). Cases: 29 days restores; exactly 30 days restores; 30 days + 1 s returns no session and S-01 is shown; a successful restore at day 29 moves `lastAuthenticatedAt` to that instant, so a restore at day 58 (29 days later) restores again (NFR-08). | unit |
| AC-14.17 *(new)* | E | Given a production release build, when the app is built and started, then it uses the **Supabase backend only** (D-60). The local `AuthRepository`, the Demo Mode auto-approval rule and the debug-only sign-in bypass of the app skeleton (PR #7) are not reachable, and there is **no silent fallback** to the local backend. The app refuses to start with a clear error if the Supabase configuration is missing or malformed (an empty `SUPABASE_URL` or `SUPABASE_PUBLISHABLE_KEY`, or a `SUPABASE_URL` that is not an `https` URL), or if `PORTA_BACKEND=local` is given. Whether the server accepts the credentials cannot be checked at start without a network call: rejected credentials are reported at run time as an `AppFailure`, not as a start-up refusal. Until the Supabase adapter exists (Sprint 02), a production release build refuses to start. **By build type (D-60):** a **production** build accepts `PORTA_BACKEND=supabase` only; a **demo** build (a release build made on purpose for a demo with `--dart-define=PORTA_DEMO=true`, or a profile build) uses the **local backend exclusively** and refuses `PORTA_BACKEND=supabase`; a **development** (debug) build uses the local backend when `PORTA_BACKEND` is not given, and uses Supabase only when `PORTA_BACKEND=supabase` is given explicitly. **How the build-time values are set:** the only defines allowed are `PORTA_DEMO`, `PORTA_DEBUG_SIGNED_IN`, `PORTA_BACKEND`, `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (read with `bool.fromEnvironment` and `String.fromEnvironment`). `PORTA_DEMO=true` and `PORTA_DEBUG_SIGNED_IN=true` are non-secret booleans. `PORTA_DEBUG_SIGNED_IN` is honoured in **debug builds with the local backend only** (D-53). `PORTA_BACKEND` is `local` or `supabase`: a **production** build with no `PORTA_BACKEND` uses Supabase, and a value other than `local` or `supabase` is refused in every build. `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (the public, publishable key; it replaces the legacy `SUPABASE_ANON_KEY`) are supplied with `--dart-define-from-file=config/local.json`, a git-ignored file whose values are never committed. **No privileged key (service-role or secret key) is ever put into the client, a define, a config file or the repository.** **D-50's "no `dart-define`" still covers every AI key and secret** (the AI guardrails of D-50 and D-55 are unchanged): none of the five names above carries an AI key. P-F06 AC-13.15(b) allows exactly these five names. | CI check (unit tests of the composition root with the flavor resolver: production + `local` throws; production + empty or non-`https` URL throws; demo + `supabase` throws; development with no `PORTA_BACKEND` gives local; production with no `PORTA_BACKEND` uses Supabase; a value other than `local` or `supabase` is refused in every build; development + `supabase` + `PORTA_DEBUG_SIGNED_IN=true` gives no signed-in start; development + `supabase` with a missing or malformed configuration is refused) + code review |
| AC-14.18 *(new)* | H | Given the demo build with the local `AuthRepository`, when S-01 or S-02 is shown, then a visible **Demo Mode** indication (text, not colour alone, with a screen-reader label) is present; in a build without the local repository it is absent. | widget |
| AC-14.19 *(new)* | E | Given the demo build, when any sign-up input is crafted to obtain the ADMIN role or another community, then the created user is RESIDENT in the demo community, or the request is rejected; the admin route stays refused (AC-14.9). **Layer:** `signUp(fullName, email, password)` cannot carry a role or community (AC-14.13a), so the crafted inputs are applied (a) in the **form layer**: the S-01 sign-up form and its controller ignore or reject any extra field, a role value or a community code (for example a hidden field or a deep-link / route parameter such as `?role=ADMIN`), and (b) at the **store / DTO layer** (AC-14.13b). The test fails if either layer lets ADMIN or another community through. | unit + widget |
| AC-14.20 *(new)* | H | Given a fake backend implementation of `AuthRepository`, when it replaces `LocalAuthRepository` in the composition root, then the same S-01, S-02, S-12 and route-guard tests pass **without any change in a screen or business-logic class** (adapter swap). | widget + unit |
| AC-14.21 *(new, positive case of AC-14.9)* | H | Given a signed-in **administrator** (the seeded demo administrator, signed in through `signIn`; an administrator cannot be created by sign-up, AC-14.13), when the admin route (S-08) is opened directly, then access is granted and S-08 (placeholder in the 15 Dec slice) is shown; the same route stays refused for a resident (AC-14.9). | widget (router guard) |

**Later (Master PRD ACs, unchanged)**

| ID | Type | Criterion (summary; full text in Master PRD §9.3) | Test layer |
|---|---|---|---|
| AC-10.1 | H | Approved user's next launch shows S-02 | integration |
| AC-10.2 | E | Pending user creating a permission (also by calling the server directly) → "not authorized", nothing created | backend (rules test) |
| AC-10.3 | X | Unknown community code → "Community code not found"; user stays unassigned | backend + widget |
| AC-10.5 | E | Rejected user's next launch shows "Your request to join was not approved", with re-apply or sign out; decision stored with who and when | backend + integration |
| AC-10.6 | E | Membership set REMOVED by setup script → both active permissions denied with SUSPENDED; cannot create or resume; next launch shows "Membership removed" | backend + E2E |

*AC-10.4 was intentionally retired in Master PRD v2.0 (§7.6, "Retired and changed identifiers"); its number is not reused. Open question OQ-F01-3 is closed.*

### 9.3 Use scenarios

**Scenario A — 15 Dec demo:** a new user opens the app → S-01 → "Sign up" → enters name, email, password → S-02 → closes and reopens the app → still on S-02 → Settings (S-12) → Sign out → S-01 → signs in again with the same email and password → S-02.

**Scenario B — later onboarding:** a new user signs up → enters the community code → sees "Waiting for approval" → the administrator approves in S-08 → the user's next launch shows S-02.

**Scenario C — later removal:** the team's setup script sets the membership to REMOVED → the resident's links return SUSPENDED → the next launch shows "Membership removed".

---

## 10. Screens and User Experience

| Screen | P-F01 role | 15 Dec slice |
|---|---|---|
| S-01 Sign in · Sign up · Join community | Sign in; sign up; enter code; state screens Pending / Rejected / Removed (FR-01, FR-02, FR-05) | **Sign-in and sign-up forms** (email, password, full name for sign-up, generic errors). No code entry or state screens |
| S-02 Resident home | Target after sign-in (shared infrastructure, Lior) | Target route; protected |
| S-08 Community admin | Pending list, Approve (with confirmation) / Reject, empty state "No pending requests" | Route exists and is admin-only (guard test); list arrives later |
| S-12 Settings | Sign out (FR-01); notification toggle belongs to P-F05 | **Sign out** only |

**States (slice):** S-01 idle → loading (button disabled, progress indicator, announced to screen readers) → error (generic or field message) or success (→ S-02).

**RTL and accessibility (NFR-15, NFR-17):** Hebrew UI with full right-to-left layout; the email and password fields are left-to-right (Master PRD S-01). Touch targets ≥ 48×48 dp, every control has a screen-reader label, errors are not conveyed by colour alone, layouts work at 200% font size.

Wireframes: Master PRD §10 (S-01, S-08, S-12). Not redrawn here.

---

## 11. Data and External Interfaces

### 11.1 Entities (Master PRD §11.1)

| Entity | Read / written by P-F01 | Fields used | 15 Dec slice |
|---|---|---|---|
| E-01 Community | Read (written only by the setup script, A-11) | id, name, timeZone, joinCode | One seeded community (local) |
| E-02 User | Read and written | id, fullName, email, role (RESIDENT / ADMIN), communityId, membershipStatus (NONE / PENDING / APPROVED / REJECTED / REMOVED), decidedBy, decidedAt, createdAt | Seeded users and locally registered users, membershipStatus APPROVED (demo-only rule). Credentials are held only as a salted hash in the local store, not in E-02 |
| E-03 Gate | Read (written only by the setup script, FR-04) | id, communityId, name, active | One seeded active gate |

Credentials are handled by the authentication service and never stored by Porta (E-02). In the local implementation, a password is kept only as a **salted hash** in the demo store (algorithm chosen at implementation); seeded demo passwords live only in the demo seed fixture, are demo-only values and are never real users' passwords.

### 11.2 Interface: `AuthRepository` (provider-independent)

Defined now so the UI never depends on a specific backend. Names are a contract proposal for the implementation task; the code's DartDoc is authoritative once merged. `AuthRepository` is a shared domain contract used by other features; a breaking change to it is High tier under D-42 (Proposed, PR #4).

| Member | Input | Output | Errors |
|---|---|---|---|
| `signUp` | fullName, email, password | `AuthSession` (user id, role, membershipStatus, communityId) | `EmailAlreadyUsed`, `InvalidInput`, `AuthUnavailable` |
| `signIn` | email, password | `AuthSession` | `InvalidCredentials` (generic; never says which field), `AuthUnavailable` |
| `signOut` | — | — | none surfaced (local session is always cleared) |
| `currentSession` | — | `AuthSession?` (null when signed out, expired or unreadable) | — (fails closed to null) |
| `sessionChanges` | — | stream of `AuthSession?` (drives the route guard) | — |

Later, the same interface adds `joinCommunity(code)`, `cancelJoinRequest`, and admin `listPending` / `approve` / `reject`.

**Implementations:**

| Implementation | When | Notes |
|---|---|---|
| `LocalAuthRepository` | 15 Dec slice | **Demo-only.** On-device store of users (name, email, salted password hash); session persisted in secure storage as user id + last-authenticated time; role and status re-derived from the user store on every restore; deterministic with an injected clock; no network. Not selectable in a production release build (AC-14.17) |
| Backend implementation | Later, after the shared Supabase project setup | Supabase Free Auth (D-34 Confirmed). Selected by configuration, not by changing screens |

### 11.3 External services and zero cost (D-38)

| Service | Free plan | Quota vs. expected use | Charges impossible because | When the quota runs out or the offer changes |
|---|---|---|---|---|
| **15 Dec slice: none.** The local implementation uses no external service. | — | — | No account, no network call | Not applicable |
| Later: Supabase Free Auth (D-34, **Confirmed** 15 Dec 2026, Q-09 resolved) | Supabase Free | Free plan auth limits (monthly active users) are far above a 3-person team plus demo users; to be re-checked in the console at decision time | Free plan with no billing account attached; Firebase Blaze excluded (D-38) | Inactivity pausing is risk R-05 (mitigation: regular CI / team use, day-before demo check, NFR-13). If Supabase Free is not viable: only a free, non-paid scope contingency (Cloudflare Workers Free + D1) or a team scope decision. Never a paid plan |

### 11.4 Dependencies on other features

- **P-F02** uses the signed-in resident's id and community; creating a permission requires an approved resident (AC-10.2).
- **P-F04** is independent of sign-in (guests never sign in), but removal (AC-10.6) changes gate-open results.
- **P-F05** uses the session for the activity history; sign-out removes the device push token (NFR-08).
- **P-F06** requires an approved resident to call the AI draft service (NFR-21) and keys its local drafts by the signed-in user id.
- **PR #7 (app skeleton):** provides the placeholder routes and a debug-only sign-in bypass. The bypass is replaced by, or kept only behind, the local `AuthRepository` in debug builds (AC-14.17).

---

## 12. Platforms and Device Capabilities

- Flutter app; **Android is the only verified platform** (D-36, Q-10). Minimum Android 8.0 (API 26) and iOS 15 are **Proposed** (D-37); iOS is a target only. Nothing iOS-specific is claimed as tested.
- **Local storage (the local session is a trust boundary):**
  - The session is stored in the platform's secure storage (Master PRD §12). If secure storage is unavailable, the user signs in at each launch.
  - **Only the user id and the last-authenticated time are persisted.** Role and membership status are never trusted from storage; they are re-derived from the repository on restore (AC-14.14). Editing the stored data therefore cannot turn a resident into an administrator.
  - The user store holds a salted password hash, never the password (AC-14.15).
- **Demo-only boundary (D-53, D-60):** the local implementation is for demo builds (profile, or release with `PORTA_DEMO=true`) and for development (debug) builds that use it. A development build uses the local backend unless `PORTA_BACKEND=supabase` is given. The debug sign-in bypass is for debug builds with the local backend only. A production release build uses the Supabase backend only and never falls back to the local one (AC-14.17). The local implementation is labelled demo-only in its DartDoc and never presented as security (§13).
- No runtime permission is needed for P-F01.
- Offline: an existing session still opens the app (read-only behaviour is P-F02/P-F05, NFR-14). The local implementation works offline; the backend implementation needs the auth service (§14.1).

---

## 13. Non-Functional Requirements

| NFR | Requirement for P-F01 | 15 Dec slice | Verified by |
|---|---|---|---|
| NFR-04 | Every authorisation decision is made on the server; database rules deny direct client writes to protected fields | **Not yet applicable** (no server). The client-side route guard is a UX convenience and is never presented as security. Server enforcement arrives with FR-03 | Rule tests (later) |
| NFR-06 | Join-code attempts limited to 5 failures per account per hour | No (later) | Scripted burst test |
| NFR-08 | Sessions expire after 30 days without authenticated use; sign-out removes local credentials and push token; no API secrets in the app | Sign-out clears the local session; 30-day expiry modelled with an injected clock (AC-14.16); no secrets in the app. Real refresh-token expiry is a backend setting (OQ-F01-2) | Unit test + code review |
| NFR-15 | Accessibility (touch targets, labels, 200% font) | S-01 forms, S-12 sign-out | Widget tests (semantics) + manual TalkBack pass |
| NFR-17 | Hebrew RTL UI; email / password fields LTR | S-01 | Visual review |
| NFR-20 | Latest approve / reject / remove stored with who and when; not changeable in the app | No (later) | Inspect records |
| NFR-22 | DartDoc on public classes; `dart format`, `flutter analyze`, tests in CI | Yes | CI |

### 13.1 Testing requirements

- **15 Dec slice:** unit tests for `LocalAuthRepository` (sign-up, duplicate email, short password, correct sign-in, wrong password, unknown email, empty fields, sign-out, session restore, unreadable session, tampered stored role, expiry with an injected clock, no plaintext password); widget tests for S-01 states (sign-in and sign-up) and the route guard (signed out, resident on admin route); one integration test for sign-up → restart → sign-out → sign-in. Written by the owner (Lior / Contributor C) with Claude Code.
- **Later negative cases:** pending, rejected and removed users calling protected server operations directly; unknown and rate-limited join codes; duplicate email; concurrent approve / reject of the same request.
- **Review level** (`docs/team/WORKFLOW.md` §5): 15 Dec slice — **focused** review (local implementation, no server logic). Role rules and approval (S2-03) — **deep** review, as already planned in the sprint plan.

---

## 14. Assumptions, Constraints, Dependencies and Risks

**Assumptions:** A-02 (one community per user), A-03 (a free backend can host auth), A-07 (the admin knows residents personally), A-11 (setup script provisions communities, gates, first admin).

**Constraints:** $0 budget (D-38); no credentials stored in plaintext; Android-only verification (D-36); minimal administration (D-31); client checks never replace server checks (AGENTS.md §7).

**Dependencies:** the shared Supabase project setup (D-34 Confirmed; for the backend implementation); seed data shared with the other features; `docs/sprints/SPRINT_PLAN.md` tasks S1-07, S2-02, S2-03 and its revision section (§10); PR #3 (D-39–D-41); PR #7 (app skeleton routes).

| Risk | Impact on P-F01 | Mitigation |
|---|---|---|
| R-05 Backend limits / Supabase Free pausing | Sign-in fails in a demo | Day-before check (NFR-13); `AuthRepository` lets the demo fall back to the local implementation if the backend is not ready |
| R-15 Components don't fit together | Auth contract mismatch between UI and backend | `AuthRepository` contract defined here before the backend exists |
| R-17 Agent acts outside policy | Out-of-scope auth features or a paid provider | AGENTS.md, this PRD's scope list, PR review |
| *New:* local sign-in mistaken for real security | A reviewer assumes the slice protects data | §12 and §13 state it plainly; demo-only DartDoc; release builds cannot use it (AC-14.17) |
| *New:* local session tampering | Edited storage grants a higher role | Persist user id only; re-derive role and status (AC-14.14) |

### 14.1 Errors and edge cases

| Situation | Expected behaviour | Covered by |
|---|---|---|
| Sign-in or sign-up while offline | Local implementation: works. Backend implementation: "Can't reach the sign-in service. Check your connection and try again."; user stays on S-01, nothing changes | AC-14.5; backend test (later) |
| Slow network (backend implementation) | Loading state stays, button disabled; after the client timeout, the "can't reach" message; no partial session | Widget test with a fake slow repository (later) |
| Double tap on Sign in / Sign up | One request only | AC-14.11 |
| Same email signed up twice at once | The uniqueness check and the write are one atomic step in the repository; the second gets the "already has an account" message | AC-14.3 + unit test (concurrent calls) |
| Stored session missing, corrupt or for a deleted user | Signed out; S-01; no crash | AC-14.12, AC-14.14 |
| Stored role or status edited | Ignored; re-derived from the repository | AC-14.14 |
| Session older than 30 days without use | Signed out | AC-14.16 |
| Email with spaces or capitals | Trimmed and lower-cased before any comparison | AC-14.3 |
| Concurrent approve and reject of the same pending request (later) | The first decision wins; the second shows "Already decided"; one decision record (NFR-20) | Backend test (later) |
| Sign-out while a request is in flight | The session is cleared; the late result is discarded | Unit test |

---

## 15. Milestones and Open Questions

### 15.1 Milestones

Internal sprints are those of the Sprint Plan (D-25). There is no separate academic sprint (D-44).

| Milestone | Date | P-F01 content |
|---|---|---|
| **15 Dec course submission (within internal Sprint 2, 13–26 Dec)** | internal Tue 15 Dec 2026 20:00 (deadline 23:59) | This Feature PRD + the 15 Dec slice: sign-up, sign-in, sign-out, session restore, route guard behind `AuthRepository` (local). A **CP1 increment toward M2**, not the M1 deliverable |
| Rest of internal Sprint 2 | to 26 Dec 2026 | Join with code, pending / rejected states, approval (S2-02, S2-03) only after F01/F06 have a basic working implementation and scope is re-evaluated (D-45) |
| Backend decision | Q-09, **resolved** 15 Dec 2026 (D-34 Confirmed) | The shared Supabase project setup is needed before the backend `AuthRepository` |
| Sprint 4 | 10–23 Jan 2027 | Hardening, security review (G6); feature freeze 23 Jan |
| M2 Porta v1.0 | 30 Jan 2027 (proposed, Q-16) | All P-F01 Must ACs pass (G1) |

### 15.2 Open questions

| ID | Question | Owner · due |
|---|---|---|
| Q-09 | ~~Which free backend?~~ **Resolved 15 Dec 2026 by Lior:** Supabase Free, no payment method, no paid fallback (D-34 Confirmed) | Lior · resolved (was due 1 Dec 2026) |
| OQ-F01-1 | Seeded demo account details (emails, display names) for the slice and the demo script | Lior · before the slice PR |
| OQ-F01-2 | Is the 30-day session expiry (NFR-08) enforced by the backend's refresh-token setting, or by the app? Decide with the backend adapter (provider decided, D-34) | Lior · before the backend `AuthRepository` |
| OQ-F01-4 | *(closed by D-49)* How to show the demo-only rule: **a visible Demo Mode indication** (AC-14.18) | — |

*Closed:* OQ-F01-3 (AC-10.4 gap) — intentionally retired in Master PRD v2.0 (§7.6).

### 15.3 Decisions for Lior

Decisions of 14 Dec 2026 recorded in `docs/decisions/DECISION_LOG.md` by PR #5 (merged): **D-44** (course assignments are external inputs; internal sprints kept), **D-45** (scope for now), **D-46** (F01 15 Dec scope, local implementation), **D-47** (F06 Gemini free tier; Q-04), **D-48** (F06 local draft store), **D-49** (Demo Mode rule for locally registered users; PD-F01-3 approved), **D-50** (Gemini key handling and adapter; Q-20). All are **Confirmed** (approved by Lior in Paperclip, LIO-2, 14 Dec 2026; PR #5 merged by Lior; status changed to Confirmed on Lior's instruction of 14 Dec 2026, LIO-22). Their numbers do not change: PR #4 (open) uses D-42, D-43 and Q-22; PR #8 (open) uses D-51..D-54.

| ID | Proposed decision | Why |
|---|---|---|
| PD-F01-2 | The slice uses a **local `AuthRepository`** instead of "the backend's built-in authentication" named in S1-07 of the sprint plan | The backend adapter is not written yet (the provider is decided: D-34 Confirmed, 15 Dec 2026); the interface keeps the later swap to a configuration change. Now part of **D-46** |
| PD-F01-3 | **Approved by Lior on 14 Dec 2026 (D-49):** demo-only auto-approval — a locally registered user is created as RESIDENT, APPROVED, in the demo community; a visible Demo Mode indication is shown; no registration as administrator; not available in Production (AC-14.13, 14.17–14.19) | Join and approval (FR-02, FR-05) are not in the slice, but a signed-up user needs a usable home screen. Removed when join and approval land. *Confirmed (D-49)* |

Ownership (formerly PD-F01-1) is covered by **D-39**; this PRD only points to it.

Decisions this PRD relies on: **D-22, D-31, D-36, D-38** (Confirmed); **D-24** (contributor letters and GitHub accounts only; its allocation is superseded by D-39); **D-39, D-40, D-41** (PR #3, merged; Confirmed, D-39 acknowledgement pending); **D-44, D-46, D-49** (PR #5, Confirmed). **D-34** (Confirmed, 15 Dec 2026) and **D-37** (Proposed; relied on only as such).
