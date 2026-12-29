# P-F04 — Guest access and simulated gate

> Feature PRD with the Master PRD's 15 section headings (D-41, `FEATURE_PRD_TEMPLATE.md`). It cites Master PRD v2.2 (`docs/prd/`) by ID instead of copying it. If this document and the Master PRD disagree, the Master PRD wins until a decision changes both. The known conflicts are raised as decisions: NFR-05/NFR-19 against FR-19 (PD-F04-1), the per-IP summary in FR-26 (PD-F04-4), and the "no event for an invalid link under the limit" rule against FR-26 (PD-F04-17).
>
> **Revision 4 (15 Dec 2026)** answers the third review (the CEO's review of revision 3: N-1–N-6, N-m1–N-m21). The answers are listed in the revision-4 PR.
>
> **Revision 3 (15 Dec 2026)** answered the second review of PR #17 (B-1–B-3, M-1–M-17, m-1–m-20, Q-1–Q-7). Revision 2 answered the first review; revision 1 was a PDF.
>
> **Proposed decisions (§15.3) are not confirmed by merging this PRD.** Each one stays `Proposed` until Lior approves it individually and it is recorded in `docs/decisions/DECISION_LOG.md` through a separate PR (High tier).

| Field | Value |
|---|---|
| Feature ID | P-F04 |
| Feature title | Guest access and simulated gate |
| Old feature IDs covered | F-09 and the gate simulation (Master PRD §7.1, §7.6) |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `DRAFT`, revision 4. **Held under D-45** whatever happens to this PR. It is also **blocked** until four dependencies exist:<br>• the shared Supabase project (provider decided: D-34 Confirmed, Q-09 resolved) and the open items of GitHub issue #23<br>• P-F02's state, counter and SQL window functions on that backend<br>• P-F03's server-side tokens<br>• P-F05's E-08 table, its two recording functions (#93) and its read side<br>No implementation starts before then. This PRD can still be reviewed and approved |
| Approval | Written by the feature owner, reviewed by at least one other contributor (Avishag Yonatan is asked to review), and merged by Lior (SPRINT_PLAN §2; `AGENTS.md` §4.1 rule 4) |
| Feature owner | **Daniel Benfusi (A), confirmed by D-57** (Lior, 15 Dec 2026; resolves Q-18). Avishag owns P-F03 and P-F05 (PR #18, merged). Each feature owner writes their feature's database migrations, coordinated with Lior on the shared schema (D-57) |
| GitHub Issues | None yet |
| Last updated | 2026-12-26 (E-08 writer rule, #93) |

---

## 1. Project Details and Team Members

P-F04 — Guest access and simulated gate. Old feature IDs covered: F-09 and the gate simulation (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Daniel Benfusi (A), confirmed (D-57) | Builds the feature end to end (D-39):<br>• the `request_gate_open` and `get_invitation_status` database functions<br>• the `gate-open` and `invitation-status` Edge Functions, including the retries and the push after commit<br>• the calls to P-F05's recording functions (E-08 receipts and summaries)<br>• the rate limits<br>• W-01, W-02 and S-10 with its `GateSimulatorRepository`<br>• the test harness and the backend suite (§13)<br>• the performance measurements | Claude Code |
| Contributing developer | None assigned (D-57) | — | — |
| Reviewer and merger; owner of shared code | Lior Karayev (C) | Reviews and merges every PR (`AGENTS.md` §4.1 rule 4). Owns shared infrastructure: deployment, backend setup, CI (a CI change is High tier), the router and the composition root. He builds no P-F04 code (D-39; D-54 is superseded) | — |

---

## 2. Product Summary and Vision

A guest opens the invitation link in any mobile browser, with no install and no registration (W-01). The page shows whether access is valid now, or when it next will be, the remaining openings, and one "Open gate" button.

The server validates every request in **one atomic transaction** (Master Diagram 3) and opens a **simulated** gate for 5 seconds, which the community administrator watches on S-10. Real gate hardware is out of scope (D-02).

---

## 3. Problem and Need

Master PRD §3: guests wait at the gate or phone the resident, residents must be available at the moment of arrival, and existing gate apps make the guest install the app and register (Master §5). The need is entry that needs no one else present, works on any phone, and enforces the resident's limits every time. No user research has been done yet; G4 is measured in Sprint 4.

---

## 4. Target Audience and User Types

From the Master PRD §4 role table.

| User type | May | May not |
|---|---|---|
| Guest (anonymous, holds a link) | Open W-01; see the gate, the validity and the remaining openings; request an opening within the rules | See the resident's details (NFR-09). Change the permission. Get more openings than the limit |
| Registered guest | The same; in the app through S-11 once deep links exist (FR-22, Could, P-F03) | Gain extra rights from having an account |
| Community administrator | Open S-10 for their own community: gate tiles and the **last 10 events** of its gates (PD-F04-11) | Open a gate from S-10. Browse history. See another community. Read tokens |
| Resident (owner) | Receive the result in Activity and the push (P-F05 settings) | Open S-10 |
| System | Run Diagram 3; write the receipt, counter, `simOpenUntil` and event in one transaction; send the push after a GRANTED commit | Grant on uncertainty (NFR-11) |

---

## 5. Existing Solutions and Differentiation

Master PRD §5: the vendor app requires the guest to be an app user, and dial-to-open and shared codes cannot enforce a schedule or a count. Porta needs one link, works in any browser, and checks every request on the server.

---

## 6. Goals and Success Metrics

| Goal | Success metric for P-F04 |
|---|---|
| G1 | Every P-F04 criterion in §9 passes at its earliest level. This is the feature-done level; there is no earlier slice (§7) |
| G2 | The backend suite of §13.2 (≥ 25 scenarios, plus the P-F02 window vectors) passes 100%, with **0 incorrect grants**. Concurrency scenarios run ≥ 100 times each with their invariants |
| G4 | ≤ 2 taps from opening the link to a grant. First-time participants succeed without help: **5 out of 5** (n = 5, Sprint 4; ≥ 90% of 5 means all five, review N-m13). The device model and browser are recorded in `TEST_REPORTS.md` |
| G5 | Under the NFR-01 conditions, 95th percentile of 50 trials: the result on the page in ≤ 2 s, and S-10 showing OPEN in ≤ 2 s. The device model and browser are recorded in `TEST_REPORTS.md`, and the same device is used for AC-04.1 (review N-m13) |
| G6 | 0 open critical or high findings on tokens, the functions' privileges, rate limits, the transaction and the guest page |

---

## 7. Product Scope and Prioritization

Milestone: **M2 (30 Jan 2027, proposed)**. There is **no slice now**. Gate opening, counters, rate limits and tokens may never run in the app (architecture §7), so P-F04 has no local stand-in. The sprints below are the earliest possible ones.

| Item | Priority | Sprint slice or later (sprint) |
|---|---|---|
| Decisions PD-F04-1 (token in the status lookup) and PD-F04-4 (per-IP summary) by Lior; the Master PRD edit in its own PR | Must | S2: decisions only |
| `request_gate_open` and `get_invitation_status` database functions (§8.3) | Must | Later: earliest S3, after Q-09, P-F02's backend and P-F03's `create_invitation` |
| Edge Functions with retries, privileges, the IP source and the push after commit | Must | Later: with the functions. The push needs P-F05's device tokens (S3-05) |
| Rate limits that deny with `RATE_LIMITED` (NFR-06) | Must | Later: with the functions |
| **Rate-limit summary rows** (FR-26) | Must | **S3-04**, as SPRINT_PLAN S2-09 and S3-04 say. **P-F05's recording function writes them** (#93); F04's SQL calls it |
| Test harness and the §13.2 suite | Must | Later: with the functions (S2-09 on hold) |
| W-01 (all states) and W-02 | Must | Later: after Q-14/Q-15 (D-35) and the functions |
| S-10 and `GateSimulatorRepository` | Must | Later: with the functions |
| Performance (S4-05), security review, usability | Must | S4 |
| In-app S-11 (FR-22) | Could | P-F03 |

**Out of scope:**

- Real gate hardware.
- Offline opening (NFR-14).
- A PIN, phone check or proximity check (Q-13).
- Opening a gate from S-10.
- Browsing history as an administrator (retired S-09).
- Residents' own entry.

---

## 8. Functional Requirements

| FR | Summary (full text: Master PRD §8.4, §8.5) | Priority |
|---|---|---|
| FR-19 | A valid link shows the community, gate, validity, valid now or the next window, the remaining openings and "Open gate"; never the resident's phone or address | Must |
| FR-20 | Validation by Diagram 3; a grant commits the receipt, counter + 1, gate open-until and event in one transaction; notifications only after the commit | Must |
| FR-21 | A plain-language reason for every denial; the 11 codes; an invalid link reveals nothing | Must |
| FR-24 | OPEN while now is before `simOpenUntil`; a grant sets it to grant time + 5 s | Must |
| FR-25 | S-10: each gate's live state and the last events (time, guest name, result), without a manual refresh | Must |
| FR-26 (P-F05) | Every request is recorded; rate-limited denials become one summary per invitation (or per client IP for invalid links) per minute. **P-F05's recording functions write these rows; F04's SQL calls them in its transaction** (#93) | Must |
| FR-29 (P-F05) | A push on a granted opening. **F04's Edge Function sends it after the commit** (PD-F04-10); P-F05 owns the switches and the device tokens | Should |

The order of checks 1–9 and the receipt-before-quota rule are those of **Master Diagram 3**. §8.3 specifies how they are implemented.

### 8.1 Rules

| ID | Rule | Source |
|---|---|---|
| FD-04.01 | **The token on the page.**<br>• The `#` fragment is **mandatory**: links have the form `https://<host>/i/#<token>`, and the token never appears in a path or a query string.<br>• The page reads the fragment and sends the token only in **POST bodies**.<br>• `Referrer-Policy: no-referrer`.<br>• The status lookup needs PD-F04-1, which amends **NFR-05, NFR-19 and the wording of AC-08.11 and AC-08.12**. The Master edit is a separate PR that Lior approves. Until then, the status lookup is not built. | NFR-05, NFR-19, FR-19 |
| FD-04.02 | **What the status lookup changes.** It changes **no permission, invitation, receipt, event or gate state**. The only write it may make is the per-IP counter increment for an unknown token (FD-04.10). Crawlers do not run scripts, so previews see only the static HTML (`og:title` "Porta invitation") | NFR-19 |
| FD-04.03 | **One rule set.**<br>• Checks 2–9 call **P-F02's SQL window and status functions**, so the PD-F02-5, PD-F02-6 and PD-F02-15 semantics apply: inclusive one-time end, exclusive recurring end, local wall-clock windows.<br>• The status lookup runs the same checks read-only, at its own decision instant.<br>• The page's status and a later request's result **may legitimately differ**: time passes, the state changes, a rate limit applies, or a replay returns a stored earlier result. Tests compare them at the **same** instant and state, not across calls. | FR-19, FR-20, review Q-5 |
| FD-04.04 | **Request IDs and the button.**<br>• Each new tap creates a new request ID (UUID v4).<br>• A retry after "couldn't confirm" reuses the same ID and gate.<br>• On tap: "Opening…", disabled.<br>• After a grant: disabled through a 5-second countdown, computed from the server's `openUntil` and `serverTime`. Then the page asks for the status again. | AC-07.2, AC-07.3 |
| FD-04.05 | **Client timeout.** No answer within 10 s → the "couldn't confirm" state, and a retry with the same ID. The page never shows success without a server answer | AC-07.2, NFR-11 |
| FD-04.06 | **Who may call what** (PD-F04-13).<br>• The page calls only the **Edge Functions** `invitation-status` and `gate-open`.<br>• **`EXECUTE` on `request_gate_open`, `get_invitation_status` and their helpers is revoked from `anon` and `authenticated`**, so a direct `/rpc` call with the anon key is refused. Only the Edge Functions call them, with the service role, which stays on the server.<br>• The client IP comes **only** from the header that the platform sets and documents as trusted, read in the Edge Function. Client-supplied forwarding headers are ignored; the exact header is confirmed when the shared Supabase project is set up (D-34 Confirmed).<br>• The IP is reduced at once to an HMAC digest. The HMAC key is a free server secret (an Edge Function secret), never in the repository.<br>• The Edge Function sets `channel`: `WEB` for the guest endpoint, `APP` for the signed-in path (S-11). | NFR-04, NFR-05, NFR-06, M-8 |
| FD-04.07 | **The transaction** (PD-F04-12). See §8.3 | FR-20, Diagram 3, M-7 |
| FD-04.08 | **Fail-closed answer.**<br>• If the retries run out, or any other error occurs, the Edge Function answers **HTTP 503 `{"error": {"code": "gate-open-unconfirmed"}}`**. This is not a reason code and is never `GRANTED`.<br>• The page shows the "couldn't confirm" state.<br>• The failure is logged **by the Edge Function**, with no token and no IP. A log row written inside the rolled-back transaction would be lost. | NFR-11, AC-07.8, m-8 |
| FD-04.09 | **E-08 writes** (PD-F04-9).<br>• **F04's SQL writes no E-08 row itself.** Inside its transaction it calls P-F05's `porta_private.record_gate_receipt` and `record_rate_limit_summary`, the only writers of E-08 (Lior, 21 Dec 2026; contract in #93). P-F05 owns the table and the read side. F04 may read E-08: the receipt of a replay, the quota count and the last events of S-10.<br>• Before a receipt lookup, F04 normalises the request ID with `normalise_request_key`, because E-08 stores 32 lower-case hex characters.<br>• A receipt is unique on **(`invitationId`, `requestId`)**, never on `requestId` alone. Request IDs come from an anonymous client.<br>• A receipt is written for every `request_gate_open` that reaches the receipt lookup and is not a replay, a `DUPLICATE_REQUEST` or a `RATE_LIMITED` denial.<br>• An `INVALID_LINK` under the limit, and every status lookup, write **no** event. For `INVALID_LINK` this narrows FR-26 ("records every gate-open request"): **PD-F04-17**, in the same Master edit as PD-F04-1 and PD-F04-4. | FR-26, E-08, M-4 |
| FD-04.10 | **Rate limits** (PD-F04-3, PD-F04-16).<br>**Per invitation:**<br>• The window is the **clock minute containing the decision instant t**.<br>• It counts the receipts of that invitation created in that minute, granted or denied. Replays are not counted.<br>• The 11th request gets `RATE_LIMITED`. `RATE_LIMITED` denials are **not counted** and do **not** extend the lock-out.<br>• Fixed windows allow up to 10 requests at 12:00:59 and 10 more at 12:01:00, so 20 in about 2 s. This is an accepted property.<br>**Per IP:**<br>• Requests with an unknown or malformed token (lookups and opens alike) increment a per-minute bucket keyed by the IP digest.<br>• When the current and previous 9 buckets sum to ≥ 30, the next one gets `RATE_LIMITED` and is not counted.<br>• Valid tokens are never counted or blocked by the per-IP limit.<br>**Status lookups of valid links** are not counted in the invitation quota (PD-F04-2). | NFR-06, AC-08.3, M-17 |
| FD-04.11 | **Summary rows** (FR-26; S3-04; B-2).<br>• Written by `record_rate_limit_summary` (P-F05, #93), which F04 calls once for each `RATE_LIMITED` answer of `request_gate_open`; a status lookup writes no event (FD-04.02). The answer is returned as data, never raised, so that the count is kept.<br>• **Per invitation:** one `RATE_LIMIT_SUMMARY` row per (invitation, minute), created on the first `RATE_LIMITED` denial and incremented by an atomic upsert (`attemptCount = attemptCount + 1`), so concurrent denials lose no count. It counts **only** denials.<br>• **Per IP:** depends on Lior's choice of PD-F04-4. The recommended option (b) is one unkeyed row per minute for all rate-limited invalid-link attempts, with community, permission and gate empty. That needs an FR-26 wording amendment. | FR-26, E-08 |
| FD-04.12 | **Gate state.**<br>• `simOpenUntil = greatest(simOpenUntil, t + 5 s)`, where t is the attempt's single decision instant. It never moves backwards.<br>• OPEN while server time < `simOpenUntil`; CLOSED otherwise; INACTIVE when `isActive` is false.<br>• E-03 gets the nullable timestamp column `sim_open_until` on the backend. The shared Dart `Gate` is unchanged (§11.3). | FR-24, M-7 |
| FD-04.13 | **S-10** (PD-F04-11).<br>• Administrator only, own community only.<br>• It polls one **REST RPC**, `simulator_state()`: a security-definer function limited to the caller's community, not table-wide row rules. It polls every 1 s **while the screen is visible**, and stops when the app is paused or the screen is hidden.<br>• It shows a tile per gate (OPEN with seconds left, CLOSED, INACTIVE) and the **last 10 events** of its own community's gates: time, gate, guest name, result. Showing the **reason** too is a **proposed addition to FR-25**.<br>• No history browsing and no control that opens a gate.<br>• Tolerances: OPEN within 2 s of the grant; CLOSED shown 5–6 s after the grant (5 s ± 1 s polling).<br>• If no update succeeds for 5 s, it shows "stale" and does not present the tiles as current. | FR-25, AC-11.4, M-6, m-7 |
| FD-04.14 | **Push after commit** (PD-F04-10).<br>• After a **GRANTED commit**, and only in the call that created that receipt, the `gate-open` Edge Function sends a push. Conditions: the permission's `notifyOnEntry` (E-04, P-F02) is on, and the owner's global switch (P-F05) is on.<br>• It uses FCM with P-F05's device tokens. FCM credentials are server secrets.<br>• No push on a replay, a denial or `RATE_LIMITED`.<br>• A push failure is logged and **never undoes** the opening. | FR-20, FR-29, M-5 |
| FD-04.15 | **Automatic re-check.**<br>• For `NOT_STARTED` and `OUTSIDE_HOURS`, the page offers "Check again" and also re-checks by itself at the next window start.<br>• The timer is chained in steps of at most 1 hour, because a single `setTimeout` above about 24.8 days fires at once.<br>• It also re-checks on `visibilitychange` when the tab returns, because background tabs throttle timers.<br>• **A window that ends during the 5 s countdown** (review N-m12): after the countdown the page shows the state of a fresh status lookup. A one-time end → `guest.expired` (Final); a recurring window end → `guest.outsideHours` with the next window (Recoverable, the Success → Recoverable edge of §10); the last window → `guest.expired`. | AC-08.1, m-10 |
| FD-04.16 | **Privacy and hardening.**<br>• W-01 shows the community name and the guest name, never the resident's details.<br>• W-02 is identical for every unknown link.<br>• Headers: `Referrer-Policy: no-referrer`, and a `Content-Security-Policy` with `script-src 'self'` and `connect-src` set to the backend origin. No third-party scripts.<br>• **Tokens never appear in:** Edge Function logs, Postgres logs, hosting access logs, analytics, or the browser console. | NFR-05, NFR-09, m-17 |
| FD-04.17 | **Malformed input.**<br>• A token that is empty, longer than 256 characters, or not base64url is treated **exactly** like an unknown token: the same response, counted per IP.<br>• A missing or malformed `requestId` or `gateId` (not a UUID) gives **HTTP 400 `{"error": {"code": "bad-request"}}`**. Nothing is recorded or counted. | m-16 |
| FD-04.18 | **Localisation of W-01** (Q-6).<br>• Every text is a message key (§8.2), with Hebrew and English tables shipped with the page.<br>• Hebrew by default; English when the browser language does not start with `he` (proposed).<br>• Dates are `ddd dd/MM HH:mm`, 24-hour (NFR-17). The Master examples ("Tue 8 Dec 08:00") are illustrations only.<br>• Every message element carries `data-message-key`, and E2E tests assert the key and the code, not English text. | NFR-17 |

### 8.2 Reason codes, message keys and their criteria

This is the **single list** of reason codes and keys; P-F05 cites it (review Q-7). "Recoverable" and "final" are the W-01 groups (Master §10). Texts marked *proposed* go to the UX review and the Hebrew translation.

| Code | Kind | Message key | English text | Request-level AC | Page AC |
|---|---|---|---|---|---|
| `NOT_STARTED` | Recoverable | `guest.notStarted` | "Your access starts on {date, time}" (AC-08.1) | AC-08.15 | AC-08.1, AC-08.14 |
| `OUTSIDE_HOURS` | Recoverable | `guest.outsideHours` | "Your access is on {days} {hours}. Next: {next}" (AC-02.2 pattern) | AC-08.16 | AC-08.17 |
| `SUSPENDED` | Recoverable | `guest.notActive` | *Proposed:* "This invitation isn't active right now. Please contact your host." It fits both host suspension and a removed owner | AC-08.9, AC-08.18 | AC-08.18 |
| `GATE_INACTIVE` | Recoverable | `guest.gateUnavailable` | "Temporarily unavailable" (AC-07.4) | AC-11.3 | AC-07.4 |
| `RATE_LIMITED` | Recoverable | `guest.rateLimited` | "Too many attempts. Please wait a minute and try again." (FR-21) | AC-08.5, AC-08.7 | AC-08.19 |
| `CANCELLED` | Final | `guest.cancelled` | "This invitation was cancelled by your host" (AC-04.1) | AC-08.8 | AC-08.8 |
| `EXPIRED` | Final | `guest.expired` | *Proposed:* "This invitation has ended. Contact your host if you need a new one." | AC-08.20 | AC-07.10, AC-08.20 |
| `EXHAUSTED` | Final | `guest.exhausted` | "No openings left. Contact your host." (AC-08.2) | AC-08.2, AC-08.4 | AC-07.9 |
| `INVALID_LINK` | W-02 | `guest.invalidLink` | "This invitation link isn't valid. Ask your host for a new one." | AC-08.3 | AC-08.3 |
| `GATE_NOT_ALLOWED` | Crafted only | `guest.tryAgain` | *Proposed:* the page reloads the status and shows "Please try again." | AC-07.4 | AC-08.21 |
| `DUPLICATE_REQUEST` | Crafted only | `guest.tryAgain` | *Proposed:* as above; the next tap uses a new ID | AC-07.6 | AC-08.21 |
| (`gate-open-unconfirmed`, not a code) | Unconfirmed | `guest.unconfirmed` | AC-07.2 text | AC-07.8 | AC-07.2 |

**After `RATE_LIMITED`** (review Q-5): the page shows `guest.rateLimited` with "Check again". "Check again" calls the status lookup, which is not limited for valid links, and returns to the ready state or the current reason.

**Precedence matrix.** When several checks fail at once, the first failing check in Diagram 3 wins (FR-13). These cases are AC-08.22:

| Situation | Result |
|---|---|
| Unknown token, even if a matching receipt exists elsewhere | `INVALID_LINK` |
| Replay to another gate, with the invitation over its quota | `DUPLICATE_REQUEST` (receipt lookup before quota) |
| Over quota, and the permission cancelled | `RATE_LIMITED` (quota before checks 2–9) |
| Cancelled and expired | `CANCELLED` |
| Suspended, outside hours and exhausted | `SUSPENDED` |
| Owner removed and gate inactive | `SUSPENDED` (check 4 before check 8) |
| Not started and gate inactive | `NOT_STARTED` |
| Expired and gate inactive | `EXPIRED` |
| Outside hours and exhausted | `OUTSIDE_HOURS` |
| Wrong gate and exhausted | `GATE_NOT_ALLOWED` |
| Gate inactive and exhausted | `GATE_INACTIVE` |

### 8.3 The gate-open transaction (PD-F04-12)

Isolation: **READ COMMITTED with explicit row locks.** One database call is one attempt. The steps of one attempt:

1. **Decision instant.** Take **t** once (`porta_now()`, §13.1) and use it for every time check, the quota minute and `simOpenUntil`.
2. **Check 1.** Look up the invitation by token digest, without a lock.
   - **Unknown token:** upsert the per-IP bucket. This is the only row locked in this branch. Return `INVALID_LINK`, or `RATE_LIMITED` if over the limit (with the summary, from S3-04 and per PD-F04-4). No receipt is written.
3. **Lock the invitation** (`FOR SHARE`), then **the permission** (`FOR NO KEY UPDATE`). This serialises every request for this invitation.
4. **Receipt lookup** on (`invitationId`, `requestId`).
   - Same gate → return the stored result.
   - Another gate → `DUPLICATE_REQUEST`, with nothing written.
5. **Quota count** for the minute of t. When over the limit: call `record_rate_limit_summary` (from S3-04) and return `RATE_LIMITED`.
6. **Lock** the owner's user row (`FOR SHARE`), then **the gate** (`FOR NO KEY UPDATE`).
7. **Checks 2–9**, in Master order, using P-F02's SQL functions at t.
8. **Write, receipt first** (review N-m6). Call `record_gate_receipt` (`DENIED` with the first failing reason, or `GRANTED`, and the openings left after this request) inside a `BEGIN … EXCEPTION WHEN unique_violation THEN … END` sub-block. Only after the insert succeeds, on a grant: `usedOpenings + 1` and `simOpenUntil = greatest(simOpenUntil, t + 5 s)`. Then commit.
9. **Receipt insert fails** with `unique_violation` (23505), for example a racing replay → the sub-block rolls back only the insert; nothing has been counted yet. The attempt reads the stored receipt and returns it as a replay.

**Global lock order:** invitation → permission → that invitation's receipt and summary rows → owner's user row → gate. Per-IP bucket rows are locked only when no other row is held.

**Other transactions take at most one of these rows, so no cycle is possible:**

| Operation | Locks |
|---|---|
| P-F02 lifecycle actions | the permission row only |
| Removal (P-F01) | the user row only |
| Gate deactivation (setup script) | the gate row only |
| P-F02 create | inserts rows; key-share locks on the gate and user rows through foreign keys, which `FOR NO KEY UPDATE` does not block |

**Retries happen in the Edge Function**, because a PL/pgSQL function cannot retry itself:

- On SQLSTATE **40001** (serialization failure) or **40P01** (deadlock), it calls again with the same inputs.
- It makes up to **3 retries** after the first attempt ("retried up to 3 times", Master Diagram 3), so at most 4 attempts.
- Then it gives the fail-closed answer (FD-04.08). Every attempt runs every check again on fresh data.

---

## 9. User Stories and Use Scenarios

Types: **H** · **E** · **X**.

**Layers:**

- **backend**: the §13.1 harness.
- **E2E (browser)**: Chrome on Android, or headless Chrome with fake timers.
- **widget**: S-10.
- **manual**.

**Earliest:** every criterion needs **+backend +P-F02 +P-F03** at least. "+S3-04" marks the summary rows, and "+P-F05" marks the push.

Master criteria are summarised (full text: Master PRD §9.2, §9.3). New criteria are marked *new*. Tests assert codes and `data-message-key`, not English text.

**US-07** — As a guest, I want to open the gate from the link I received, without installing anything, so that I can get in quickly.

| ID | Type | Criterion | Test layer | Earliest |
|---|---|---|---|---|
| AC-07.1 | H | 2 openings left → "Open gate · Main" → within 2 s "Gate opening", S-10 shows Main OPEN for 5 s, "1 opening left", a Granted event | E2E + manual timing | base |
| AC-07.2 | E | No answer within 10 s → `guest.unconfirmed`. The counter changes only on a grant. A retry with the same ID returns the original result and never counts twice | backend + E2E | base |
| AC-07.3 | X | Several taps within 3 s → one request processed, at most one counted. "Opening…" disabled; then disabled with a countdown for 5 s | E2E + backend | base |
| AC-07.4 | X | Exactly one "Open gate · Main". If Main is inactive: disabled, `guest.gateUnavailable`. A crafted request for another gate → `GATE_NOT_ALLOWED`, nothing counted | E2E + backend | base |
| AC-07.5 *new* | X | A grant whose answer was lost after the commit is retried with the same ID → the stored GRANTED with the same remaining count; the counter and the events are unchanged | backend | base |
| AC-07.6 *new* | E | A committed request ID sent again for another gate → `DUPLICATE_REQUEST`; no receipt; nothing counted | backend | base |
| AC-07.7 *new* | X | Main open until t₀+2 s, a grant at t₀ → `simOpenUntil = t₀+5 s`. Two concurrent grants at Main with decision instants t₁ < t₂ → `simOpenUntil = t₂+5 s`, never t₁+5 s (≥ 100 repeats) | backend | base |
| AC-07.8 *new* | E | Fault hook after the counter update → rollback: the counter is unchanged and there is no receipt. The answer is 503 `gate-open-unconfirmed`, never GRANTED. The page shows `guest.unconfirmed`. The Edge Function log has one failure line with no token or IP | backend + E2E | base |
| AC-07.9 *new* | X | 1 opening left → granted → after the countdown, `guest.exhausted`; the button does not return | E2E | base |
| AC-07.10 *new* | X | A one-time end that falls during the countdown → afterwards `guest.expired`, not the button | E2E (fake timers) | base |
| AC-07.11 *new* | X | The phone clock is one hour off → the validity and the countdown follow `serverTime` | E2E | base |
| AC-07.12 *new* | E | The body sends `channel=APP` to the guest endpoint → stored as `WEB` | backend | base |
| AC-07.13 *new* | X | The same (invitation, requestId) sent twice at the same moment (barrier, ≥ 100 repeats) → exactly one receipt, the same answer for both, counted at most once | backend | base |
| AC-07.14 *new* | X | Fault hook: 3 serialization conflicts, then success → one GRANTED, counter + 1. 4 conflicts → 503 `gate-open-unconfirmed`, counter unchanged, no receipt | backend | base |
| AC-07.15 *new* | E | A direct `/rpc/request_gate_open` or `/rpc/get_invitation_status` call with the anon key, or with a resident's key → refused (permission denied); nothing recorded | backend | base |
| AC-07.16 *new* | E | Requests with a missing or non-UUID `requestId` or `gateId` → 400 `bad-request`; nothing recorded or counted | backend | base |
| AC-07.17 *new* | H | After a GRANTED commit, with `notifyOnEntry` on and the global switch on → exactly one push for that receipt | backend + manual | +P-F05 |
| AC-07.18 *new* | X | No push is sent for: a replay of that request, a denial, `RATE_LIMITED`, `notifyOnEntry` off, or the global switch off. A push failure (fault hook) → the opening stays granted and the counter is unchanged by the failure | backend | +P-F05 |
| AC-07.19 *new* | H | The link survives the main channels: shared through WhatsApp, SMS, email and copy-paste, and scanned from the QR. Each opens W-01 with the token intact after `#`; W-02 never appears | manual + E2E (QR decode) | +P-F03 |
| AC-07.20 *new* | X | A recurring window that ends during the countdown (a grant on Tue 8 Dec 11:59:58) → after the countdown `guest.outsideHours` with the next window (Tue 15 Dec 08:00), not the button. If it was the last window → `guest.expired` (FD-04.15, review N-m12) | E2E (fake timers) | base |

**US-08** — As a guest, I want a clear explanation when I can't get in, so that I know what to do next.

| ID | Type | Criterion | Test layer | Earliest |
|---|---|---|---|---|
| AC-08.1 | E | Start in the future → `guest.notStarted` with the start, Open disabled, "Check again"; the page refreshes itself when the window opens | E2E (fake timers) | base |
| AC-08.2 | E | Used = limit → `guest.exhausted`; requests denied with `EXHAUSTED` | backend + E2E | base |
| AC-08.3 | E | A made-up link → generic W-02 with no details; the attempt is counted toward the per-IP limit (NFR-06) | backend + E2E | base |
| AC-08.4 | X | 1 opening left, two devices at the same moment → exactly one grant, the other `EXHAUSTED`, used = limit (≥ 100 repeats) | backend | base |
| AC-08.5 *new* | E | 11 open requests with new IDs on one invitation, all with t in the same clock minute → the 11th gets `RATE_LIMITED` and no receipt. A 12th, also limited, does not extend the lock-out: at the next minute a request is processed. Replays during the lock-out return their stored results | backend | base |
| AC-08.6 *new* | X | Over quota, and the retry of a committed request → the stored result, not `RATE_LIMITED` | backend | base |
| AC-08.7 *new* | E | **Denial behaviour.** 30 unknown-token lookups from one IP digest over the last 10 clock minutes → the 31st gets `RATE_LIMITED` and is not counted. A valid link from the same IP is still processed. When the oldest bucket leaves the 10-minute window, requests are accepted again. *(Summary rows: AC-08.23)* | backend | base |
| AC-08.8 *new* | E | A cancelled permission's link → `guest.cancelled` (check 2), not W-02 | backend + E2E | base |
| AC-08.9 *new* | E | Owner's membership `REMOVED` → `SUSPENDED`, page key `guest.notActive` | backend + E2E | base |
| AC-08.10 *new* | X | Two permissions at one gate, 3 openings left and 1 left, five concurrent requests with a barrier, ≥ 100 repeats. Invariants: used ≤ limit for each permission; used = the number of GRANTED receipts; one receipt per (invitation, requestId); no deadlock is returned to a client | backend | base |
| AC-08.11 *new* | E | A link pasted into two messaging apps → each preview shows only "Porta invitation"; no event, receipt or counter change. **Automated:** fetch the static HTML without running scripts and check `og:title` and the absence of guest data. *(New in this PRD: it details NFR-19. PD-F04-1 amends NFR-19, not this criterion)* | backend + manual | base |
| AC-08.12 *new* | E | The token appears in no URL path or query, no Referer header, and none of the Edge Function logs, Postgres logs, hosting access logs or browser console | E2E (request capture) + log inspection | base |
| AC-08.13 *new* | E | No resident name, phone or address in W-01 or any response; W-02 has no community, gate or person detail | E2E + review | base |
| AC-08.14 *new* | X | W-01 open on `NOT_STARTED` one minute before the start → the ready state without a tap. A start 30 days ahead → chained timers, no immediate firing. A tab returning from the background → an immediate re-check | E2E (fake timers) | base |
| AC-08.15 *new* | E | A request before the start → `NOT_STARTED`, no counter change, one DENIED receipt | backend | base |
| AC-08.16 *new* | E | A recurring permission, a request on a non-selected weekday, and on a selected day at the window end → `OUTSIDE_HOURS`; one DENIED receipt each | backend | base |
| AC-08.17 *new* | E | W-01 for `OUTSIDE_HOURS` → `guest.outsideHours` with the next window, Open disabled, "Check again", and an automatic re-check at the next window | E2E (fake timers) | base |
| AC-08.18 *new* | E | The host suspends → request `SUSPENDED`; the page shows `guest.notActive` with "Check again"; after a resume, "Check again" returns to ready | backend + E2E | base |
| AC-08.19 *new* | E | After `RATE_LIMITED`, the page shows `guest.rateLimited` and "Check again". "Check again" (a status lookup of a valid link) is not limited and shows ready | E2E | base |
| AC-08.20 *new* | E | One-time request at exactly `validUntil` → GRANTED; at `validUntil` + 1 ms → `EXPIRED`. The page shows `guest.expired` with no actions | backend + E2E | base |
| AC-08.21 *new* | E | A crafted `GATE_NOT_ALLOWED` or `DUPLICATE_REQUEST` answer reaches the page → it reloads the status, shows `guest.tryAgain`, and the next tap uses a new request ID | E2E (stubbed answer) | base |
| AC-08.22 *new* | X | The precedence matrix of §8.2, one test per row | backend | base |
| AC-08.23 *new* | E | **Summary rows.** 30 open requests on one invitation in one clock minute → 10 processed, 20 `RATE_LIMITED`, **one** summary with `attemptCount` 20. Requests straddling a minute boundary → **two** summaries. 20 concurrent denials → `attemptCount` 20, no lost count. An unknown token under the limit → **no** event. *(Per-IP summary per PD-F04-4)* | backend | +S3-04 |
| AC-08.24 *new* | E | A token that is empty, 300 characters long, or not base64url → the same answer as an unknown token, counted per IP | backend | base |
| AC-08.25 *new* | E | W-01 responses carry `Referrer-Policy: no-referrer` and the CSP of FD-04.16. The page loads no script from another origin | E2E (header and DOM check) | base |
| AC-08.26 *new* | X | An opening races a suspend, a removal and a gate deactivation (each ≥ 100 repeats). Either the grant commits first and the action afterwards, or the request is denied with `SUSPENDED` / `GATE_INACTIVE`. Never a grant after the action has committed | backend | base |
| AC-08.27 *new* | E | **Client IP** (review N-m10). A spoofed `X-Forwarded-For` or other forwarding header sent by the client is ignored; the IP comes only from the platform's trusted header (PD-F04-13). No raw IP is stored in any table or log: only the keyed digest. IPv4 is bucketed per address; IPv6 per /64 prefix. Shared addresses (CGNAT) share one bucket, which is accepted | backend | base |
| AC-08.28 *new* | E | **Order of answers** (review N-m10). A request that is both malformed (`requestId` not a UUID) and carries an unknown token → 400 `bad-request`, checked before the token; nothing is counted per IP | backend | base |
| AC-08.29 *new* | E | **Localisation** (review N-m11, PD-F04-15). A browser whose first language is any `he*` tag, or with no language → Hebrew, RTL. Any other language → English. Dates show as `ddd dd/MM HH:mm` in the community time zone. `{days}` lists the selected weekdays in order Sunday → Saturday, in the page language | E2E | base |
| AC-08.30 *new* | E | **Combined reasons** (review N-m11). A crafted request for the wrong gate while the right gate is inactive → `GATE_NOT_ALLOWED` (check 7 before check 8) | backend | base |

**US-11** — As an administrator, I want to watch the community's gates in a simulator, so that the demo reflects real gate behaviour.

| ID | Type | Criterion | Test layer | Earliest |
|---|---|---|---|---|
| AC-11.3 | E | Gate "North" is inactive → its button is unavailable; requests are denied with `GATE_INACTIVE` | backend + E2E | base |
| AC-11.4 | H | S-10 open, a grant → the tile is OPEN within 2 s and CLOSED **5–6 s** after the grant (± 1 s polling), without a refresh | widget (fake repository and FakeClock) + E2E | base |
| AC-11.5 *new* | E | A non-administrator opening S-10 or calling `simulator_state()` → refused. An administrator sees only their own community's gates and events | widget + backend | base |
| AC-11.6 *new* | X | No successful update for 5 s → "stale" is shown and the tiles are not presented as current; it reconnects by itself | widget | base |
| AC-11.7 *new* | H | A grant and a denial at the community's gates → both appear in the S-10 event list within 2 s, newest first, at most 10 rows, with time, gate, guest name and result (the reason per PD-F04-11) | widget + E2E | base |
| AC-11.8 *new* | X | An inactive gate shows an INACTIVE tile (text, not colour alone) | widget | base |
| AC-11.9 *new* | X | S-10 hidden or the app paused → polling stops; visible again → it resumes | widget | base |
| AC-11.10 *new* | E | S-10 has **no** control that opens a gate; it only shows state. Gates open only through `gate-open` (review N-m11) | widget | base |

**Use scenarios:**

- **A:** the guest opens the link → ready → tap → success with the countdown → 1 left.
- **B:** outside the hours → reason and next window → automatic re-check.
- **C:** the administrator demonstrates S-10 while two guests open the gate.

---

## 10. Screens and User Experience

Wireframes: Master Diagrams 6a and 6b; they are not redrawn. The changes from them:

- the token sits after `#`;
- the neutral SUSPENDED text;
- S-10 shows the denial reason (proposed), a live or stale indicator, and at most 10 events.

| Screen | Integration point |
|---|---|
| W-01, W-02 | A static HTML/JS page, if D-35 is confirmed (Q-14), deployed by shared infrastructure (Lior) |
| S-10 | **Route `/admin/simulator`.** Lior's `redirectForSession` guards only `/admin` exactly, so it must be extended to every `/admin/…` path. That is a small router PR in Lior's scope. `lib/features/gate_access/` is registered with its owner in integration guide §2 |

```mermaid
stateDiagram-v2
  [*] --> Loading
  Loading --> InvalidLink: INVALID_LINK (W-02)
  Loading --> Ready: valid now
  Loading --> Recoverable: NOT_STARTED, OUTSIDE_HOURS, SUSPENDED, GATE_INACTIVE, RATE_LIMITED
  Loading --> Final: CANCELLED, EXPIRED, EXHAUSTED
  Ready --> Opening: tap (new request ID)
  Opening --> Success: GRANTED
  Opening --> Recoverable: recoverable denial
  Opening --> Final: final denial
  Opening --> Unconfirmed: no answer in 10 s, or gate-open-unconfirmed
  Opening --> Loading: GATE_NOT_ALLOWED or DUPLICATE_REQUEST (reload)
  Unconfirmed --> Opening: retry (same request ID)
  Success --> Ready: after 5 s, openings left and window open
  Success --> Final: after 5 s, exhausted or expired
  Recoverable --> Loading: Check again, window opens, or tab visible again
```

| Screen | State | What the user sees | Source |
|---|---|---|---|
| W-01 | Loading | The Porta name and progress until the status arrives (≤ 3 s, NFR-02) | NFR-02 |
| W-01 | Ready | Greeting, validity with the zone, "Valid now", remaining openings, one large "Open gate · [gate]", the hint "Tap only when you are at the gate" | FR-19 |
| W-01 | Opening / Success / Unconfirmed | FD-04.04, FD-04.05, FD-04.08 | AC-07.1–AC-07.3, AC-07.8 |
| W-01 | Recoverable / Final | §8.2 | FR-21 |
| W-02 | Invalid link | One generic sentence | AC-08.3 |
| S-10 | Live / stale | Tiles and events / a stale indicator | FR-25, AC-11.6 |

**RTL and accessibility** (NFR-15, NFR-17):

- Hebrew right-to-left layout.
- URLs, times and counts are isolated left-to-right units.
- Touch targets ≥ 48×48 dp; contrast ≥ 4.5:1.
- Status is never shown by colour alone.
- W-01 announces each state change once through a live region, but not the countdown seconds.
- W-01 meets WCAG 2.1 AA.

---

## 11. Data and External Interfaces

### 11.1 Entities

| Entity | Use in P-F04 | Notes |
|---|---|---|
| E-03 Gate | Read; `sim_open_until` written on a grant | Nullable timestamp column on the backend, as in Master E-03 |
| E-08 AccessEvent | **Written by P-F05's recording functions, called by F04's SQL**: receipts now, summaries from S3-04 | Unique (`invitationId`, `requestId`) for receipts. Unique (`invitationId`, minute) for per-invitation summaries. `channel` set by the Edge Function. P-F05 reads it |
| Per-IP buckets (server-only table) | Written | (`ipDigest`, minute) → count. Kept for 10 minutes, then deleted. Not an entity of the Master PRD and never readable by clients |
| E-04, E-06 | Read; `usedOpenings` + 1 on a grant; `notifyOnEntry` read for the push | P-F02 |
| E-07 Invitation | Looked up by `tokenDigest` | Created by P-F03's `create_invitation` inside P-F02's create transaction |
| E-01, E-02 | Read: name, time zone, owner's membership (check 4), administrator role (S-10) | P-F01 |

### 11.2 Interfaces

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| Edge Function `invitation-status` (POST, anonymous; **only after PD-F04-1**) | `token` in the body | community name, guest name, **gate `{id, name, active}`**, validity with zone, state (ready, or the reason code of the first failing check), next window, remaining openings, `serverTime` | `INVALID_LINK`, `RATE_LIMITED`; `bad-request` (FD-04.17) | W-01 on load, on "Check again" and on re-check |
| Edge Function `gate-open` (POST, anonymous) | `token`, `requestId` (UUID), `gateId` (UUID) | `GRANTED` / `DENIED`, reason code, remaining openings, `openUntil` on a grant, `serverTime` | Any FR-21 code; `bad-request`; **503 `gate-open-unconfirmed`** | W-01. Later S-11 through a signed-in twin with `channel = APP` |
| DB `request_gate_open(token_digest, request_id, gate_id, channel, ip_digest)` / `get_invitation_status(token_digest, ip_digest)` | Called **only** by the Edge Functions (service role); `EXECUTE` revoked from `anon` and `authenticated` | As above | SQLSTATE 40001 / 40P01 (retried by the caller) | Edge Functions |
| DB `simulator_state()` (REST RPC, signed-in, security definer) | — (community from the caller) | gates `{id, name, isActive, simOpenUntil}`, last 10 events, `serverTime` | `simulator-not-allowed` | `GateSimulatorRepository` |
| Dart `GateSimulatorRepository.watchCommunity({communityId})` (new, `lib/features/gate_access/domain/`) | `communityId` | `Stream<GateSimulatorState>` | `simulator-not-allowed`, `simulator-unavailable` (sealed `AppFailure`s) | S-10 controller |

### 11.3 S-10 and the shared gate contracts

The shared `Gate` and `GateRepository` (architecture §3.3) are **not** changed (PD-F04-8). Adding `simOpenUntil` to `Gate` would change its equality and every user of it, which is a breaking change to a contract P-F06 depends on.

P-F04 adds its own optional interface instead, registered in the composition root (integration guide §4.1). It provides the three things S-10 needs: inactive gates, open-until times, and a live feed.

- **The interface:** `GateSimulatorRepository`, returning `GateSimulatorState` (`serverTime`, `gates` including inactive ones, `recentEvents` with at most 10 entries).
- **The implementation:** a backend adapter that polls `simulator_state()` every second while the screen is visible (FD-04.13).

### 11.4 Dependencies and zero cost

**Dependencies:**

- **Backend (Supabase Free, D-34 Confirmed):** the shared project setup and GitHub issue #23 are blocking.
- **P-F02:** stored state, validity, recurrence, the counter, `notifyOnEntry`, and the SQL window and status functions. Blocking.
- **P-F03:** server-side tokens (≥ 128-bit, stored as a digest) through `create_invitation`, and the link format with `#`. Blocking. Cross-PR note **done** in PR #18 (merged; P-F03 revision 3): the app contract has no `findByToken`, and in-app tokens exist only in demo builds (D-53).
- **P-F05:** the E-08 table with its two recording functions (#93) and its read side, the global push switch and the device tokens. The cross-PR notes for PR #18 are **done** in PR #18 (merged; P-F05 revision 3): no `AccessEventRepository.record()` app call, receipts keyed on (`invitationId`, `requestId`), G2 worded around stored receipts, and the summary criterion is now AC-06.8 (same 10-per-minute rule as AC-08.23).
- **P-F01:** gates, membership, the administrator role.
- **Shared infrastructure (Lior):** deployment, secrets, the router guard, CI.

**Zero cost (D-38).** Quotas are from the Supabase pricing pages as checked in Dec 2026 and are re-checked when the shared Supabase project is set up.

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| Supabase Free (D-34, **Confirmed** 15 Dec 2026): Postgres, REST, Edge Functions | Unlimited API requests; 500,000 Edge Function invocations a month; 5 GB egress a month | **Guest visits:** about 2–4 Edge Function calls each, so a few thousand a month at most.<br>**S-10 polling:** goes to the REST RPC, not an Edge Function. One request a second for each open screen is 3,600 an hour, about 2 KB each, so about 7 MB of egress for each hour the screen is open. Polling pauses when hidden. | No billing account; Firebase Blaze is excluded | The project pauses after about a week without activity (R-05): regular use and a day-before check (NFR-13). If egress is near the quota, the polling interval goes up to 2 s (still within AC-11.4 with tolerance). If Supabase is not viable: Cloudflare Workers Free + D1, **only if it can run the transaction of §8.3**. Never a paid plan |
| Guest page hosting: Firebase Hosting on Spark (D-35, **Proposed**, Q-15) | Spark, default `<project>.web.app` | A page under 1 MB (NFR-02), a few hundred loads a day. Limits re-checked at Q-15 | No billing account; no custom domain | Hosting stops until the quota resets. Alternatives: Cloudflare Pages, Netlify (free) |
| FCM, for the push (P-F05) | Free | Demo pushes only | No billing account | The push is skipped; the opening and history are unaffected (AC-07.18) |
| HMAC key and service role | Edge Function secrets, free | — | — | — |

---

## 12. Platforms and Device Capabilities

- **Guest page:** current mobile browsers. Chrome on Android (latest two major versions) is tested; Safari on iOS is a target without a test environment (D-36). The technology is a proposal (Q-14, D-35).
- **S-10:** a Flutter screen; Android only (D-36).
- **Network:** required. There is no offline opening (NFR-14).
- **Not used:** camera (the guest scans the QR with their own camera app), location (Q-13), notifications on the guest side, and browser storage (the token stays in the link, the request ID in memory).
- **No device permission is requested.** Screens from 320 px wide; S-10 works at 200% font size.

---

## 13. Non-Functional Requirements

| NFR | Requirement (Master PRD §13) | How it is checked |
|---|---|---|
| NFR-01 | Result on the page and S-10 OPEN in ≤ 2 s at the 95th percentile of 50 trials (Fast 4G, mid-range Android, warm page) | S4-05; device model recorded |
| NFR-02 | W-01 status in ≤ 3 s and ≤ 1 MB, on 10 of 10 cold loads | DevTools |
| NFR-04 | The server decides | AC-07.15, row-level rule tests |
| NFR-05 | Token rules; amended per PD-F04-1 | AC-08.12, AC-08.24 |
| NFR-06 | 10 per invitation per minute; 30 invalid per IP per 10 minutes | AC-08.5–AC-08.7 |
| NFR-07, NFR-11 | Atomic; each request ID processed at most once; fail closed | AC-07.5, AC-07.8, AC-07.13, AC-07.14, AC-08.4, AC-08.10 |
| NFR-09 | No resident details on guest pages | AC-08.13 |
| NFR-12 | Server clock | AC-07.11 |
| NFR-13 | Demo restore within 15 minutes | Restore drill |
| NFR-14 | 10-second timeout and idempotent retry | AC-07.2 |
| NFR-15, NFR-16, NFR-17 | WCAG 2.1 AA; ≤ 2 taps; every error says what to do; Hebrew RTL | Checklist, usability, review |
| NFR-18 | Every branch of Diagram 3 has a test | §13.2 |
| NFR-19 | Opening a link never opens a gate; previews show only "Porta invitation"; amended per PD-F04-1 | AC-08.11 |

**Who writes the tests:** the feature owner, with Claude Code. Lior reviews. **Review level: deep** for everything (`AGENTS.md` §9). Findings go to `REVIEW_LOG.md`.

**Test locations:**

- `test/features/gate_access/` for S-10 and its repository: reuse `fake_clock.dart` and `pump_app.dart`.
- `backend/tests/` for SQL and concurrency. The path is final once the shared Supabase project is set up.
- `web/guest/tests/` for the page E2E.

### 13.1 Backend test harness requirements (B-3)

The harness is built **before** the functions are trusted. Every part runs only in the local test database and is unreachable in production.

1. **Test clock.**
   - Every time check reads `porta_now()`, never `now()`. `now()` is the start of the transaction and cannot be controlled.
   - **Production migrations** define `porta_now()` as plain `clock_timestamp()`, with **no** branch and no setting lookup (review N-m14).
   - **Only the test setup** replaces `porta_now()` with a version that returns the instant in the setting `porta.test_now`.
   - A migration test asserts that the production body of `porta_now()` contains no setting lookup. That test, not revoked `EXECUTE`, is what keeps the test clock out of production.
2. **Fault hook.**
   - In test mode, the setting `porta.test_fault` names a step where the function raises an error. The steps are: `after_permission_lock`, `after_counter`, `before_receipt`, and `serialization:N`, which raises SQLSTATE 40001 on the first N attempts.
   - The Edge Function can be pointed at a stub push sender that fails on demand.
   - The `serialization:N` counter lives **outside** the transaction (a sequence, or a row written over a separate connection), so it survives the rollback of each failed attempt (review N-m4a).
   - Like the clock, the hooks exist only in the test setup's version of the functions; the production bodies have none, and the migration test checks that too (review N-m4d).
3. **Concurrency harness.**
   - N separate database connections (N = 2–8) wait on a **barrier**, then call at the same moment.
   - Each scenario runs **≥ 100 times**.
   - After every repeat it checks these **invariants:**
     - `usedOpenings ≤ maxOpenings`;
     - `usedOpenings` = the number of GRANTED receipts for the permission;
     - exactly one receipt per (`invitationId`, `requestId`);
     - `simOpenUntil` = the greatest t + 5 s of the grants;
     - no client sees a 40P01 or 40001 (the retries absorb them);
     - summary `attemptCount` = the number of `RATE_LIMITED` answers (from S3-04).
4. **Runner** (Supabase, D-34 Confirmed):
   - the **Supabase CLI local stack** (free, Docker), with **pgTAP** for the SQL scenarios;
   - a small Deno or Dart script for the concurrency harness and the Edge Function tests;
   - P-F02's shared vectors (`test/fixtures/permission_rule_vectors.json`) loaded into both.
   - **Edge Function time** (review N-m4b): the functions take t only from the database (`porta_now()`); they never read their own clock for a decision, so the test clock covers them.
   - **Ordering for AC-08.26** (review N-m4c): each action and each grant records `porta_now()` at commit in a test-only log table; the check is "no GRANTED receipt with t after the action's commit".
   - A CI job for it is a **High-tier change by Lior**. Until then the suite runs locally, and its report goes to `TEST_REPORTS.md`.

### 13.2 Scenario table (backend suite, G2)

**Fixture (local time, Asia/Jerusalem):**

- **P1:** one-time, Fri 4 Dec 2026 19:00–23:59, gate Main (active), limit 2, used 0, `notifyOnEntry` on.
- **P2:** recurring, Tuesdays 08:00–12:00, 1–29 Dec 2026, gate North, limit 40.
- **Main** is CLOSED. Each row starts from this fixture unless it says otherwise.

**Column notes:**

- **"Events"** lists the E-08 rows written.
- **"Counter"** is `usedOpenings` after the request.

| # | State | Now (t) | Request | Expected result | Reason | Counter | Events | AC |
|---|---|---|---|---|---|---|---|---|
| 1 | P1 | Fri 4 Dec 20:00 | P1 token, Main, new ID | GRANTED; Main OPEN until t+5 s | — | 1 | 1 receipt GRANTED | AC-07.1 |
| 2 | — | any | unknown token | DENIED | INVALID_LINK | — | none (IP bucket + 1) | AC-08.3 |
| 3 | 30 unknown tokens from this IP in the last 10 minutes | any | unknown token | DENIED | RATE_LIMITED | — | none (summary per PD-F04-4, +S3-04) | AC-08.7 |
| 4 | P1 cancelled | 20:00 | P1 | DENIED | CANCELLED | 0 | 1 receipt DENIED | AC-08.8 |
| 5 | P1 suspended | 20:00 | P1 | DENIED | SUSPENDED | 0 | 1 receipt | AC-08.18 |
| 6 | P1 owner REMOVED | 20:00 | P1 | DENIED | SUSPENDED | 0 | 1 receipt | AC-08.9 |
| 7 | P1 | 18:59:59.999 | P1 | DENIED | NOT_STARTED | 0 | 1 receipt | AC-08.15 |
| 8 | P1 | exactly 23:59:00.000 (`validUntil`) | P1 | GRANTED | — | 1 | 1 receipt | AC-08.20 |
| 9 | P1 | 23:59:00.001 | P1 | DENIED | EXPIRED | 0 | 1 receipt | AC-08.20 |
| 10 | P2 | Wed 9 Dec 09:00 | P2, North | DENIED | OUTSIDE_HOURS | 0 | 1 receipt | AC-08.16 |
| 11 | P2 | Tue 8 Dec 12:00:00 | P2 | DENIED | OUTSIDE_HOURS | 0 | 1 receipt | AC-08.16 |
| 12 | P2 | Tue 29 Dec 12:00:00 (end of last window) | P2 | DENIED | EXPIRED | 0 | 1 receipt | AC-08.20 |
| 13 | P2 | Tue 8 Dec 08:00:00 | P2 | GRANTED | — | 1 | 1 receipt | AC-07.1 |
| 14 | P1 | 20:00 | P1 token, gate North | DENIED | GATE_NOT_ALLOWED | 0 | 1 receipt | AC-07.4 |
| 15 | Main inactive | 20:00 | P1 | DENIED | GATE_INACTIVE | 0 | 1 receipt | AC-11.3 |
| 16 | P1 used 2 | 20:00 | P1 | DENIED | EXHAUSTED | 2 | 1 receipt | AC-08.2 |
| 17 | after row 1 | 20:00:03 | same ID, Main | stored GRANTED, same remaining | — | 1 | none new | AC-07.5 |
| 18 | after row 1 | 20:00:03 | same ID, North | DENIED | DUPLICATE_REQUEST | 1 | none new | AC-07.6 |
| 19 | 10 receipts for P1 in minute 20:00 | 20:00:40 | new ID | DENIED | RATE_LIMITED | unchanged | none (summary + 1, +S3-04) | AC-08.5 |
| 20 | as row 19, plus an earlier committed ID X | 20:00:41 | ID X | stored result | — | unchanged | none | AC-08.6 |
| 21 | as row 19 | 20:01:00 | new ID | processed normally | per state | per state | 1 receipt | AC-08.5 |
| 22 | P1 cancelled and expired | Sat 5 Dec 10:00 | P1 | DENIED | CANCELLED | 0 | 1 receipt | AC-08.22 |
| 23 | P1 suspended, used 2 | 20:00 | P1 | DENIED | SUSPENDED | 2 | 1 receipt | AC-08.22 |
| 24 | P1 expired, Main inactive | Sat 5 Dec 10:00 | P1 | DENIED | EXPIRED | 0 | 1 receipt | AC-08.22 |
| 25 | Main inactive, P1 used 2 | 20:00 | P1 | DENIED | GATE_INACTIVE | 2 | 1 receipt | AC-08.22 |
| 26 | over quota, P1 cancelled | 20:00:40 | new ID | DENIED | RATE_LIMITED | 0 | none | AC-08.22 |
| 27 | P1 used 1; 2 concurrent, ≥ 100 repeats | 20:00 | two new IDs | one GRANTED, one DENIED | EXHAUSTED | 2 | 2 receipts | AC-08.4 |
| 28 | P1; the same ID twice at once, ≥ 100 repeats | 20:00 | same ID, Main ×2 | both get the same answer | — | 1 | 1 receipt | AC-07.13 |
| 29 | P1 and P3 at Main, 2 concurrent grants, ≥ 100 repeats | t₁ < t₂ | one each | both GRANTED; `simOpenUntil` = t₂+5 s | — | +1 each | 1 receipt each | AC-07.7 |
| 30 | Main open until t+2 s | t | P1 | GRANTED; `simOpenUntil` = t+5 s | — | 1 | 1 receipt | AC-07.7 |
| 31 | fault `after_counter` | 20:00 | P1 | 503 unconfirmed | — | 0 | none; Edge Function log line | AC-07.8 |
| 32 | fault `serialization:3` | 20:00 | P1 | GRANTED after 3 retries | — | 1 | 1 receipt | AC-07.14 |
| 33 | fault `serialization:4` | 20:00 | P1 | 503 unconfirmed | — | 0 | none | AC-07.14 |
| 34 | grant racing a suspend / removal / gate deactivation, ≥ 100 repeats each | 20:00 | P1 | GRANTED before the action, or DENIED SUSPENDED / SUSPENDED / GATE_INACTIVE | — | ≤ 1 | 1 receipt | AC-08.26 |
| 35 | — | any | direct `/rpc` call with the anon key | refused | — | — | none | AC-07.15 |
| 36 | P1 | 20:00 | status lookup | ready, 2 left | — | 0 | none | FR-19 |
| 37 | — | any | token of 300 characters | DENIED (same as row 2) | INVALID_LINK | — | none (IP bucket + 1) | AC-08.24 |
| 38 | P1 | 20:00 | `requestId` = "abc" | 400 bad-request | — | 0 | none | AC-07.16 |
| 39 | +S3-04: 30 new IDs on P1 in one minute | 20:00 | ×30 | 10 processed, 20 DENIED | RATE_LIMITED ×20 | per state | 10 receipts, 1 summary (`attemptCount` 20) | AC-08.23 |
| 40 | +S3-04: denials across 20:00:59 / 20:01:00 | — | — | 2 summaries | — | — | 2 summary rows | AC-08.23 |
| 41 | +P-F05: row 1, then row 17 | — | — | 1 push, then none | — | — | — | AC-07.17, AC-07.18 |
| 42 | P1 (limit 4, used 1) and P3 (limit 2, used 1) at Main; 5 concurrent: 3 on P1, 2 on P3; ≥ 100 repeats | 20:00 | 5 new IDs | P1: 3 GRANTED; P3: 1 GRANTED, 1 DENIED | EXHAUSTED ×1 | P1 4, P3 2 | 5 receipts | AC-08.10 |
| 43 | P1 | 20:00 | body with `channel=APP` | GRANTED | — | 1 | 1 receipt, `channel` = WEB | AC-07.12 |
| 44 | +P-F05: a denial; a `RATE_LIMITED`; P1 with `notifyOnEntry` off; the global switch off; a push failure (fault hook) | 20:00 | P1 | as each row | — | per state | no push in the first four; the grant stays in the fifth | AC-07.18 |
| 45 | P1; a cancel racing a gate-open, ≥ 100 repeats | 20:00 | P1 | GRANTED before the cancel, or DENIED | CANCELLED | ≤ 1 | 1 receipt | P-F02 AC-04.4 |
| 46 | +S3-04: 20 concurrent requests over quota on P1 | 20:00:40 | 20 new IDs | 20 DENIED | RATE_LIMITED ×20 | unchanged | 1 summary, `attemptCount` 20 | AC-08.23 |
| 47 | unknown token with a spoofed `X-Forwarded-For` | any | unknown token | DENIED | INVALID_LINK | — | none; the bucket of the trusted IP + 1 | AC-08.27 |

The P-F02 window, DST and status vectors (P-F02 §13.2) run in the same suite through the same SQL functions.

---

## 14. Assumptions, Constraints, Dependencies and Risks

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Assumption | A-01 | Guests have a smartphone, a browser and mobile data | Out of scope otherwise |
| Assumption | A-04 | A simulated gate is acceptable | Q-16 |
| Assumption | A-08 | Holding the link means being authorised | Limits, cancel, notifications; a PIN is deferred (Q-13) |
| Constraint | D-38 | $0 | §11.4 |
| Constraint | D-45 | Held | No code before the dependencies and Lior's go-ahead |
| Constraint | Architecture §7 | Gate opening and tokens never run in the app | No local slice |
| Dependency | Supabase project (D-34 Confirmed), issue #23, P-F02, P-F03, P-F05 | §11.4 (the cross-PR notes for PR #18 are done) | Blocking; tracked in §15 |
| Risk | R-02 | A forwarded link is used by someone else | Limits, instant cancel, notifications |
| Risk | R-03 | Double counting or exceeding the limit | §8.3; AC-07.13, AC-07.14, AC-08.4, AC-08.10 |
| Risk | R-05 | Backend limits or pausing | Day-before check; polling budget (§11.4) |
| Risk | R-08 | A heavy guest page | HTML/JS (D-35, Proposed) |
| Risk | R-12 | Token guessing or probing | 128-bit tokens, digests, a generic W-02. **Accepted limitation:** the per-IP limit covers invalid links only, so it limits load, not guessing. That is acceptable because guessing a 128-bit token is infeasible (m-6) |
| Risk | R-15 | Components do not fit | §8.3 and §11; the cross-PR notes |
| Risk | **R-21** | M2 is at risk while P-F02–P-F05 are on hold | P-F04 is the last in the chain; its suite and harness are specified now, so implementation can start as soon as its dependencies exist |
| Risk | **R-18 / Q-19** | Three features per student | D-57 split; the third feature is for Lior and the team |
| Risk | *new* | The database functions are called directly, bypassing the Edge Function | `EXECUTE` revoked; AC-07.15 |
| Risk | *new* | A deadlock or lost receipt under concurrency | Global lock order; the unique-violation-as-replay rule; harness invariants |
| Risk | *new* | Messaging apps drop `#` | AC-07.19 |

**Errors and edge cases**

| Situation | Handling | Covered by |
|---|---|---|
| Offline or slow network | 10-second timeout, `guest.unconfirmed`, retry with the same ID | AC-07.2 |
| Double tap, or a concurrent identical request | One receipt, the same answer | AC-07.3, AC-07.13 |
| Conflicts or deadlocks | Up to 3 retries in the Edge Function, then 503 | AC-07.14 |
| Database fault | Rollback; 503; Edge Function log | AC-07.8 |
| Invalid, malformed or probing links | W-02, per-IP limit | AC-08.3, AC-08.7, AC-08.24 |
| Malformed fields | 400 `bad-request` | AC-07.16 |
| Crafted gate or reused ID | `GATE_NOT_ALLOWED` / `DUPLICATE_REQUEST` | AC-07.4, AC-07.6, AC-08.21 |
| Several failing checks | First in Diagram 3 order | AC-08.22 |
| DST, window ends | P-F02 SQL functions | P-F02 AC-02.10; rows 11–12 |
| Push failure | Logged; the opening stands | AC-07.18 |
| Simulator feed lost | "Stale", reconnect | AC-11.6 |

---

## 15. Milestones and Open Questions

### 15.1 Milestones (proposal for sprint planning)

| Sprint | Planned deliverable | Status |
|---|---|---|
| S2 (13–26 Dec) | This PRD approved; PD-F04-1 and PD-F04-4 decided by Lior; the Master edit raised as its own PR | Waiting for review |
| S3 (27 Dec–9 Jan), earliest | Harness, functions, Edge Functions, W-01/W-02, S-10, the §13.2 suite. **Only if** the shared Supabase project exists and P-F02's backend and P-F03's `create_invitation` exist. Summary rows and push with S3-04 and S3-05 | Blocked |
| S4 (10–23 Jan) | Performance (S4-05), security review (G6), usability (G4), W-01 RTL and accessibility (S4-03). Feature freeze 23 Jan | Planned |
| M2 (30 Jan 2027, proposed) | All P-F04 criteria pass | At risk (R-21) |

### 15.2 Open questions

| ID | Question | Owner · needed by |
|---|---|---|
| Q-09 | ~~Which free backend?~~ **Resolved 15 Dec 2026 by Lior:** Supabase Free, no payment method, no paid fallback (D-34 Confirmed) | Lior · resolved |
| Q-14, Q-15 | Guest page technology and hosting (D-35, Proposed) | Lior · overdue |
| Q-18 | ~~Record the split~~ **Resolved 15 Dec 2026 by Lior (D-57)** | Lior · resolved |
| Q-19 | The third feature per student (R-18) | Lior and the team |
| Q-16 | The lecturer confirms the simulated gate | Lior |
| OQ-F04-1 | Final English and Hebrew wording of the *proposed* texts in §8.2 | Daniel · UX review before W-01 ships |
| Q-4 (review) | PD-F04-1, PD-F04-4 and PD-F04-17 in one Master edit PR | Lior |

### 15.3 Proposed decisions

Each stays **Proposed** until Lior approves it **individually** and it is recorded in `DECISION_LOG.md` through a separate High PR. Merging this PRD confirms none of them.

| ID | Proposed decision | Why |
|---|---|---|
| PD-F04-1 | **The status lookup is a POST with the token in its body**, and it changes no state except the per-IP counter for unknown tokens. This **amends NFR-05** ("only in the body of the 'Open gate' request" → "only in POST bodies, never in a URL or a logged header"), and **NFR-19** (a second POST exists, and it never opens a gate). It amends **only these two NFRs**; AC-08.11 and AC-08.12 are new criteria of this PRD (review N-m1). The Master edit is its own PR | FR-19 needs the status before any tap. **Lior's decision** |
| PD-F04-2 | Status lookups of valid links do not count toward the invitation quota | NFR-06 limits open requests |
| PD-F04-3 | Fixed clock-minute windows; per-IP = the current and previous 9 minutes | Deterministic; matches the per-minute summaries |
| PD-F04-4 | **Per-IP summary key (FR-26). Lior chooses one:**<br>**(a)** a short-lived keyed `ipDigest` on summary rows only, amending E-08;<br>**(b)** *(recommended)* one unkeyed summary per minute for all rate-limited invalid-link attempts, amending the FR-26 wording;<br>**(c)** a counter only, with no summary row for invalid links, amending FR-26.<br>**In every option**, P-F05's `record_rate_limit_summary`, called by F04's SQL, writes the rows and P-F05 reads them | Master FR-26 wants a per-IP summary, but E-08 has no IP field. (b) keeps E-08 unchanged and stores no IP-derived data in history |
| PD-F04-5 | The Edge Function sets `channel`; client values are ignored | Cannot be faked |
| PD-F04-6 | Global lock order (§8.3) | No deadlock |
| PD-F04-7 | A neutral SUSPENDED text | Fits suspension and removal |
| PD-F04-8 | `GateSimulatorRepository` in P-F04; shared `Gate` and `GateRepository` unchanged | No breaking change |
| PD-F04-9 | *Replaced on 21 Dec 2026 by Lior's writer rule (CONTRACTS K6, #93): P-F05's recording functions write E-08, called inside F04's transaction.* Earlier text: F04's SQL writes all E-08 rows inside the transaction; P-F05 owns the read side; receipts keyed on (`invitationId`, `requestId`) | One writer; a Dart repository cannot join a database transaction |
| PD-F04-10 | The push is sent by the `gate-open` Edge Function after a GRANTED commit, once per receipt, with FCM credentials as server secrets; never on a replay or denial; a failure never undoes the opening | FR-20 "after the commit" |
| PD-F04-11 | S-10 shows the last 10 events of the administrator's own community through a dedicated RPC, without history browsing. **Showing the reason is a proposed addition to FR-25** | Consistent with P-F05, which has no administrator history |
| PD-F04-12 | The transaction specification of §8.3: READ COMMITTED with explicit locks, receipt after the serialising lock, unique-violation as replay, retries in the Edge Function (40001, 40P01; up to 3), 503 `gate-open-unconfirmed`, `simOpenUntil = greatest(…)` | Makes AC-07.2 and AC-07.5 hold under concurrency |
| PD-F04-13 | `EXECUTE` revoked from `anon` and `authenticated`; only the Edge Functions call the functions; the IP from the platform's trusted header; the HMAC key as a server secret | Server-only inputs cannot be forged |
| PD-F04-14 | Test clock and fault hook, active only in the local test database (§13.1) | Deterministic critical-logic tests (`AGENTS.md` §9) |
| PD-F04-15 | W-01 localisation: message keys, Hebrew by default, English for non-Hebrew browsers; `ddd dd/MM HH:mm` | NFR-17; testable by key |
| PD-F04-16 | Rate-limit counting rules (FD-04.10): receipts count; denials and replays do not; the per-IP limit covers invalid tokens only | Deterministic boundaries |
| PD-F04-17 | **An `INVALID_LINK` under the per-IP limit writes no E-08 event** (FD-04.09); only the per-IP counter moves. This **narrows FR-26** ("records every gate-open request") and goes into the same Master edit as PD-F04-1 and PD-F04-4. P-F05's G2 is reworded to "every request that reaches the receipt lookup" in P-F05's PRD (review N-2) | An unknown token belongs to no host, so an event would have no owner and would grow without bound. **Lior's decision** |
