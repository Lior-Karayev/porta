# Q-09 — Backend options for P-F02 and P-F04

> **Status: historical input. Q-09 was resolved on 15 Dec 2026 by Lior: D-34 (Supabase Free, no payment method, no paid fallback) is `Confirmed`** (`docs/decisions/DECISION_LOG.md`). This page compared free backends against what P-F02 and P-F04 need, as input for that decision. It approves nothing by itself. Invitation-token storage, write permissions and the shared interfaces stay open in GitHub issue #23.
>
> Written 15 Dec 2026 by Claude Code for Daniel Benfusi (contributor A). The free-tier limits below were first written from memory. **They were re-checked on Supabase's public pages on 16 Dec 2026: see [`SUPABASE_SETUP_DECISIONS.md`](SUPABASE_SETUP_DECISIONS.md) §2, which gives each figure with its URL and is the reference from now on.** The re-check confirmed the Supabase figures used here (a free plan, and a pause after one week without activity) and added three facts: at most 2 active free projects; going over a quota gives a grace period and then restrictions (HTTP 402), and the Free plan lists no overage price; the built-in Auth mailer sends only to the organisation's own members.

## 1. What the backend must do

These needs come from the P-F02 and P-F04 PRDs (revision 4). The ones that rule out options are in **bold**.

| # | Need | Source |
|---|---|---|
| R1 | **$0, with no billing account and no payment method.** Going over a free quota must fail, never charge | D-38, `AGENTS.md` §6 |
| R2 | **One atomic server-side transaction for a gate opening**: row locks, the counter increase, the receipt, and `simOpenUntil`, all or nothing | P-F04 §8.3, PD-F04-12 |
| R3 | **Trusted server code that the client cannot bypass**: validation, status, window and lifecycle functions | `AGENTS.md` §7, P-F02 FD-02.17, P-F04 FD-04.06 |
| R4 | Row-level access rules: residents see only their own permissions; administrators only their own community | P-F02 FD-02.18 |
| R5 | A unique key that makes create idempotent (resident, request ID) | P-F02 FD-02.16 |
| R6 | An HTTPS endpoint for the guest page, with no sign-in, that keeps secrets (HMAC key, push credentials) server-side | P-F04 FD-04.06, PD-F04-10, PD-F04-13 |
| R7 | A local test stack with a controllable clock and fault hooks | P-F04 §13.1 |
| R8 | Authentication for residents (P-F01) | D-46 |
| R9 | Push to the resident (P-F05) | FR-20 |

## 2. Options

| | **A. Supabase Free** | **B. Firebase Spark** (no billing) | **C. Cloudflare Workers Free + D1** |
|---|---|---|---|
| R1 $0 | Yes. Free plan, no card needed | Yes, on Spark | Yes, on the Free plan |
| R2 atomic transaction | **Yes**: a PL/pgSQL function runs in one Postgres transaction, with `FOR UPDATE` locks | **Partial**: Firestore transactions run from the client. Nothing on the server forces a client to use them | **Partial**: D1 (SQLite) runs batches atomically, but has no row locks; the locking design of §8.3 would need rewriting |
| R3 trusted code | **Yes**: SQL functions with `EXECUTE` revoked from clients, plus Edge Functions | **No**: Cloud Functions need the Blaze plan, which D-38 excludes. Security Rules cannot express Diagram 3, the rate limits or the receipts | **Yes**: Worker code is server-side |
| R4 row rules | **Yes**: row-level security | Yes: Security Rules | **No**: must be written by hand in the Worker |
| R5 unique key | Yes: unique index | Only by using the key as the document ID | Yes: unique index |
| R6 guest endpoint | Yes: Edge Function | **No** (no functions on Spark) | Yes: a Worker |
| R7 local tests | Yes: Supabase CLI local stack (Docker or another container runtime on every contributor machine) + pgTAP, as P-F04 §13.1 assumes | Emulator suite, but R2/R3 still fail | Wrangler local mode; the harness would be redesigned |
| R8 auth | Yes: Supabase Auth | Yes: Firebase Auth | **No**: must be built by hand (password hashing, sessions), which is critical logic |
| R9 push | FCM through an Edge Function (FCM itself is free) | FCM, but there is no server to send it | FCM from a Worker |
| Main risk | **A free project pauses after about a week without activity** and must be restored from the dashboard. The demo needs a weekly keep-alive or a check before each presentation | It cannot meet R2, R3 and R6 at all | The most hand-written security code; the PRDs would need the most changes |

## 3. Reading of the table

- **B is not viable for P-F02/P-F04.** Without Cloud Functions there is no trusted place for the gate-open transaction or the guest endpoint. This does not affect D-55: Firebase AI Logic for P-F06 is a separate service and can live next to any backend (as D-34 already allows for FCM and Hosting).
- **C is viable, but expensive in work.** Auth, access rules and locking would all be hand-written, and that code is critical logic under `AGENTS.md` §9.
- **A matches what the PRDs already assume** (PL/pgSQL functions, `porta_now()`, Edge Functions, pgTAP, RLS). Its pause risk can be handled operationally.

**Recommendation (written before the decision):** confirm D-34, Supabase Free. D-34 has since been confirmed. The conditions below were proposed with it; check `DECISION_LOG.md` for which ones D-34 records:

1. No payment method is ever added to the Supabase organisation. An exceeded quota must block, not bill (verify the free plan's behaviour at decision time).
2. Before every demo or submission, check that the project is not paused. Record that check in the sprint walkthrough.
3. The service-role key and the HMAC key live only in Edge Function secrets, never in the app or the repository (NFR-08).
4. Firebase stays limited to services that need no billing: AI Logic (D-55), FCM and Hosting.

## 4. What is ready now that Q-09 is decided

- **The contracts.** `PermissionRepository` and the rest are provider-independent (D-51, `BACKEND_ARCHITECTURE.md` §3.5, merged in PR #20). A backend adapter replaces `LocalPermissionRepository` in the composition root, and no screen changes. The composition root is not the only place that changes, though: a new `BackendKind`, the reworked AC-14.17 guard, the URL and key configuration (an AC-13.15 re-scope), `supabase_flutter` and the identity mapping are listed in `SUPABASE_SETUP_DECISIONS.md` §4.
- **The shared vectors.** `test/fixtures/permission_rule_vectors.json` already drives the Dart rules. The SQL twins must pass the same file (P-F02 §13.2).
- **The specifications.** The backend specifications are in P-F02 §11.3 and P-F04 §8.3 and §13.1–13.2.

**What still needs a decision:** PD-F02-1, the P-F04 Master edits (PD-F04-1, -4, -17) and the open items of GitHub issue #23. Q-18 (the split) was resolved by D-57. The Supabase items of issue #23 (write privileges, invitation-link storage, request keys, identity mapping, the token helper) and the checks that can only be run on the new project (trusted client-IP header, FCM credential, container runtime, Edge Function cold starts, Auth email limits) are set out, each with options and a recommendation, in [`SUPABASE_SETUP_DECISIONS.md`](SUPABASE_SETUP_DECISIONS.md) (Proposed).
