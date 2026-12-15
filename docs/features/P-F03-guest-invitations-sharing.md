# P-F03 — Guest invitations and sharing

> Feature PRD, 15-section structure (D-41). Cites Master PRD v2.2 instead of repeating it. Draft written 14 Dec 2026. **Proposed owner: Avishag Yonatan** (her choice on 14 Dec; Q-18 until Daniel agrees). Under D-45 (Confirmed) P-F02–P-F05 are on hold for the current scope; this PRD prepares the feature for when it is picked up.

| Field | Value |
|---|---|
| Feature ID | P-F03 |
| Master PRD version | v2.2 (26 Nov 2026) |
| Status | `DRAFT` |
| Feature owner | Avishag Yonatan (B), **proposed, pending Q-18** |
| GitHub Issues | None yet |
| Last updated | 2026-12-15 |

## 1. Project Details and Team Members

P-F03 — Guest invitations and sharing. Old feature IDs covered: F-08, F-10, part of F-09 (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | Avishag Yonatan (B), proposed | Invitation domain (E-07), secure token and link, `InvitationRepository` (local first), S-05 share sheet, copy link, QR (FR-18), tests. Later: backend implementation, deep-link spike (Could) | Claude Code |
| Contributing developer | Daniel Benfusi (A), proposed owner of P-F02 and P-F04 | P-F02 calls "create invitation" after a permission is saved; P-F04 resolves the token on the guest page | Claude Code |
| Contributing developer | Lior Karayev (C) | Navigation to S-05 from S-03 and S-04, shared infrastructure, review | Omnigent |

## 2. Product Summary and Vision

Every permission gets one private invitation link. Right after saving, the resident sends it to the guest through any app on the phone, copies it, or shows a QR code. The guest needs nothing installed: the link opens the guest page (P-F04).

## 3. Problem and Need

A permission is useless until the guest has it. Residents today pass on a gate code by text or call, which leaks and can't be taken back. The need: one tap from "saved" to "sent", with a link that can't be guessed, carries no private details, and stops working when the permission is cancelled.

## 4. Target Audience and User Types

| User type | May | May not |
|---|---|---|
| Resident (owner of the permission) | Share, copy, show QR, re-share from any of their devices | See another resident's links |
| Administrator | — | Read any invitation link or token (FR-15) |
| Guest (holder of the link) | Open the guest page (P-F04) | Open the gate just by opening the link (NFR-19) |
| System | Generates the token, stores only its digest for lookup | Log or show tokens (NFR-05) |

## 5. Existing Solutions and Differentiation

Gate apps that share a fixed code, or that require the guest to install an app. Porta sends a one-permission link that works in any browser, with a QR for in-person handover, and that shows "cancelled" once the resident cancels.

## 6. Goals and Success Metrics

| Goal | Success metric |
|---|---|
| G1 | Every Must criterion in §9 passes its test |
| G3 | From Save on S-03 to the share sheet open in one tap (part of the G3 create-and-share target) |
| G6 | Token tests show ≥ 128-bit randomness and digest-only lookup; no token in logs |

## 7. Product Scope and Prioritization

| Item | Priority | Sprint slice or later |
|---|---|---|
| Invitation entity and token: secure random ≥ 128 bits, digest for lookup, full link readable by owner only | Must | First slice (local, in-memory) |
| Exactly one invitation per permission, created when the permission is saved | Must | First slice |
| S-05 share sheet: native share with guest-facing summary, Copy link with "Copied" | Must | First slice (Sprint 2 in the plan, S2-07) |
| Re-share from S-04 | Must | With P-F02's S-04 (Sprint 2) |
| QR code, on screen and full screen (FR-18) | Must | Sprint 3 (S3-02) |
| Backend implementation `data/supabase/` | Must | After Q-09 |
| App Links / Universal Links, S-11 (FR-22) | Could | Sprint 3 spike, may be deferred (D-27) |

Out of scope: link regeneration (cancel and create a new permission instead, AC-05.4); the guest page itself (P-F04).

## 8. Functional Requirements

| FR | Summary | Priority |
|---|---|---|
| FR-15 | Each permission gets exactly one unique, unguessable link; only its owner can read it, from any device | Must |
| FR-16 | Share through the native share options or copy; the message holds the link and guest name, gate, validity, openings, with no resident address; repeated save with the same request ID creates nothing new | Must |
| FR-18 | QR code of the same link, on screen and full screen | Must |
| FR-22 | Link opens the in-app invitation screen where supported, the browser page otherwise | Could |

## 9. User Stories and Use Scenarios

US-05 — As a resident, I want to share the invitation link or show a QR code, so that my guest receives access the way that is easiest for them.

| ID | Type | Criterion | Test layer |
|---|---|---|---|
| AC-05.1 | H | Given a saved permission, when the resident taps Share, then the share sheet opens with the guest-facing summary and the link; "Copy link" puts the exact link on the clipboard and shows "Copied" | widget (fake share service) + manual on Android |
| AC-05.2 | H | Given a saved permission, when the resident taps "Show QR", then a QR code shows, and scanning it opens the same invitation page (W-01) | widget + manual scan |
| AC-05.4 | X | Given a link shared with the wrong person, when the resident cancels and creates a new permission, then the old link shows the cancelled state and the new permission has its own new link | unit + integration with P-F04 |
| AC-F03.1 | X | Given the same permission saved twice with one request ID, then exactly one invitation exists | unit |
| AC-F03.2 | E | Given the token generator, when 10,000 tokens are made, then all are unique, each is at least 128 bits, and only the digest is used for lookup | unit |
| AC-F03.3 | X | Given the share message, then it contains no resident address and no community details beyond the gate name | unit |

US-09 (Could) — the link opens in the app where installed; AC-09.1, AC-09.2 follow the Master PRD if the spike goes ahead.

## 10. Screens and User Experience

- **S-05 Share invitation (sheet):** opens right after creating a permission. Buttons: Share (native sheet), Copy link (shows "Copied"), Show QR (full screen), Done. Shows the guest-facing summary that will be sent.
- **S-04 Permission details (P-F02):** Share and Show QR for active or scheduled permissions only; not for suspended or cancelled ones.
- Hebrew right to left by default, English supported; buttons labelled for screen readers.
- Link previews in messaging apps show only "Porta invitation" (NFR-19).

## 11. Data and External Interfaces

Entity E-07 Invitation: id, permissionId, tokenDigest (unique, lookup), linkForOwner (owner only), createdAt. Kept after cancellation so the link shows the cancelled state.

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| `InvitationRepository.createFor(permissionId, requestId)` | saved permission, request ID | `Invitation` (same one on repeat) | not owner, storage failure | P-F02 after save |
| `InvitationRepository.linkFor(permissionId)` | permission of the signed-in resident | link | not owner | S-04, S-05 |
| `InvitationRepository.findByToken(token)` | token from the guest page | invitation or none (digest lookup) | — | P-F04 |
| `ShareService.share(text)` / `copy(text)` | message | — | share cancelled | S-05 |
| `buildShareMessage(permission, link)` | permission, link | guest-facing text | — | S-05 |

Packages: `share_plus` (share sheet), Flutter `Clipboard`, `qr_flutter` (QR), `dart:math` `Random.secure()` and `crypto` (digest). All free and open source.

**Zero cost (mandatory, D-38):**

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| None in the first slice (local, on device) | — | — | No external service is called | — |
| Link hosting for the guest page (P-F04, later) | Free static hosting chosen by the team | Demo traffic only | No payment method attached | Decided with P-F04 |

## 12. Platforms and Device Capabilities

Android is the only verified platform (D-36). Device capabilities: native share sheet and clipboard; camera only on the guest's side for scanning the QR. Deep links (FR-22) only if the spike succeeds.

## 13. Non-Functional Requirements

| NFR | Requirement | How it is checked |
|---|---|---|
| NFR-05 | Secure random token ≥ 128 bits, lookup by digest only, link readable only by the owner, never in logs; token in the URL fragment where the format allows | Unit tests; code review of logging |
| NFR-19 | Opening a link never opens a gate; previews show only "Porta invitation" | Preview test in two messaging apps (with P-F04) |
| NFR-15 | Hebrew RTL and English | Widget test in both locales |

Testing: unit tests for token generation, digest lookup, one-invitation-per-permission and the share message; widget tests for S-05 (share, copy, "Copied", QR shown) with a fake share service; manual check on an Android phone. Review level: deep for the token code.

## 14. Assumptions, Constraints, Dependencies and Risks

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Dependency | — | A saved permission from P-F02 (Daniel, proposed) | Agree the `Permission` contract (architecture §3.5) and the "after save" call |
| Dependency | — | The guest page that reads the token (P-F04, Daniel, proposed) | Agree the link format and `findByToken` together |
| Dependency | Q-09 | Backend not decided | Local implementation first, behind the repository interface |
| Constraint | D-45 | P-F02–P-F05 on hold for the current scope | Raise with Lior when to start (Q-19) |
| Constraint | D-38, D-36 | $0; Android only | Free packages only |
| Risk | R-18 | Two features per student under D-39 | Raise with Lior (Q-19) |

## 15. Milestones and Open Questions

| Sprint | Planned deliverable | Status |
|---|---|---|
| Sprint 2 (to 26 Dec) | Token, invitation, S-05 share and copy | Not started (on hold, D-45) |
| Sprint 3 (to 9 Jan) | QR, deep-link spike (Could) | Planned |

Open questions: Q-18 — split with Daniel. Q-09 — backend. Link format and host for the guest page (with P-F04).
Decisions: none new.
