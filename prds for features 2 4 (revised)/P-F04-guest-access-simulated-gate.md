# P-F04 — Guest access and simulated gate

> Feature PRD with the Master PRD's 15 section headings (D-41, `FEATURE_PRD_TEMPLATE.md`). It cites Master PRD v2.2 (`docs/prd/`) by ID instead of copying it. If this document and the Master PRD disagree, the Master PRD wins until a decision changes both; the one known conflict (NFR-05 against FR-19) is raised as PD-F04-1.
>
> **Revision 2 (15 Dec 2026)** replaces revision 1 (a PDF). It answers the requirements review of this PR, which compared it with `main` at `a499dca`. The PR description maps every review item to the section that answers it. Proposed decisions are in §15.3. None of them is Confirmed until Lior merges this PR.

| Field | Value |
|---|---|
| Feature ID | P-F04 |
| Feature title | Guest access and simulated gate |
| Old feature IDs covered | F-09 and the gate simulation (Master PRD §7.1, §7.6) |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `DRAFT`, revision 2. **Held under D-45**, and **blocked** until four things exist: a chosen backend (Q-09), P-F02's permission state and counter on that backend, P-F03's server-generated tokens, and P-F05's event recording (§7, §14). No implementation work starts before then. This PRD can still be reviewed and approved now |
| Approval | Written by the feature owner, reviewed by at least one other contributor, and merged by Lior (SPRINT_PLAN §2; `AGENTS.md` §4.1 rule 4) |
| Feature owner | **Daniel Benfusi (A)**, as agreed within the team. **Not recorded yet: Q-18 is still open.** Until Lior records the outcome, D-39 applies, and P-F04 belongs to Daniel and Avishag together |
| GitHub Issues | None yet |
| Last updated | 2026-12-15 |

---

## 1. Project Details and Team Members

