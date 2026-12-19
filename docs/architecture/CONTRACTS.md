# Porta shared-contract registry (PROPOSED, 19 Dec 2026)

This file is an **index**, not a second specification: each row points to the one authoritative definition. If a definition here disagrees with its source, the source wins and this row is fixed. Changing a contract follows §3. Audit basis: `main` @ `29f8242` plus open PRs #35 and #36.

## 1. Registry

| # | Contract | Authoritative definition | Owner | Consumers | Status | Shared fixtures |
|---|---|---|---|---|---|---|
| K1 | Auth and identity (user id, session) | `lib/features/auth/domain/auth_repository.dart`, `app_user.dart`; server: `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §2.1–2.2, D-67 (PR #35) | Lior | all features | Local only; Supabase adapter throws (`lib/app/dependencies.dart:103-110`) | fakes only |
| K2 | Community memberships and roles | `app_user.dart` enums; proposal §2.4, §3 (`require_approved_member`, `require_admin`); D-67 | Lior | every RPC | Proposed (SB-23 open) | none |
| K3 | Permissions and scheduling (states, recurrence, time zone, DST, window bounds) | `lib/features/permissions/domain/*`; P-F02 §11; D-66, D-71 | Daniel | P-F03, P-F04, P-F05, P-F06 | Local only (PR #20) | `test/fixtures/permission_rule_vectors.json` (no SQL consumer yet) |
| K4 | Invitation token, digest and link | D-64 (PR #35); `supabase/migrations/20260101000000_…sql`; `lib/features/invitations/domain/invitation_token.dart` | Lior (helpers), Avishag (`create_invitation`, `link_for`) | P-F03, P-F04 | **Implemented both sides, consistent** | D-64 vector in `10_…sql`; JSON fixture in PR #36 |
| K5 | Gate access (`request_gate_open`, status lookup, reason codes, rate limits) | P-F04 §8.1–8.3, §11.2; D-63 | Daniel (gate access and its use of rate limits); Lior/INF (rate-limiting infrastructure, CONTRIBUTORS.md 2026-12-19; also used by the P-F01.3 join-code limit). RATE_LIMITED summaries are written through the P-F05.2 recording API into E-08 (K6, Avishag) | P-F05 (E-08 writes), W-01 | Docs only | none |
| K6 | Activity history (E-08 events, E-09 device tokens) | `lib/features/activity/domain/access_event.dart`; P-F05 §11 | Avishag (read, schema), Daniel (writes) | S-04, S-06, push | Local only; server schema missing | none |
| K7 | AI permission drafts | `lib/features/ai_draft/domain/*`; P-F06 §11; hand-off `lib/app/draft_conversion.dart` | Lior | P-F02 | Local engine only; the remote engine calls K14 (not built) | fakes |
| K8 | Shared request ids / idempotency keys | `lib/core/ids/request_id.dart`; D-66, D-67 SB-20 B′ (`normalise_request_key`) | Lior | P-F02 create, P-F04, drafts | Server helper proposed | `test/core/request_id_test.dart` |
| K9 | Database interface (tables, RPCs, RLS, `porta_private`, migration order) | proposal §2/§5.2; `SUPABASE_SETUP_DECISIONS.md`; migrations folder | Lior (shared), feature owners (own tables, D-57) | all | `porta_private` token helpers only | pgTAP `00_`, `10_` |
| K10 | Configuration and environment (`PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, Firebase, invite base URL) | `lib/core/config/app_config.dart`, `config/`; D-60, D-68, D-69 | Lior | composition root | Implemented; Firebase and invite base URL missing | `test/core/build_flavor_test.dart` |
| K11 | Error codes (client `AppFailure`, server `P0001` messages, HTTP JSON errors, reason codes) | `lib/core/errors/app_failure.dart`; `SUPABASE_SETUP_DECISIONS.md:122`; P-F04 §8.2 | Lior | all adapters | Three styles, no registry | per-feature |
| K12 | Navigation (route names, paths, arguments) | `lib/app/router.dart` | Lior | all screens | Implemented | widget tests |
| K13 | Time (clock, UTC storage, `porta_now()`, `Asia/Jerusalem`) | `lib/core/time/clock.dart`; proposal (`porta_now`) | Lior | K3, K5, K6 | Device-local clock returned | canary vector only |
| K14 | AI draft API (Edge Function `ai-draft`: request `{ text ≤ 300, referenceInstant, timeZone }` with the user's session → `{ draft }` or `{ error: { code } }`, codes `permission-not-allowed`, `AI_QUOTA_USER`, `AI_QUOTA_GLOBAL`, `AI_DISABLED`, `AI_UNAVAILABLE`; authorization through the `public` `SECURITY DEFINER` RPC `ai_draft_authorize()` (`EXECUTE` for `authenticated` only, called with the caller's JWT), which runs `porta_private.require_approved_member()`, the kill switch (a `porta_private` configuration row, flipped only by Lior) and `porta_private.consume_ai_quota()` atomically, 20 per user / 200 global per Asia/Jerusalem day, no refund; `ai-draft` never calls `porta_private` directly; server Gemini timeout 6 s inside the app's 8 s; secret `GEMINI_API_KEY`, Lior only) | P-F06 §11.2–11.3; D-75 (amends D-55); #112, #113, #114 | Lior | P-F06 app adapter (`ProxyAiDraftService`) | Docs only | none |

## 2. Known incompatibilities to resolve (from the 19 Dec audit)

| Id | Contract | Problem | Owner decides | Adapts |
|---|---|---|---|---|
| C1 | K9/K5 | Local seed ids (`'gate-main'`) are not UUIDs; P-F04 rejects non-UUID `gateId` | Lior | seed |
| C2 | K8/K6 | Local activity `requestId` is 32-hex; P-F04 requires UUID v4 | Daniel | Avishag |
| C3 | K8 | Idempotency key: architecture doc and P-F02 E-04 (payload hash) vs D-66/D-67 (normalised 32-hex, no hash) | Lior | Daniel |
| C5 | K2/K5 | `GateRepository.listActiveGates({communityId})` client-supplied vs D-67 server-derived community | Lior | Daniel |
| C6 | K1/K2 | `users` table with role vs `profiles` + `community_members`; P-F04 lock order depends on it | Lior | Daniel |
| C7 | K1 | Full name 1–80 UTF-16 units (app) vs 2–80 code points (proposal) | Lior | — |
| C8 | K3/K7 | Text length: `runes` (P-F02) vs UTF-16 (P-F06); trim set undefined (D-71) | Lior | Daniel, Lior |
| C9 | K3/K9 | Enum casing: Dart camelCase `.name` vs SQL UPPER_CASE; no mapper | Lior | all |
| C10 | K13 | `SystemClock.now()` device-local; one-time windows inclusive vs recurring exclusive; ISO weekday vs Postgres `dow` | Daniel | — |
| C11 | K4/K3 | Local P-F03 creates invitations lazily on read; contract creates them in P-F02's create transaction | Daniel + Avishag | Avishag |
| C12 | K4 | Plaintext owner link stored on device; D-65 requires Vault + owner-only `link_for` | Avishag | Avishag |
| C13 | K10/K4 | Invite host hard-coded `https://porta.example/i/`; D-68 Firebase Hosting URL; no config name | Lior | Avishag |
| C14 | K6 | Local events never set `invitationId`; E-08 keys need it | Avishag | Avishag |
| C15 | K5/K6 | P-F05 contains its own simplified gate decision duplicating P-F04's table | Daniel | Avishag |
| C16 | K6 | Global notification switch on device vs `profiles` (D-66); no E-09 contract | Avishag | Avishag |
| C18 | K11 | Three error-code styles; membership failures reuse `permission-not-allowed` | Lior | all |
| C19 | K10 | Secret names differ between `config/SERVER_SECRETS.md` and proposal §8 | Lior | — |

## 3. Change procedure

1. **Additive** change (new optional field, new RPC, new route): PR updates the source and this row; owner reviews; consumers informed on the PR. Medium minimum.
2. **Material or breaking** change (meaning, invariant, failure contract, signature, casing, storage): issue first with the proposal, the consumers listed and a migration plan; contract owner decides; consumers acknowledge on the issue; one `integration/<issue>-…` PR changes source, fixtures and all consumers, or a sequence of PRs behind a compatibility shim. High minimum (D-59 item 5).
3. **Database contracts**: forward-only migrations; each feature owner writes their own (D-57); shared tables and `porta_private` are Lior's; every new RPC has a pgTAP test and, where Dart mirrors it, a shared JSON vector consumed by both sides.
4. **Fixtures**: `test/fixtures/*.json` is the single source for cross-language vectors; SQL tests read the same values (copied by a check that fails on drift).
5. The PD's integration check (`porta-integration-check`) compares every PR against this registry.

## 4. Contract-first sequence (unblocks parallel work)

1. Merge #35 (decisions) and #36 (token fixtures).
2. K11 error-code registry + K9 enum mapping + id/key/trim vectors (Lior).
3. Baseline migration: `profiles`, `communities`, `community_members`, `gates`, `porta_now()`, membership helpers, `normalise_request_key`; seed with fixed UUIDs (Lior).
4. One joint schema PR: P-F02 `permissions`/recurrence (Daniel) + P-F05 `access_events`, E-09, global switch (Avishag), reviewed by both.
5. Parallel: P-F02 RPCs (Daniel) · `create_invitation`/`link_for` (Avishag, after O-8) · P-F01 Supabase adapter (Lior) · P-F06 Gemini through the Edge Function `ai-draft` (Lior, after the baseline's `require_approved_member`; D-75, #111–#114).
6. P-F04 `request_gate_open` (Daniel) → P-F05 server reads and push (Avishag) → guest page (Daniel).
