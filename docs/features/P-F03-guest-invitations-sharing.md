# P-F03 — Guest invitations and sharing

> Feature PRD, 15-section structure (D-41). Cites Master PRD v2.2 instead of repeating it; if the two disagree, the Master PRD wins. Revision 2 (15 Dec 2026): addresses Lior's review on PR #18. **Revision 4 (30 Dec 2026) brings the progress up to date (§15).** **Revision 3 (15 Dec 2026): records the local slice that is now implemented (§15.1)**, for the course assignment of 15 Dec, which asks every student to specify and implement features in the shared app. **Owner: Avishag Yonatan** (D-57, 15 Dec 2026; Q-18 resolved). D-45 (Confirmed) put P-F02–P-F05 on hold for the current scope; the slice is built on P-F02's local slice (PR #20) and, like every PR, waits for Lior's review (`AGENTS.md` §4.1).
>
> **Server or app.** Creating invitations, generating tokens and looking them up are **server** operations (NFR-04, `BACKEND_ARCHITECTURE.md` §7). The app only reads the owner's link (`linkFor`) and shares it. Any in-app token code is a local demo-only stand-in (D-53).

| Field | Value |
|---|---|
| Feature ID | P-F03 |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `APPROVED` by Lior on 31 Dec 2026 (D-61). Revision 4 brought the progress up to date and changed no requirement. The work is specified and approved in the sub-feature PRDs (§15) |
| Feature owner | **Avishag Yonatan (B), confirmed by D-57** (Lior, 15 Dec 2026; resolves Q-18). Daniel owns P-F02 and P-F04. Each feature owner implements their own feature and writes its database migrations, coordinated with Lior on the shared schema (D-57). Written confirmations: Daniel ([#23 comment](https://github.com/Lior-Karayev/porta/issues/23#issuecomment-7750756313)) and Avishag ([#23 comment](https://github.com/Lior-Karayev/porta/issues/23#issuecomment-7762805086)); recorded in D-62 (PR #35) |
| GitHub Issues | #45 (epic) · #62 (P-F03.2) · #72 (P-F03.3) |
| Last updated | 2026-12-30 |

## 1. Project Details and Team Members

P-F03 — Guest invitations and sharing. Old feature IDs covered: F-08, F-10, part of F-09 (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Avishag Yonatan (B), confirmed (D-57) | Invitation domain (E-07). The server routine `create_invitation(permission_id)`: token generation and digest. The owner-only `linkFor`. S-05 share sheet, Copy link, QR (FR-18), and the S-05 route constant. Tests. Later: deep-link spike (Could) | Claude Code |
| Contributing developer | Daniel Benfusi (A), owner of P-F02 and P-F04 (D-57) | P-F02's create function calls `create_invitation` **inside the same transaction** (PD-F02-17) and owns the navigation from S-03 and S-04 to S-05 (PD-F02-25). P-F04's server functions look up the token by digest for the guest page | Claude Code |
| Contributing developer | Lior Karayev (C) | Shared infrastructure, review | Omnigent |

## 2. Product Summary and Vision

Every permission gets one private invitation link, created together with the permission. Right after saving, the resident sends it to the guest through any app on the phone, copies it, or shows a QR code. The guest needs nothing installed: the link opens the guest page (P-F04).

## 3. Problem and Need

A permission is useless until the guest has it. Residents today pass on a gate code by text or call, which leaks and can't be taken back. The need: a short path from "saved" to "sent", with a link that can't be guessed, carries no private details, and stops working when the permission is cancelled.

## 4. Target Audience and User Types

| User type | May | May not |
|---|---|---|
| Resident (owner of the permission) | Read their own link (`linkFor`) from any of their devices; share, copy, show QR | Read another resident's link |
| Administrator | — | Read any invitation link or token (FR-15) |
| Guest (holder of the link) | Open the guest page (P-F04) | Open the gate just by opening the link (NFR-19) |
| System (server) | Generate the token (CSPRNG, ≥ 128 bits) and store only its digest for lookup; create the invitation in the permission's create transaction | Log or show tokens (NFR-05) |

## 5. Existing Solutions and Differentiation

Gate apps that share a fixed code, or that require the guest to install an app. Porta sends a one-permission link that works in any browser, with a QR for in-person handover, and that shows "cancelled" once the resident cancels.

## 6. Goals and Success Metrics

| Goal | How P-F03 contributes |
|---|---|
| G1 | Every Must criterion in §9 passes its test |
| G3 | Contributes to G3 (Master: median ≤ 90 s to create a recurring permission and share its link, measured in Sprint 4). After Save, S-05 opens by itself, so sharing is Save → S-05 → Share: two taps |
| G6 | Contributes to G6: no open critical or high findings on tokens. Token tests show ≥ 128-bit randomness, digest-only lookup and no token in logs |

## 7. Product Scope and Prioritization

| Item | Priority | Sprint slice or later |
|---|---|---|
| Server routine `create_invitation(permission_id)`: token of 32 random bytes from a CSPRNG, SHA-256 digest stored, unique on `permissionId`; called only by P-F02's create function in the same transaction | Must | **Done** in P-F03.2 (#94) |
| Owner-only `linkFor(permissionId)` | Must | **Done** in P-F03.2 (`link_for`, #94 and #95) |
| S-05 share sheet: native share with the guest-facing summary, Copy link with "Copied" | Must | **Done in the local slice (15 Dec)** |
| Re-share from S-04, only for active or scheduled permissions | Must | **Done in the local slice** (S-04 button "Share invitation") |
| QR code, on screen and full screen (FR-18) | Must | **Done in the local slice** (full screen; brought forward from S3-02) |
| Local demo-only token stand-in (`Random.secure()`), only in demo and development builds (D-53) | Demo only | **Done** (`LocalInvitationRepository`); the proposed answer to Q-24 |
| App Links / Universal Links, S-11 (FR-22) | Could | P-F03.3 (#72), in progress |

Milestone: **M2 (30 Jan 2027, proposed)**. M1 (12 Dec 2026) passed without P-F03 (D-45).

Cut order if time runs out (Master §7.2): deep links (FR-22, Could) are cut first. QR (FR-18, Must) is the last item on the list and can be cut only by an approved scope change. Native sharing and Copy link are never cut.

Out of scope: link regeneration (cancel and create a new permission instead, AC-05.4); the guest page and the token lookup (P-F04).

## 8. Functional Requirements

| FR | Summary | Priority |
|---|---|---|
| FR-15 | Creating a permission generates exactly one unique, unguessable link (server-side, NFR-05); only its owner can read it, from any device; nobody else, including administrators | Must |
| FR-16 | Share through the native share options or copy; the message holds the link and guest name, gate, validity, openings, with no resident address; a repeated save with the same request ID creates nothing new | Must |
| FR-18 | QR code of the same link, on screen and full screen | Must |
| FR-22 | Link opens the in-app invitation screen where supported, the browser page otherwise | Could |

## 9. User Stories and Use Scenarios

US-05 — As a resident, I want to share the invitation link or show a QR code, so that my guest receives access the way that is easiest for them.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-05.1 | H | Given a saved permission, when the resident taps Share, then the share sheet opens with the guest-facing summary and the link; "Copy link" puts the exact link on the clipboard and shows "Copied" | widget (fake share service) + manual on Android |
| AC-05.2 | H | Given a saved permission, when the resident taps "Show QR", then a QR code shows, and scanning it opens the same invitation page (W-01) | widget + manual scan |
| AC-05.4 | X | Given a link shared with the wrong person, when the resident cancels and creates a new permission, then the old link shows the cancelled state and the new permission has its own new link | integration with P-F02 and P-F04 |
| AC-05.5 *new* | X | Given the same permission saved twice with one request ID, then exactly one permission and one invitation exist (unique on `permissionId`). A failure between the two inserts stores neither (with P-F02's AC-01.20) | backend |
| AC-05.6 *new* | E | Given `create_invitation`, when 10,000 tokens are made, then all are unique, each is 32 random bytes, only the SHA-256 digest is stored, and no token appears in any log | backend + log inspection |
| AC-05.7 *new* | E | Given a permission owned by resident A, when resident B or an administrator calls `linkFor`, then the result is "not owner" and no link or token is returned (FR-15) | backend (rule test) + unit |
| AC-05.8 *new* | X | Given the share message, then it contains no resident address and no community details beyond the gate name | unit |
| AC-05.9 *new* | E | Given S-05 is open and `linkFor` fails (offline or server error), then S-05 shows that the link could not be prepared, with Retry; Share, Copy link and Show QR stay disabled until the link loads | widget |
| AC-05.10 *new* | E | Given the native share fails or is unavailable, then "Copy link" stays available and works (Master §12) | widget (fake share service) |
| AC-05.11 *new* | X | Given the resident closes the native share sheet without sending, then no error is shown and S-05 stays open | widget |
| AC-05.12 *new* | E | Given the clipboard write fails, then "Copied" is not shown and an error says the link was not copied | widget (fake clipboard) |
| AC-05.13 *new* | X | Given S-05 is open on another device and the permission is cancelled, when the resident taps Share, Copy link or Show QR, then nothing is shared and S-05 says the permission was cancelled | widget + integration |

US-09 (Could) — the link opens in the app where installed; AC-09.1, AC-09.2 follow the Master PRD if the spike goes ahead.

## 10. Screens and User Experience

- **S-05 Share invitation (sheet):** opens right after creating a permission (navigation by P-F02, PD-F02-25, using the route constant P-F03 provides). Buttons: Share (native sheet), Copy link (shows "Copied" as text), Show QR (full screen), Done. Shows the guest-facing summary that will be sent. States: loading the link, link failed with Retry (AC-05.9), permission cancelled (AC-05.13).
- **S-04 Permission details (P-F02):** Share and Show QR only for active or scheduled permissions. Suspended: no Share or QR. Expired or exhausted: Cancel only. Cancelled: no actions (Master S-04).
- Hebrew right to left (NFR-17); accessibility per NFR-15.
- Link previews in messaging apps show only "Porta invitation" (NFR-19).

## 11. Data and External Interfaces

Entity E-07 Invitation: id, permissionId (unique), tokenDigest (unique, lookup), linkForOwner (owner only), createdAt. Kept after cancellation so the link shows the cancelled state. Clients can never write invitations (NFR-04).

| Interface | Side | Input | Output | Errors | Called by |
|---|---|---|---|---|---|
| `create_invitation(permission_id)` (SQL routine) | Server only, not callable from the app | permission being created | invitation; the existing one on repeat | — (any failure rolls back the whole create) | P-F02's create function, same transaction (PD-F02-17) |
| `InvitationRepository.linkFor(permissionId)` | App | permission of the signed-in resident | link | not owner, not found, offline, server error | S-04, S-05 |
| `ShareService.share(text)` / `copy(text)` | App | message | shared, cancelled or failed | share unavailable, clipboard failure | S-05 |
| `buildShareMessage(permission, link)` | App | permission, link | guest-facing text | — | S-05 |

There is no `createFor` and no `findByToken` in the app contract. The guest page (W-01) is static, so the lookup by digest is P-F04's server function.

Local demo only (D-53): an in-app generator with `Random.secure()` may imitate `create_invitation` so S-05 can be shown before the backend exists. It runs only in demo and development builds and never in production (Q-24).

Packages (PD-F03-3, amended in revision 3): `share_plus` (share sheet), Flutter `Clipboard`, `qr` 3.x with a short `CustomPainter` instead of `qr_flutter` (one package less that ships widgets, and the painter is easy to explain), `crypto` (digest in the local demo stand-in only). All free and open source.

**Zero cost (mandatory, D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| None in the app (share sheet, clipboard and QR run on the device) | — | — | No external service is called | — |
| Backend for `create_invitation` | Supabase Free (D-34) | Demo traffic only | No payment method attached | The request fails with an error; no paid fallback (D-34, D-38) |
| Guest page hosting (P-F04) | Firebase Hosting, Spark plan (D-68) | Demo traffic only | No payment method attached | Decided with P-F04 |

## 12. Platforms and Device Capabilities

Android is the only verified platform (D-36). Device capabilities: native share sheet and clipboard; camera only on the guest's side for scanning the QR. If sharing fails, "Copy link" remains available (Master §12). Deep links (FR-22) only if the spike succeeds.

## 13. Non-Functional Requirements

| NFR | Requirement | How it is checked |
|---|---|---|
| NFR-04 | Tokens and invitations are created only on the server; clients cannot write invitations | Rule tests and manual attempts |
| NFR-05 | Token from a CSPRNG, ≥ 128 bits, lookup by digest only, link readable only by the owner, never in logs; token in the URL fragment | Backend tests; code review of logging |
| NFR-19 | Opening a link never opens a gate; previews show only "Porta invitation" | Preview test in two messaging apps (with P-F04) |
| NFR-15 | Accessibility: touch targets ≥ 48×48 dp; TalkBack labels on Share, Copy link, Show QR, Done and the QR image; layout works at 200% system font; "Copied" and errors shown as text, never by colour alone | Accessibility checklist and TalkBack pass |
| NFR-17 | Hebrew UI, full right to left; dates in the share message in the community time zone, dd/MM, 24-hour | Visual review; unit test of the message |

Testing: backend tests for `create_invitation` (uniqueness, digest-only storage, same-transaction rollback, owner-only `linkFor`); unit tests for the share message; widget tests for S-05 (share, copy, "Copied", QR, the error and cancelled states) with a fake share service and clipboard; manual check on an Android phone. Review level: deep for the token code.

## 14. Assumptions, Constraints, Dependencies and Risks

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Dependency | PD-F02-17 | P-F02's create function calls `create_invitation` in the same transaction (Daniel, D-57) | Details agreed with Daniel: one shared token and digest routine, unique on `permissionId` |
| Dependency | — | P-F04 looks up the token by digest on the server | Agree the link format and test vectors (Q-25) |
| Dependency | Q-09, Q-15 | Decided: Supabase Free (D-34) and Firebase Hosting (D-68) | The app reads links through `InvitationRepository`; the stand-in stays in the demo build only (D-53) |
| Constraint | D-45 | The hold on P-F02–P-F05 was lifted by D-61 (Lior, 15 Dec 2026) | A feature starts once its own PRD is approved (D-61) |
| Constraint | D-38, D-36 | $0; Android only | Free packages only |
| Proposal | R-18 | R-18 today covers only Lior's scope. **Proposal:** Daniel and Avishag each have two features (D-57, Q-18 resolved), so the same three-features gap may apply to them | Raise under Q-19; not agreed |
| Edge case | — | Link preparation fails (offline, server error) | AC-05.9: error with Retry, actions disabled |
| Edge case | — | Native share fails or is unavailable | AC-05.10: Copy link remains (Master §12) |
| Edge case | — | Share cancelled by the resident | AC-05.11: silent, S-05 stays open |
| Edge case | — | Clipboard write fails | AC-05.12: no "Copied", error shown |
| Edge case | — | Permission cancelled while S-05 is open | AC-05.13: nothing is shared |
| Edge case | — | Double submit of the create | AC-05.5: one permission, one invitation |
| Edge case | — | Another resident or an admin asks for the link | AC-05.7: "not owner" |

## 15. Milestones and Open Questions

State on 30 Dec 2026. Each sub-feature has its own PRD, and its §15 is the source for its state.

| Feature | What | PRD | State |
|---|---|---|---|
| P-F03.1 | Local slice: S-05 (Share, Copy link, Show QR), sharing again from S-04, demo link | This document, §15.1 | Submitted 15 Dec, merged 16 Dec (PR #21) |
| P-F03.2 (#62) | The server creates the link; only its owner can read it, from any device | `P-F03.2-server-issued-invitation-links.md`, approved 23 Dec | Released in `v0.4.1` on 29 Dec. The demo script passed on two emulators and on a phone with the hosted project |
| P-F03.3 (#72) | The link opens S-11 in the app when Porta is installed | `P-F03.3-app-links.md`, approved 24 Dec | In progress. Opening the link needs Lior's answer on #310 and the signing key of #252 |

§15.1 describes the slice of 15 Dec only. What it lists as waiting for Q-09 is P-F03.2.

Open questions (proposed numbers, to be recorded by Lior):

| ID | Question | Owner · needed by |
|---|---|---|
| Q-18 | ~~Record the split~~ **Resolved 15 Dec 2026 by Lior (D-57):** Daniel: P-F02, P-F04; Avishag: P-F03, P-F05 | Lior · resolved |
| Q-19 | The third feature per student (R-18) | Lior and the team |
| Q-09 | ~~Which free backend~~ **Resolved 15 Dec 2026 by Lior (D-34):** Supabase Free | Lior · resolved |
| Q-24 | Does the demo show a link before the backend exists? **Answered in D-71:** yes, a demo-only stand-in link | Resolved |
| Q-25 | Link format. **Answered by D-64 (Confirmed):** `https://<host>/i/#<token>`, 32 random bytes as base64url, SHA-256 hex digest, one shared test vector | Resolved |
| Q-26 | Dart signatures with sealed failure types, as in P-F01 and P-F06 | Avishag · **done:** `InvitationRepository.linkFor` and the sealed `InvitationFailure` (§15.1) |
| Q-27 | Share-message text and language; S-05 navigation (Done → S-04, S-05 replaces S-03) | Avishag and Daniel · navigation **implemented** as written; the message text still goes to the UX review |
| Q-28 | QR details: dark mode, keeping the screen awake; NFR-10 account deletion clears `linkForOwner` | Avishag · Sprint 3 |

Proposed decisions (each stays Proposed until Lior approves it and it is recorded in `DECISION_LOG.md`):

| ID | Proposed decision | Why |
|---|---|---|
| PD-F03-1 | Token in the URL fragment: 32 random bytes from a CSPRNG, base64url; SHA-256 hex digest stored | NFR-05; matches P-F04's FD-04.01 |
| PD-F03-2 | `create_invitation` is a server routine called only by P-F02's create, in the same transaction; the app contract keeps only `linkFor` | FR-15, AC-01.4, architecture §7 |
| PD-F03-3 | Packages `share_plus` and `qr` (3.x, drawn by our own `CustomPainter`; amended from `qr_flutter` in revision 3); `crypto` only in the local demo stand-in | Free, widely used; one package less that ships widgets |
| PD-F03-4 | A local `Random.secure()` stand-in is allowed only in demo and development builds (D-53) | Lets S-05 be shown before the backend |

### 15.1 Implementation status (local slice, revision 3)

Built on P-F02's local slice (PR #20), in the demo backend only (D-53): no network, no real gate.

| Part | Where in the code |
|---|---|
| E-07 `Invitation`, the sealed `InvitationFailure`, `InvitationRepository.linkFor` (the only app operation) | `lib/features/invitations/domain/` |
| Token (32 bytes from `Random.secure()`, base64url), SHA-256 digest, link `<base>#<token>` | `invitation_token.dart` |
| Who may share (active or scheduled only) | `share_rules.dart` (`canShareInvitation`) |
| Demo stand-in for `create_invitation`: one invitation per permission, owner only, digest stored | `data/local/local_invitation_repository.dart` |
| Native share sheet and clipboard (`ShareService`) | `data/platform_share_service.dart` |
| Guest-facing message (`buildShareMessage`) | `presentation/share_message.dart` |
| S-05 and its states (loading, failed with Retry, cancelled, not shareable, not available) | `presentation/share_invitation_screen.dart`, `share_invitation_controller.dart` |
| QR code (full screen) | `presentation/invitation_qr_code.dart` |
| Route `AppRoutes.shareInvitation` = `/permission/:permissionId/share`; `?created=1` after Save | `lib/app/router.dart` |
| Integration with P-F02: S-03 opens S-05 after Save (PD-F02-25); S-04 "Share invitation" | `create_permission_screen.dart`, `permission_details_screen.dart` (small additive changes, coordinated in the PR) |

The demo link uses `https://porta.example/i/` (a reserved domain that belongs to nobody), so a demo link can never reach a real site. The real host comes with the guest page (Q-15, D-35).

| Criterion | Result | Test |
|---|---|---|
| AC-05.1 Share with summary and link; Copy link and "Copied" | pass | `share_invitation_screen_test` |
| AC-05.2 Show QR | pass (widget); the manual scan is not run yet | `share_invitation_screen_test` |
| AC-05.5 one invitation per permission (local stand-in) | pass for the stand-in; the server transaction waits for Q-09 | `local_invitation_repository_test` |
| AC-05.6 10,000 unique 32-byte tokens, digest only | pass for the generator; log inspection on the server not run | `invitation_token_test`, `local_invitation_repository_test` |
| AC-05.7 another resident or an administrator gets "not owner" | pass | `local_invitation_repository_test`, `share_invitation_screen_test` |
| AC-05.8 no resident or community details in the message | pass | `share_message_test`, `share_invitation_screen_test` |
| AC-05.9 link failure: error, Retry, actions disabled | pass | `share_invitation_screen_test` |
| AC-05.10 share unavailable: Copy link still works | pass | `share_invitation_screen_test` |
| AC-05.11 share sheet closed: no error | pass | `share_invitation_screen_test` |
| AC-05.12 clipboard failure: no "Copied" | pass | `share_invitation_screen_test` |
| AC-05.13 cancelled meanwhile: nothing shared | pass | `share_invitation_screen_test` |
| AC-05.4 old link shows "cancelled" | not run: needs the guest page (P-F04) | — |

**Not done in this slice:** the server routine `create_invitation` and the server-side `linkFor` (Q-09), deep links (FR-22, Could), a manual run on an Android phone (share sheet and QR scan).