P-F04 — Guest access and simulated gate. Old feature IDs covered: F-09 and the gate simulation (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Daniel Benfusi (A), pending Q-18 | Builds the feature end to end (D-39):<br>• the gate-open database function (Master Diagram 3)<br>• the guest status and open endpoints<br>• the guest pages W-01 and W-02<br>• the simulator screen S-10 and its `GateSimulatorRepository`<br>• rate limits<br>• the Diagram 3 test suite<br>• the performance measurements<br>Keeps this PRD current | Claude Code |
| Contributing developer | None assigned (Q-18) | Recorded here if the Q-18 outcome gives Avishag Yonatan (B) a part | — |
| Reviewer and merger | Lior Karayev (C) | Reviews and merges every PR of this feature at any tier (`AGENTS.md` §4.1 rule 4). Owns shared infrastructure, so **deploying** the guest page and backend setup are dependencies on him (`CONTRIBUTORS.md`). He builds no P-F04 code (D-39; D-54 is superseded) | — |

Revision 1 gave Lior the guest page, the simulator and integration work under the old layer split (D-24). That conflicts with D-39 and is removed. The Sprint 1 rows S1-11 and S1-12 (owner C) belong to the superseded plan; from Sprint 2 the tasks are "A + B" (SPRINT_PLAN S2-08, S2-09, S4-05).

---

## 2. Product Summary and Vision

P-F04 is the guest's whole experience. A guest opens the invitation link in any mobile browser, with no install and no registration (W-01). The page shows:

- whether the access is valid right now, or when it next will be;
- the remaining openings;
- one "Open gate" button.

The server validates every request in **one atomic transaction** (Master Diagram 3) and opens a **simulated** gate for 5 seconds, which the administrator watches live (S-10). Real gate hardware is out of scope (D-02).

---

## 3. Problem and Need

Master PRD §3: guests wait at the gate or phone the resident, residents must be available at the moment of arrival, and existing gate apps make the guest install the app and register (Master §5). The need is entry without anyone else present, that works on any phone, and enforces the resident's limits every time. No user research has been done yet; G4 is measured in the Sprint 4 usability test.

---

## 4. Target Audience and User Types

From the Master PRD §4 role table.

| User type | May | May not |
|---|---|---|
| Guest (anonymous, holds a link) | Open W-01; see the gate, the validity and the remaining openings; request an opening within the permission's rules | See the resident's name, phone or address (NFR-09). Change the permission. Get more openings than the limit by forwarding the link |
| Registered guest | The same, and in the app through S-11 when deep links exist (FR-22, Could, P-F03) | Gain any extra right from having an account |
| Community administrator | Open S-10 for their own community's gates | Open a gate from S-10. See another community. Read tokens (NFR-05) |
| Resident (owner) | Indirectly: receives the result in Activity or as a notification (P-F05) | Open a gate for themselves through Porta (Master §7.4). Open S-10 |
| System | Run Diagram 3; write the receipt, counter, `simOpenUntil` and event in one transaction | Grant on uncertainty (NFR-11) |

---

## 5. Existing Solutions and Differentiation

Master PRD §5: the vendor app requires the guest to be an app user; dial-to-open and shared codes cannot enforce a schedule or a count. Porta needs one link, works in any browser, and the server checks every request against time, days and hours, and the counter.

---

## 6. Goals and Success Metrics

| Goal | Success metric for P-F04 |
|---|---|
| G1 | 100% of the P-F04 criteria in §9 pass in the acceptance run |
| G2 | Gate-validation suite of at least 25 scenarios covering every branch of Master Diagram 3, plus concurrency and double-tap cases: 100% correct result and reason, **0 incorrect grants** |
| G4 | ≤ 2 taps from opening the link to a grant; ≥ 90% of first-time participants succeed without help (n ≥ 5, Sprint 4) |
| G5 | 95th percentile of 50 trials under the NFR-01 conditions: result on the page ≤ 2 s; S-10 shows OPEN ≤ 2 s |
| G6 | 0 open critical or high findings for tokens, rate limits, the transaction and the guest page |

---

## 7. Product Scope and Prioritization

Milestone: **M2 (30 Jan 2027, proposed)**. There is **no sprint slice now**. Gate opening, counters, rate limits and tokens may never run in the app ("Not in Sprint 01 … Never in the app", architecture §7), so P-F04 has no local stand-in the way P-F01 and P-F02 do. It starts when its dependencies exist. The sprints below are the earliest possible ones, for sprint planning.

| Item | Priority | Sprint slice or later (sprint) |
|---|---|---|
| Decision on how the status lookup gets the token (PD-F04-1, NFR-05 against FR-19) | Must | S2: decision only, no code |
| Gate-open database function: checks 1–9, receipts and replay, up to 3 conflict retries, fail closed (FR-20) | Must | Later: earliest S3, after Q-09, P-F02's backend adapter and P-F03's tokens |
| Guest status and open endpoints (§11.2) | Must | Later: with the function |
| Rate limits that deny with `RATE_LIMITED` (NFR-06) | Must | Later: with the function |
| **Rate-limit summary records** (FR-26) | Must | **S3-04 (P-F05)**, as SPRINT_PLAN S2-09 and S3-04 say. Until then, `RATE_LIMITED` denials are not logged, and their summary cases join the suite at S3-04 |
| W-01 all states and W-02 (FR-19, FR-21) | Must | Later: after Q-14/Q-15 (D-35) and the endpoints |
| S-10 simulator and `GateSimulatorRepository` (FR-24, FR-25; §11.3) | Must | Later: with the function |
| Performance NFR-01 and NFR-02 (G5) | Must | S4 (S4-05) |
| In-app invitation S-11 (FR-22) | Could | P-F03, not this feature |

**Out of scope:**

- Real gate hardware.
- Offline opening (NFR-14).
- Proximity checks, a PIN or a phone check against forwarded links (Q-13).
- Opening a gate from S-10.
- An administrator community log (retired S-09).
- Residents' own entry.

---

## 8. Functional Requirements

| FR | Summary (full text: Master PRD §8.4) | Priority |
|---|---|---|
| FR-19 | A valid link in a mobile browser, without registering, shows the community, gate, validity, valid now or the next window, the remaining openings, and "Open gate". Never the resident's phone or address | Must |
| FR-20 | The server validates with Diagram 3. A grant commits the receipt, counter + 1, gate open-until and event in one transaction. Notifications only after the commit. The page shows the result and the remaining openings | Must |
| FR-21 | Every denial has a plain-language reason with guidance. The 11 reason codes. An invalid link reveals nothing. The `RATE_LIMITED` text | Must |
| FR-24 | Gate OPEN while now is before `simOpenUntil`. A grant sets it to grant time + 5 s, so a new grant restarts the 5 seconds | Must |
| FR-25 | The administrator's S-10 shows each gate's live state and the last events (time, guest name, result) without a manual refresh | Must |

The order of checks 1–9, the receipt and quota order, and the retry rules are exactly those of **Master Diagram 3** and its notes. They are not repeated here.

### 8.1 Rules that make the requirements precise

| ID | Rule | Source |
|---|---|---|
| FD-04.01 | **Token on the page.**<br>• The token travels in the URL fragment (`#…`).<br>• The page reads it from the fragment and sends it only in **POST request bodies**, never in a URL, a query string or a logged header.<br>• `Referrer-Policy: no-referrer`.<br>• NFR-05 says the token goes "only in the body of the 'Open gate' request", but FR-19 needs the status before any tap. **Resolved only by PD-F04-1**, which is a recorded decision and needs a Master amendment. Until then, the status lookup is not built. | NFR-05, FR-19, PD-F04-1 |
| FD-04.02 | **Loading the page changes nothing.**<br>• The page itself is static files.<br>• The status lookup is read-only: no receipt, no counter change, no gate change.<br>• Only `request_gate_open` can open a gate.<br>• Crawlers do not run the page's script, so link previews see only the static page, titled "Porta invitation". | NFR-19 |
| FD-04.03 | **One rule routine.** Checks 2–9 are one server routine. The status lookup calls it read-only; `request_gate_open` calls it inside the transaction. So the page's status and a request's result can never disagree. Times use the server clock. The page shows the zone with every time | FR-19, NFR-12 |
| FD-04.04 | **Request IDs and button.**<br>• Each new tap creates a new random request ID.<br>• A retry after "couldn't confirm" reuses the same ID and gate.<br>• On tap: "Opening…", disabled at once.<br>• After a grant: disabled through a 5-second countdown, computed from the server's `openUntil` and server time, not the device clock. Then the page asks for the status again and shows the ready state, or the exhausted or expired state. | AC-07.2, AC-07.3, W-01 |
| FD-04.05 | **Timeout.** No answer within 10 s gives "We couldn't confirm the gate opened. Check the gate and tap to try again." with a retry. The page never shows success without a server answer | AC-07.2, NFR-11, NFR-14 |
| FD-04.06 | **Transaction and lock order** (PD-F04-6).<br>• `request_gate_open` is one transaction.<br>• Every transaction that locks more than one of these rows locks them in one global order: **invitation → permission → owner's user row → gate**.<br>• It takes shared locks on the invitation and the user row. It takes update locks on the permission (counter) and the gate (`simOpenUntil`). In Postgres these are `FOR NO KEY UPDATE`, because no key changes, so a concurrent permission insert, which takes a key-share lock on the gate through its foreign key, is not blocked.<br>• P-F02 lifecycle actions lock only the permission row, removal (P-F01) only the user row, and gate deactivation (setup script) only the gate row. No cycle is possible.<br>• Serialization conflicts are retried up to 3 times, with every check run again. Any other error denies and logs (fail closed). | FR-20, Diagram 3 notes, NFR-11 |
| FD-04.07 | **Receipts.** A receipt is unique on (invitationId, requestId) and stores the gate, result, reason and remaining openings. A replay for the same gate returns the stored result; for another gate it is `DUPLICATE_REQUEST`, with no receipt added and nothing counted | E-08, Diagram 3 |
| FD-04.08 | **Rate limits** (PD-F04-3).<br>• **Fixed clock-minute windows:** at most 10 open requests per invitation in one clock minute, counted after the receipt lookup.<br>• **Per-IP limit:** at most 30 invalid-link lookups per client IP over the last 10 clock minutes, counted only when check 1 fails.<br>• Per-IP counting uses a server-only counter keyed by a keyed digest of the IP, kept for 10 minutes. No raw IP is stored, and E-08 summaries carry no IP (PD-F04-4).<br>• **Status lookups:** those of valid links do **not** count toward the open quota. Those of invalid links count toward the per-IP limit (AC-08.3; PD-F04-2). | NFR-06, FR-26, AC-08.3 |
| FD-04.09 | **Gate state.** E-03 `simOpenUntil` is a nullable timestamp on the backend gate row. OPEN when server time < `simOpenUntil`, otherwise CLOSED; INACTIVE when `isActive` is false. A grant sets it to commit time + 5 s | FR-24, E-03 |
| FD-04.10 | **Simulator.**<br>• Administrator only, own community only.<br>• One tile per gate (OPEN with the seconds left, CLOSED or INACTIVE), and the last 10 events with time, gate, guest name, result and reason, as in Master Diagram 6b.<br>• Updated without a manual refresh: a grant shows within 2 s.<br>• Polling every second is the baseline, because it works on any backend. A realtime feed may replace it if Q-09 offers one at $0.<br>• No control opens a gate. | FR-25, AC-11.4, NFR-01 |
| FD-04.11 | **Channel** (PD-F04-5). The **server** sets `channel`: `WEB` for the anonymous guest endpoint, `APP` for the signed-in in-app path (S-11). Any channel value sent by a client is ignored | E-08 |
| FD-04.12 | **After the commit.** Only a committed grant triggers the resident's notification (P-F05). The event is written inside the transaction | FR-20, FR-29 |
| FD-04.13 | **Waiting for the window.** For `NOT_STARTED` and `OUTSIDE_HOURS`, the page offers "Check again" and checks again by itself when the next window opens, if it is still open | AC-08.1 |
| FD-04.14 | **Privacy.**<br>• W-01 shows the community name and the guest name (Master Diagram 6a), never the resident's details.<br>• W-02 is identical for every unknown link.<br>• No third-party scripts; a strict content-security policy.<br>• Tokens never appear in logs or analytics. | NFR-05, NFR-09, FR-21 |

### 8.2 Reason codes and guest messages

"Recoverable" and "final" are the groups of W-01 (Master §10). The texts marked "proposed" have no Master wording yet; they go to the UX review and the Hebrew translation (OQ-F04-1). The final UI is Hebrew (NFR-17).

| Code | Kind | Message | Page actions |
|---|---|---|---|
| `NOT_STARTED` | Recoverable | "Your access starts on [date, time]" (AC-08.1) | Open disabled · Check again · automatic re-check |
| `OUTSIDE_HOURS` | Recoverable | "Your access is on [days] [hours]. Next: [day date time]" (AC-02.2 pattern) | Open disabled · Check again · automatic re-check |
| `SUSPENDED` | Recoverable | Proposed: **"This invitation isn't active right now. Please contact your host."** It fits both causes, a suspension by the host and an owner whose membership was removed (check 4), and does not say which | Open disabled · Check again |
| `GATE_INACTIVE` | Recoverable | "Temporarily unavailable" on the button (AC-07.4) | Open disabled · Check again |
| `RATE_LIMITED` | Recoverable | "Too many attempts. Please wait a minute and try again." (FR-21) | Check again |
| `CANCELLED` | Final | "This invitation was cancelled by your host" (AC-04.1) | None |
| `EXPIRED` | Final | Proposed: "This invitation has ended. Contact your host if you need a new one." | None |
| `EXHAUSTED` | Final | "No openings left. Contact your host." (AC-08.2) | None |
| `INVALID_LINK` | W-02 | "This invitation link isn't valid. Ask your host for a new one." (Master Diagram 6a) | None |
| `GATE_NOT_ALLOWED`, `DUPLICATE_REQUEST` | Only for requests the page did not send | Proposed: the page reloads the status and shows "Please try again." The next tap uses a new request ID | As the reloaded status |
| — (outcome unknown) | Unconfirmed | AC-07.2 text | Retry with the same request ID |

---

## 9. User Stories and Use Scenarios

Types: **H** · **E** · **X**. Master criteria are summarised (full text: Master PRD §9.2, §9.3). New criteria are numbered under their story and marked *new*. Layers:

- **backend:** tests of the database function and endpoints.
- **E2E (browser):** the page, the backend and the simulator together, in Chrome on Android or headless Chrome.
- **widget:** S-10.
- **manual.**

**US-07** — As a guest, I want to open the gate from the link I received, without installing anything, so that I can get in quickly.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-07.1 | H | 2 openings left → "Open gate · Main" → within 2 s "Gate opening", S-10 shows Main OPEN for 5 s, "1 opening left", a Granted event | E2E (browser) + manual timing (NFR-01) |
| AC-07.2 | E | No answer within 10 s → the "couldn't confirm" message. The counter changes only on a grant. A retry with the same request ID returns the original result and never counts twice | backend + E2E (network cut) |
| AC-07.3 | X | Several taps within 3 s → one request processed, at most one counted. "Opening…" disabled, then disabled with a countdown for 5 s | E2E (browser) + backend |
| AC-07.4 | X | Exactly one "Open gate · Main". If Main is inactive: disabled, "Temporarily unavailable". A crafted request for another gate → `GATE_NOT_ALLOWED`, nothing counted | E2E + backend |
| AC-07.5 *new* | X | A grant whose response was lost after the commit is retried with the same request ID → stored GRANTED with the same remaining count; counter and events unchanged | backend |
| AC-07.6 *new* | E | A committed request ID sent again for another gate → `DUPLICATE_REQUEST`, no receipt added, nothing counted | backend |
| AC-07.7 *new* | X | Main OPEN with 2 s left, and another permission is granted at Main → `simOpenUntil` = the new grant time + 5 s | backend |
| AC-07.8 *new* | E | The database fails inside the transaction (fault injection) → nothing granted or counted, the failure logged where storage is available, and the page shows "couldn't confirm" | backend + E2E |
| AC-07.9 *new* | X | 1 opening left → granted → after the countdown, "No openings left. Contact your host." and no button | E2E (browser) |
| AC-07.10 *new* | X | A one-time end that falls during the countdown → afterwards the expired state, not the button | E2E (browser) |
| AC-07.11 *new* | X | The guest's phone clock is one hour off → the validity and the countdown follow server time | E2E (browser) |
| AC-07.12 *new* | E | A guest request carries `channel=APP` on the anonymous endpoint → stored as `WEB` | backend |

**US-08** — As a guest, I want a clear explanation when I can't get in, so that I know what to do next.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-08.1 | E | Start in the future → "Your access starts on [date, time]", Open disabled, "Check again"; the page refreshes itself when the window opens | E2E (browser) |
| AC-08.2 | E | Used = limit → "No openings left. Contact your host."; requests denied with `EXHAUSTED` | backend + E2E |
| AC-08.3 | E | A made-up link → generic "This invitation link isn't valid", no details; counted toward rate limiting | backend + E2E |
| AC-08.4 | X | 1 opening left, two devices at the same moment → exactly one grant, the other `EXHAUSTED`, used = limit | backend (concurrency) |
| AC-08.5 *new* | E | 11 open requests with new IDs on one invitation inside one clock minute → the 11th gets `RATE_LIMITED`, no receipt. In the next clock minute a request is processed. *(Its summary record is tested from S3-04.)* | backend |
| AC-08.6 *new* | X | An invitation over its quota, and a request whose receipt already exists is retried → the stored result, not `RATE_LIMITED` | backend |
| AC-08.7 *new* | E | 31 made-up links from one IP within the last 10 clock minutes → the 31st gets `RATE_LIMITED`. A valid link from the same IP in that time still works | backend |
| AC-08.8 *new* | E | A cancelled permission's link → the cancelled state (check 2), not W-02 | backend + E2E |
| AC-08.9 *new* | E | The owner's membership is REMOVED → `SUSPENDED`, with the neutral SUSPENDED text of §8.2 | backend + E2E |
| AC-08.10 *new* | X | Two permissions at the same gate, 3 openings left on one and 1 on the other, with five concurrent requests → exactly the allowed grants, no deadlock, every result correct | backend (concurrency) |
| AC-08.11 *new* | E | A link pasted into two messaging apps → each preview shows only "Porta invitation"; no event, receipt or counter change | manual (NFR-19) |
| AC-08.12 *new* | E | The token never appears in a URL path or query, a Referer header, hosting logs or analytics | E2E (request capture) + log inspection |
| AC-08.13 *new* | E | W-01 and every response contain no resident name, phone or address; W-02 contains no community, gate or person | E2E + review |
| AC-08.14 *new* | X | W-01 open on a `NOT_STARTED` permission one minute before its start → the ready state when the start passes, with no tap | E2E (browser) |

**US-11** — As an administrator, I want to watch the community's gates in a simulator, so that the demo reflects real gate behaviour.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-11.3 | E | Gate "North" inactive → its button is unavailable; requests are denied with `GATE_INACTIVE` | backend + E2E |
| AC-11.4 | H | S-10 open, a grant occurs → the tile is OPEN within 2 s and CLOSED after 5 s, without a refresh | widget (fake feed) + E2E |
| AC-11.5 *new* | E | A resident who is not an administrator opens S-10 or calls its data directly → refused. An administrator sees only their own community's gates | widget + backend |
| AC-11.6 *new* | X | The simulator's updates stop (network lost) → the live indicator shows they have stopped, the tiles are not shown as current, and it reconnects by itself | widget |

**Use scenarios.**

- **A:** the guest opens the link → ready → tap → success with the countdown → 1 left.
- **B:** a recurring permission outside its hours → reason + next window → "Check again" when the window opens.
- **C:** the administrator demos S-10 while two guests open the gate.

---

## 10. Screens and User Experience

Screens (Master PRD §10): **W-01** Guest invitation page, **W-02** Invalid link page, **S-10** Gate simulator. Wireframes: Master Diagrams 6a and 6b; they are not redrawn. The changes from them are:

- the token sits after `#` in the link;
- the SUSPENDED text (§8.2);
- S-10 shows the reason of a denial, and a live indicator.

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
  Opening --> Unconfirmed: no answer in 10 s or error
  Unconfirmed --> Opening: retry (same request ID)
  Success --> Ready: after 5 s, openings left and window open
  Success --> Final: after 5 s, exhausted or expired
  Recoverable --> Loading: Check again, or the window opens
```

| Screen | State | What the user sees | Source |
|---|---|---|---|
| W-01 | Loading | Porta name and progress, until the status arrives (≤ 3 s, Fast 4G, cold cache) | NFR-02 |
| W-01 | Ready | Greeting, validity with the time zone, "Valid now", remaining openings, one large "Open gate · [gate]", the hint "Tap only when you are at the gate" | FR-19, Diagram 6a |
| W-01 | Opening / Success / Unconfirmed | As in FD-04.04 and FD-04.05 | AC-07.1–AC-07.3 |
| W-01 | Recoverable / Final | §8.2 | W-01, FR-21 |
| W-02 | Invalid link | One generic sentence | AC-08.3 |
| S-10 | Live / connection lost | Tiles and events / stopped indicator, then reconnects | FR-25, AC-11.6 |

**RTL and accessibility** (NFR-15, NFR-17):

- Hebrew right-to-left layout.
- URLs, times and counts are isolated left-to-right units.
- Touch targets ≥ 48×48 dp; contrast ≥ 4.5:1, outdoors too.
- Status is never shown by colour alone.
- W-01 announces each state change once through a live region; the per-second countdown is not announced.
- W-01 meets WCAG 2.1 AA.

---

## 11. Data and External Interfaces

### 11.1 Entities

| Entity | Use in P-F04 | Notes |
|---|---|---|
| E-03 Gate | Read. `simOpenUntil` written on a grant | **`simOpenUntil` is a nullable timestamp column on the backend gate row** (it is already in Master E-03). The shared Dart `Gate` class (architecture §3.3) is **not** changed (§11.3) |
| E-08 AccessEvent | Written (receipts; summaries from S3-04) | Shared with P-F05. Append-only. `channel` set by the server (FD-04.11). No IP field |
| E-04 Permission, E-06 RecurrenceRule | Read; `usedOpenings` + 1 on a grant | Defined by P-F02 |
| E-07 Invitation | Looked up by `tokenDigest` | Generated by P-F03 on the server (NFR-05) |
| E-01 Community, E-02 User | Read: name and time zone; the owner's membership (check 4); administrator role (S-10) | P-F01 |

### 11.2 Interfaces

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| `get_invitation_status` (HTTP POST, anonymous; **only after PD-F04-1**) | `token` in the body | community name, guest name, gate {name, active}, validity with zone, state (ready, or the first failing check's reason code), next window, remaining openings, server time | `INVALID_LINK` (generic), `RATE_LIMITED` | W-01 on load and on "Check again" |
| `request_gate_open` (HTTP POST, anonymous → the transactional database function) | `token`, `requestId`, `gateId` in the body | `GRANTED` / `DENIED`, reason code, remaining openings, `openUntil` on a grant, server time; a replay returns the stored result | Any FR-21 code. Error or timeout → denied (fail closed) | W-01; later S-11 through the signed-in path (`APP`) |
| `GateSimulatorRepository.watchCommunity` (Dart, new, §11.3) | `communityId` | stream of `GateSimulatorState` | `simulator-not-allowed`, `simulator-unavailable` | S-10 controller |

The endpoint names are a proposal; the transport follows Q-09 (for Supabase, an Edge Function in front of a `request_gate_open` database function, D-34, Proposed). The guest page is an HTML/JS page if D-35 is confirmed (Q-14, Q-15).

### 11.3 What S-10 needs from the app's gate contracts

The shared `GateRepository` (architecture §3.3) has only `listActiveGates`, and its `Gate` class has no `simOpenUntil`. P-F06 depends on both. **P-F04 does not change them.** Adding a field to `Gate` would change its equality and every user of it; that is a breaking change to a shared contract (High tier, D-42). Instead, P-F04 adds its own read interface in `lib/features/gate_access/domain/`, added to the composition root as an optional dependency (integration guide §4.1):

- `GateSimulatorRepository.watchCommunity({required String communityId})` → `Stream<GateSimulatorState>`.
- `GateSimulatorState`: `serverTime`; `gates` (each with `id`, `name`, `isActive`, `simOpenUntil`), including **inactive** gates; `recentEvents` (the last 10: time, gate name, guest name, result, reason).
- **Errors:** `simulator-not-allowed` for a non-administrator; `simulator-unavailable` when the data cannot be read. Both are sealed `AppFailure` subclasses (architecture §4).
- **Implementation:** a backend adapter that polls every second (FD-04.10), or uses a realtime feed if Q-09 provides one at $0.

If the team prefers extending `GateRepository` instead, that is one contract PR that changes architecture §3.3 and tags Lior (integration guide §4.3).

### 11.4 Dependencies

- **Backend (Q-09):** the transaction, row locks, endpoints and the simulator feed. Blocking.
- **P-F02:** the permission's stored state, validity, recurrence and counter, on the backend. Blocking.
- **P-F03:** server-generated tokens (≥ 128-bit, stored as a digest) and the link format with `#`. Blocking.
- **P-F05:** event recording; rate-limit summaries in S3-04; the notification after the commit.
- **P-F01:** gates and their active flag, membership (check 4), the administrator role.
- **Shared infrastructure (Lior):** deploying the guest page and the backend, and the seed script.

**Zero cost (D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| Backend: Supabase Free (D-34, **Proposed**, Q-09) | Free plan: Postgres, database functions, Edge Functions | A few hundred requests per demo day, far below the free limits. Re-checked in the console when Q-09 is decided | No billing account is attached; Firebase Blaze is excluded | Pausing after about a week without activity (R-05): regular use, a day-before demo check (NFR-13). If not viable: Cloudflare Workers Free + D1, **only if it can do the atomic update**, or a scope decision. Never a paid plan |
| Guest page hosting: Firebase Hosting on Spark (D-35, **Proposed**, Q-15) | Spark plan, default `<project>.web.app` domain | A page of well under 1 MB (NFR-02) served a few hundred times a day. The free limits are re-checked when Q-15 is decided | Spark has no billing account; there is no custom domain | Hosting stops serving until the quota resets; the demo uses the seed restore and the day-before check. Alternatives: Cloudflare Pages, Netlify (free). Never a paid plan |
| Realtime feed for S-10 (optional) | Only if included free in the Q-09 backend | — | As the backend | Polling every second, the baseline (FD-04.10) |

---

## 12. Platforms and Device Capabilities

- **Guest page:** current mobile browsers. Chrome on Android (latest two major versions) is tested; Safari on iOS is a target without a test environment (D-36). The technology is a proposal (Q-14, D-35: HTML/JS, not Flutter Web, because of NFR-02).
- **S-10:** a Flutter screen. Android is the only verified platform (D-36).
- **Network:** required. Every decision is the server's. There is no offline opening (NFR-14). Without a connection the page shows the 10-second timeout message and a retry.
- **Not used:**
  - Camera: the guest may scan the QR code with their own camera app (P-F03).
  - Location (Q-13).
  - Notifications: the resident's notification is P-F05.
  - Browser storage: the token stays in the link, and the request ID is kept in memory.
- **No device permission is requested.** Screens from 320 px wide; S-10 works at 200% font size.

---

## 13. Non-Functional Requirements

| NFR | Requirement (Master PRD §13) | How it is checked |
|---|---|---|
| NFR-01 | Result on the page and S-10 OPEN, each ≤ 2 s at the 95th percentile of 50 trials (Fast 4G, mid-range Android, warm page) | S4-05 measurement |
| NFR-02 | W-01 status ≤ 3 s and ≤ 1 MB compressed, on 10 of 10 cold loads | DevTools throttling |
| NFR-04 | Server decides; no client writes to counters, invitations or events | Rule tests, manual attempts |
| NFR-05 | ≥ 128-bit tokens, digest lookup, token in the fragment, `no-referrer`, never logged | AC-08.12, code review |
| NFR-06 | 10 open requests per invitation per minute; 30 invalid lookups per IP per 10 minutes | AC-08.5–AC-08.7, scripted burst |
| NFR-07, NFR-11 | Atomic counter; each request ID processed at most once; fail closed | AC-07.5, AC-07.8, AC-08.4, AC-08.10 |
| NFR-09 | No resident details on guest pages | AC-08.13 |
| NFR-12 | Server clock for every decision | AC-07.11 |
| NFR-13 | Demo environment restorable within 15 minutes | Restore drill |
| NFR-14 | 10-second timeout and idempotent retry; no offline opening | AC-07.2 |
| NFR-15, NFR-16, NFR-17 | WCAG 2.1 AA on the page; ≤ 2 taps; every error says what to do; Hebrew RTL | Checklist, usability test, visual review |
| NFR-18 | Every branch of Diagram 3 has an automated test, recorded in the repository | Test report (G2) |
| NFR-19 | Opening a link never opens a gate; previews show only "Porta invitation" | AC-08.11 |

**Testing requirements**

- **Who writes them:** the feature owner (Daniel), with Claude Code. Lior reviews.
- **Backend tests:** the **gate-validation suite of at least 25 scenarios**.
  - Every branch of Master Diagram 3.
  - The Master criteria and AC-07.5–AC-07.12 and AC-08.5–AC-08.10.
  - The P-F02 rules: windows, DST and status, from the P-F02 PRD.
  - Rate-limit **summary** cases join at S3-04.
- **Negative cases:** invalid, expired, suspended, removed owner, cancelled, exhausted, inactive gate, wrong gate, duplicate request ID, rate-limited, concurrent last opening, concurrent grants at one gate, and a fault in the middle of the transaction.
- **E2E (browser):** the central scenario, the network cut, the double tap and the countdown.
- **Widget tests:** S-10 with a fake `GateSimulatorRepository`.
- **Manual:** link previews; the NFR-01 and NFR-02 measurements.
- **Review level:** **deep** for everything in this feature: tokens, the transaction, counters, rate limits and concurrency (`WORKFLOW.md` §5). Findings go to `REVIEW_LOG.md`.

---

## 14. Assumptions, Constraints, Dependencies and Risks

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Assumption | A-01 | Guests have a smartphone, a modern browser and mobile data | Out of scope otherwise |
| Assumption | A-04 | A simulated gate is acceptable for the course | Confirm with the lecturer (Q-16) |
| Assumption | A-08 | Holding the link means being authorised | Limits, instant cancel and notifications; a PIN is deferred (Q-13) |
| Constraint | D-38 | $0 | §11.4 zero-cost table |
| Constraint | D-45 | Held | No code before the dependencies and Lior's go-ahead |
| Constraint | Architecture §7 | Gate opening and tokens never run in the app | No local slice |
| Dependency | Q-09, P-F02, P-F03, P-F05 | §11.4 | Blocking; tracked in §15 |
| Risk | R-02 | A forwarded link is used by someone else | Time and count limits, instant cancel, notifications |
| Risk | R-03 | Double counting or exceeding the limit | One transaction, receipts, retries, AC-08.4, AC-08.10 |
| Risk | R-05 | Backend limits or pausing | Day-before check, regular use |
| Risk | R-08 | A heavy guest page misses NFR-02 | HTML/JS (D-35, Proposed) |
| Risk | R-12 | Token guessing or probing | 128-bit tokens, digests, rate limits, generic W-02 |
| Risk | R-15 | Components do not fit | Endpoints and the simulator contract defined here (§11) |
| Risk | *new* | Status lookup and request result disagree | One rule routine (FD-04.03) |
| Risk | *new* | A deadlock between gate-open and other transactions | Global lock order (FD-04.06), AC-08.10 |
| Risk | *new* | Messaging apps drop the `#` part of the link | Test delivery in common messaging apps before the guest page ships |

**Errors and edge cases**

| Situation | Handling | Covered by |
|---|---|---|
| Offline or slow network on the guest's phone | 10-second timeout, "couldn't confirm", retry with the same ID | AC-07.2 |
| Double tap | Button disabled; one request | AC-07.3 |
| Concurrency | Row locks in a fixed order; up to 3 retries; fail closed | AC-08.4, AC-08.10 |
| Invalid or probing links | W-02, per-IP limit | AC-08.3, AC-08.7 |
| Crafted gate or reused request ID | `GATE_NOT_ALLOWED` / `DUPLICATE_REQUEST`, nothing counted | AC-07.4, AC-07.6 |
| Removed owner | `SUSPENDED` with neutral text | AC-08.9 |
| Time zone / DST | Server evaluates in the community zone (P-F02 rules) | P-F02 AC-02.5 |
| Backend unavailable | Denied and logged where possible; page shows "couldn't confirm" | AC-07.8 |
| Simulator feed lost | Stopped indicator, reconnect | AC-11.6 |

---

## 15. Milestones and Open Questions

### 15.1 Milestones (proposal for sprint planning)

| Sprint | Planned deliverable | Status |
|---|---|---|
| S2 (13–26 Dec) | This PRD approved; PD-F04-1 decided and the Master NFR-05 amendment raised | Waiting for review |
| S3 (27 Dec–9 Jan), earliest | Gate-open function, endpoints, W-01/W-02, S-10, rate limits, the Diagram 3 suite. **Only if** Q-09 is decided and P-F02's adapter and P-F03's tokens exist. Rate-limit summaries with S3-04 (P-F05) | Blocked |
| S4 (10–23 Jan) | Performance (S4-05), security review (G6), usability (G4), RTL and accessibility of W-01 (S4-03). Feature freeze 23 Jan | Planned |
| M2 (30 Jan 2027, proposed) | All P-F04 Must criteria pass | At risk while the dependencies are open (R-21) |

### 15.2 Open questions

| ID | Question | Owner · needed by |
|---|---|---|
| Q-09 | Which free backend (D-34, Proposed) | Team · overdue |
| Q-14, Q-15 | Guest page technology and hosting (D-35, Proposed) | Lior · overdue |
| Q-18 | Record that Daniel owns P-F02 and P-F04 | Daniel and Avishag, recorded by Lior |
| Q-16 | Lecturer confirms the simulated gate (A-04) | Lior |
| OQ-F04-1 | Final wording, English and Hebrew, of the proposed texts in §8.2 (`SUSPENDED`, `EXPIRED`, `GATE_NOT_ALLOWED`, `DUPLICATE_REQUEST`) | Daniel · UX review before W-01 ships |

### 15.3 Proposed decisions (Proposed; Confirmed only when Lior merges this PR)

Each one is recorded in `docs/decisions/DECISION_LOG.md` with the next free D-number at merge time. **PD-F04-1 also needs a Master PRD amendment**, because it changes the wording of NFR-05.

| ID | Proposed decision | Why |
|---|---|---|
| PD-F04-1 | **The status lookup is a read-only POST with the token in its body.** NFR-05 is reworded from "only in the body of the 'Open gate' request" to "only in the body of POST requests (the status lookup and 'Open gate'); never in a URL or a logged header" | FR-19 needs the status before any tap. A POST body keeps the token out of URLs and logs, which is NFR-05's purpose. The lookup changes nothing (NFR-19). **Lior's decision; Master amendment** |
| PD-F04-2 | Status lookups of valid links do not count toward the 10-per-minute open quota. Lookups of invalid links count toward the per-IP limit | NFR-06 limits "open requests"; AC-08.3 counts invalid lookups |
| PD-F04-3 | Rate-limit windows are **fixed clock minutes**; the per-IP window is the last 10 clock minutes | Matches the one-summary-per-minute records of FR-26; makes AC-08.5 and AC-08.7 deterministic |
| PD-F04-4 | Per-IP counting uses a keyed digest of the IP, kept for 10 minutes; no raw IP is stored, and E-08 has no IP field | Data minimisation (NFR-09), with no change to E-08 |
| PD-F04-5 | The server sets `channel` (`WEB` for the anonymous endpoint, `APP` for the signed-in path); client values are ignored | A client cannot fake its channel |
| PD-F04-6 | Global lock order invitation → permission → owner's user row → gate; `FOR NO KEY UPDATE` on rows whose key does not change | No deadlock with P-F02 lifecycle actions, removal, gate deactivation or permission inserts |
| PD-F04-7 | The SUSPENDED text is neutral: "This invitation isn't active right now. Please contact your host." | It must fit both a suspension by the host and a removed owner (check 4) |
| PD-F04-8 | S-10 uses a new `GateSimulatorRepository` in P-F04; the shared `Gate` and `GateRepository` are not changed | Avoids a breaking change to a contract P-F06 depends on |
