# Porta shared-contract registry (PROPOSED, 19 Dec 2026)

This file is an **index**, not a second specification: each row points to the one authoritative definition. If a definition here disagrees with its source, the source wins and this row is fixed. Changing a contract follows §3. Audit basis: `main` @ `29f8242` plus open PRs #35 and #36.

## 1. Registry

| # | Contract | Authoritative definition | Owner | Consumers | Status | Shared fixtures |
|---|---|---|---|---|---|---|
| K1 | Auth and identity (user id, session) | `lib/features/auth/domain/auth_repository.dart`, `app_user.dart`; server: `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §2.1–2.2, D-67 (PR #35); server names `profiles`, the sign-up trigger and `get_my_session()` in §5 (PR #127) | Lior | all features | Local only; Supabase adapter throws (`lib/app/dependencies.dart:103-110`); server side in PR #127 | fakes only |
| K2 | Community memberships and roles | `app_user.dart` enums; proposal §2.4, §3 (`require_approved_member`, `require_admin`); D-67 | Lior | every RPC | Baseline in PR #127 (§5 here); join/decide RPCs and the transition trigger later (SB-23 open) | pgTAP `20_`, `21_` (#127) |
| K3 | Permissions and scheduling (states, recurrence, time zone, DST, window bounds) | `lib/features/permissions/domain/*`; P-F02 §11; D-66, D-71 | Daniel | P-F03, P-F04, P-F05, P-F06 | Local only (PR #20) | `test/fixtures/permission_rule_vectors.json` (no SQL consumer yet) |
| K4 | Invitation token, digest and link | D-64 (PR #35); `supabase/migrations/20260101000000_…sql`; `lib/features/invitations/domain/invitation_token.dart` | Lior (helpers), Avishag (`create_invitation`, `link_for`) | P-F03, P-F04 | **Implemented both sides, consistent** | D-64 vector in `10_…sql`; JSON fixture in PR #36 |
| K5 | Gate access (`request_gate_open`, status lookup, reason codes, rate limits) | P-F04 §8.1–8.3, §11.2; D-63 | Daniel (gate access and its use of rate limits); Lior/INF (rate-limiting infrastructure, CONTRIBUTORS.md 2026-12-19; also used by the P-F01.3 join-code limit). RATE_LIMITED summaries are written through the P-F05.2 recording API into E-08 (K6, Avishag) | P-F05 (E-08 writes), W-01 | Docs only | none |
| K6 | Activity history (E-08 events, E-09 device tokens) | `lib/features/activity/domain/access_event.dart`; P-F05 §11 | Avishag (read, schema), Daniel (writes) | S-04, S-06, push | Local only; server schema missing | none |
| K7 | AI permission drafts | `lib/features/ai_draft/domain/*`; P-F06 §11; hand-off `lib/app/draft_conversion.dart` | Lior | P-F02 | Local engine only; no Firebase config | fakes |
| K8 | Shared request ids / idempotency keys | `lib/core/ids/request_id.dart`; D-66, D-67 SB-20 B′ (`normalise_request_key`) | Lior | P-F02 create, P-F04, drafts | `porta_private.normalise_request_key` in PR #127 (§5.4) | `test/core/request_id_test.dart`; pgTAP `21_` |
| K9 | Database interface (tables, RPCs, RLS, `porta_private`, migration order) | proposal §2/§5.2; `SUPABASE_SETUP_DECISIONS.md`; migrations folder | Lior (shared), feature owners (own tables, D-57) | all | `porta_private` token helpers on `develop`; shared tables, helpers and read RPCs in PR #127 (§5) | pgTAP `00_`, `10_`, `20_`, `21_` |
| K10 | Configuration and environment (`PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, Firebase, invite base URL) | `lib/core/config/app_config.dart`, `config/`; D-60, D-68, D-69 | Lior | composition root | Implemented; Firebase and invite base URL missing | `test/core/build_flavor_test.dart` |
| K11 | Error codes (client `AppFailure`, server `P0001` messages, HTTP JSON errors, reason codes) | `lib/core/errors/app_failure.dart`; `SUPABASE_SETUP_DECISIONS.md:122`; P-F04 §8.2 | Lior | all adapters | Registry in §6 (#77, SQL side); the Dart mapper (C9 mapper to `AppFailure`) follows with #82. Codes raised by the baseline are also in §5.6 | `test/fixtures/error_codes.json`; pgTAP `91_` |
| K12 | Navigation (route names, paths, arguments) | `lib/app/router.dart` | Lior | all screens | Implemented | widget tests |
| K13 | Time (clock, UTC storage, `porta_now()`, `Asia/Jerusalem`) | `lib/core/time/clock.dart`; proposal (`porta_now`) | Lior | K3, K5, K6 | Device-local clock returned; server `porta_private.porta_now()` in PR #127 | canary vector only |

## 2. Known incompatibilities to resolve (from the 19 Dec audit)

| Id | Contract | Problem | Owner decides | Adapts |
|---|---|---|---|---|
| C1 | K9/K5 | Local seed ids (`'gate-main'`) are not UUIDs; P-F04 rejects non-UUID `gateId` | Lior | seed |
| C2 | K8/K6 | Local activity `requestId` is 32-hex; P-F04 requires UUID v4 | Daniel | Avishag |
| C3 | K8 | Idempotency key: architecture doc and P-F02 E-04 (payload hash) vs D-66/D-67 (normalised 32-hex, no hash) | Lior | Daniel |
| C5 | K2/K5 | `GateRepository.listActiveGates({communityId})` client-supplied vs D-67 server-derived community | Lior | Daniel |
| C6 | K1/K2 | `users` table with role vs `profiles` + `community_members`; P-F04 lock order depends on it | Lior | Daniel |
| C7 | K1 | Full name 1–80 UTF-16 units (app) vs 2–80 code points (proposal). **Resolved 21 Dec 2026 (PD, after the first review of PR #127):** the database copies the app rule, 1–80 characters after trim | Lior | — |
| C8 | K3/K7 | Text length: `runes` (P-F02) vs UTF-16 (P-F06); trim set undefined (D-71) | Lior | Daniel, Lior |
| C9 | K3/K9 | Enum casing: Dart camelCase `.name` vs SQL UPPER_CASE; no mapper. **Rule fixed in §6.2 (#77):** the Dart name is the SQL value in lower case; the mapper is written with #82 | Lior | all |
| C10 | K13 | `SystemClock.now()` device-local; one-time windows inclusive vs recurring exclusive; ISO weekday vs Postgres `dow` | Daniel | — |
| C11 | K4/K3 | Local P-F03 creates invitations lazily on read; contract creates them in P-F02's create transaction | Daniel + Avishag | Avishag |
| C12 | K4 | Plaintext owner link stored on device; D-65 requires Vault + owner-only `link_for` | Avishag | Avishag |
| C13 | K10/K4 | Invite host hard-coded `https://porta.example/i/`; D-68 Firebase Hosting URL; no config name | Lior | Avishag |
| C14 | K6 | Local events never set `invitationId`; E-08 keys need it | Avishag | Avishag |
| C15 | K5/K6 | P-F05 contains its own simplified gate decision duplicating P-F04's table | Daniel | Avishag |
| C16 | K6 | Global notification switch on device vs `profiles` (D-66); no E-09 contract | Avishag | Avishag |
| C18 | K11 | Three error-code styles; membership failures reuse `permission-not-allowed`. **Resolved in §6.1 (#77):** one failure-code style (hyphenated lower case, message equals `AppFailure.code`); the upper-case P-F04 reason codes are decision results, not failures; `permission-not-allowed` stays the single membership refusal | Lior | all |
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
5. Parallel: P-F02 RPCs (Daniel) · `create_invitation`/`link_for` (Avishag, after O-8) · P-F01 Supabase adapter (Lior) · P-F06 Gemini (Lior, no Supabase dependency).
6. P-F04 `request_gate_open` (Daniel) → P-F05 server reads and push (Avishag) → guest page (Daniel).

## 5. Shared-schema names (INF #75, PR #127)

Status: proposed with PR #127. porta-feature-engineer replied `AGREE a5773ef2eb720289f06db65faa1184fee9cbeea5` for what it consumes (Orca, 21 Dec 2026); the first independent review then settled the points below (bounds 1–80, `NONE` mapping, no anonymous `health_check()`), and the FE re-confirms at the head of this PR. Owner: Lior (SE implements). Consumers: P-F01 adapter (#82), INF.1 connectivity (#107), every feature RPC. Source of truth for behaviour: `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §2–§3, D-67, D-71; this section only fixes names, shapes and casing. Additive changes follow §3 above.

### 5.1 Tables (schema `public`; RLS enabled, no policy, no privilege for `anon` and `authenticated`)

| Table | Columns (name type null) | Notes |
|---|---|---|
| `profiles` | `id uuid` = `auth.users.id` = `auth.uid()`; `full_name text` (trimmed, 1–80 characters, the app rule); `active_community_id uuid null`; `created_at timestamptz` | Row created by the sign-up trigger from `raw_user_meta_data->>'full_name'` only (SB-19). `(active_community_id, id)` references `community_members (community_id, user_id)` |
| `communities` | `id uuid`; `name text`; `time_zone text` (IANA, validated); `join_code text` (`^[A-Z0-9]{10,12}$`, unique, never returned to a client); `created_at` | Written by the setup script only |
| `community_members` | `community_id uuid`; `user_id uuid`; `role text`; `status text`; `requested_at timestamptz`; `decided_by uuid null`; `decided_at timestamptz null`; PK `(community_id, user_id)` | Feature tables must not write it |
| `gates` | `id uuid`; `community_id uuid`; `name text` (2–40, unique per community, case-insensitive); `is_active boolean`; `created_at` | Written by the setup script only |

Feature tables reference these by foreign key (D-57); none of them may add a client privilege or policy on them.

### 5.2 Enums (stored as `text` with a CHECK; SQL casing is UPPER_CASE, the Dart mapping is #77)

| Name | Values |
|---|---|
| `community_members.role` | `RESIDENT`, `ADMIN` |
| `community_members.status` | `PENDING`, `APPROVED`, `REJECTED`, `REMOVED` |
| `get_my_session().membership_status` | the four above plus `NONE` (no active membership; never stored) |

### 5.3 Helpers (schema `porta_private`; executable by no client role; no client USAGE on the schema)

| Signature | Behaviour |
|---|---|
| composite type `porta_private.membership (user_id uuid, community_id uuid, role text, membership_status text)` | return shape of the three helpers |
| `current_member() returns setof membership` | zero rows when `auth.uid()` has no active membership (or no session); otherwise the row with its status; never raises; never an authorisation check |
| `require_approved_member() returns membership` | the row if `membership_status = 'APPROVED'`; else raises `permission-not-allowed`. First statement of every feature RPC; owner and community come only from it |
| `require_admin() returns membership` | as above and `role = 'ADMIN'`; else raises `permission-not-allowed` |
| `porta_now() returns timestamptz` | `clock_timestamp()`; the only time source for server-written columns |

The "active membership" is the one `profiles.active_community_id` names (SB-17).

### 5.4 `porta_private.normalise_request_key(p_key text) returns text` (SB-20 B′)

Accepts exactly `^[0-9a-f]{32}$` or the hyphenated 8-4-4-4-12 hex form, any letter case; returns 32 lowercase hex. Anything else, `NULL` included, raises `invalid-request-key`.

### 5.5 Client RPCs (schema `public`; `SECURITY DEFINER`, `search_path=''`; `EXECUTE` for `authenticated` only)

| RPC | Returns | Errors |
|---|---|---|
| `get_my_session()` | one row `(user_id uuid, full_name text, community_id uuid, role text, membership_status text)`; with no active membership `community_id` and `role` are null and `membership_status = 'NONE'`; zero rows only when the caller has no profile or no session. **Adapter mapping (PD decision, 21 Dec 2026): `role` null ⇒ `RESIDENT` (least privilege); `community_id` null ⇒ no community.** | never raises for membership state |
| `get_community_context()` | one row `(id uuid, name text, time_zone text)` of the caller's community; never `join_code` | `permission-not-allowed` |
| `list_active_gates()` | rows `(id uuid, community_id uuid, name text)`, active gates of the caller's community, sorted by `lower(name)`, `name`, `id` | `permission-not-allowed` |

The caller's email is not in any of these: the adapter reads it from the Auth session.

### 5.6 Server failure codes raised by the baseline

All raised as `raise exception '<code>' using errcode = 'P0001'`; the message is the code (SETUP_DECISIONS §4 item 5).

| Code | Raised by |
|---|---|
| `permission-not-allowed` | `require_approved_member()`, `require_admin()` and every RPC that calls them; the single refusal for no membership, `PENDING`, `REJECTED`, `REMOVED`, wrong role |
| `invalid-request-key` | `normalise_request_key()` |
| `invalid-time-zone` | the `communities` time-zone trigger (setup script path only, never reaches a client) |

Sign-up with a missing or out-of-bounds `full_name` fails inside Supabase Auth with a generic database error; it is not distinguishable from other Auth failures, so the adapter validates the name (1–80 characters after trimming, the same rule as the form) before the call; the database never refuses a value the form accepts (C7 resolved).

### 5.7 Not in this baseline

`join_community`, `cancel_join`, `list_pending_members`, `decide_member` and the membership transition trigger (SB-23 open); seed with fixed UUIDs (#76); error-code registry and Dart mapping (#77); rate limiting. No anonymous `health_check()` RPC (D-67 SB-18; PD decision, 21 Dec 2026): the app checks connectivity through the Auth health endpoint and reads the community after sign-in through `get_my_session()` / `get_community_context()`.

**Rules for later migrations (K9).** Every new function needs an explicit `grant execute` to the role that calls it (`authenticated` for client RPCs, `service_role` for server-only RPCs); the baseline removes the PostgreSQL and Supabase defaults, so nothing is implicit. A new client RPC adds its signature to the allow-list in `supabase/tests/database/20_baseline_privileges_test.sql` and its caller-state rows in the same PR (this is the tripwire that makes a new RPC visible).

## 6. Error-code and enum registry (INF #77)

Status: proposed with PR "Refs #77" (SQL side). The Dart mapper and its contract test follow with #82 ("Closes #77"). Owner: Lior (SE implements). Consumers: every Supabase adapter (#82, #86, #94). Single machine-readable source: `test/fixtures/error_codes.json` and `test/fixtures/enums.json`; this section is the prose of those files, and the fixtures win if they disagree. Rows for Daniel's and Avishag's features are theirs (D-57): their namespaces are reserved below and their codes are added with their schema (#85, #92).

### 6.1 Failure codes (K11, resolves C18)

| Rule | Value |
|---|---|
| Style | one style: lower-case words joined by hyphens, `<feature>-<reason>` (`permission-not-allowed`); the same string is the server failure message and `AppFailure.code`. No rename was needed: every code the baseline raises already follows it, and examples written in upper case elsewhere (`PERMISSION_NOT_ALLOWED`) are not used |
| Server raise | `raise exception '<code>' using errcode = 'P0001'`; the message is exactly the code (SETUP_DECISIONS §4 item 5); no format arguments, no hint or detail the client must parse |
| SQLSTATE | `P0001` for every registry failure |
| HTTP surface (PostgREST) | status 400, body `{"code":"P0001","message":"<code>","details":null,"hint":null}`; the client reads `PostgrestException.code == 'P0001'` and `message` |
| Anything else | a `P0001` message that is not in the registry, or any other SQLSTATE, is not a registry failure: the adapter maps it to its `<feature>-unavailable` failure and keeps the text in `AppFailure.detail` only |
| Reason codes | the upper-case guest reason codes of P-F04 §8.2 (`GATE_INACTIVE`, `RATE_LIMITED`, `INVALID_LINK`, …) are decision results returned as data to the guest page, not failures; P-F04 (Daniel) registers them there, not here |

| Code | Status | Raised by / created by | Meaning | Owner |
|---|---|---|---|---|
| `permission-not-allowed` | raised | `porta_private.require_approved_member()`, `require_admin()` and every RPC that calls them | caller has no approved membership or is not an admin; the single refusal | Lior (shared helpers); P-F02 reuses the string |
| `invalid-request-key` | raised | `porta_private.normalise_request_key()` | request id / idempotency key is NULL or not 32 hex characters | Lior |
| `invalid-time-zone` | raised | `communities` time-zone trigger | invalid IANA zone; setup-script path only, never reaches a client | Lior |
| `auth-invalid-credentials`, `auth-email-already-used`, `auth-invalid-input`, `auth-unavailable` | client | created in the P-F01 adapter from Supabase Auth answers and form validation | sign-in, sign-up and validation failures | Lior (P-F01) |
| `draft-storage` | client | the AI draft store on the device | draft could not be stored or read | Lior (P-F06) |

Reserved namespaces (rows added with the owner's schema): `permission-`, `gate-` (Daniel; #85), `invitation-`, `activity-`, `notification-` (Avishag; #92), `community-` (P-F01.3, join and decide), `rate-` (rate-limit infrastructure), `ai-` (P-F06 quota and kill switch). The codes of those features that already exist in the local app (`permission-invalid`, `invitation-not-owner`, `activity-unavailable`, …) are listed in the fixture notes only; their server side is confirmed by their owners.

A new server code needs, in the same PR: its row here and in `error_codes.json`, the literal in the `91_` pgTAP test, and a pgTAP case that raises it. The test fails when a function raises a code that is not registered, uses another form of `raise` (a format string, another SQLSTATE), or a registered code is no longer raised.

### 6.2 Enums (K9, resolves the casing part of C9)

| Enum | SQL (text with CHECK) | Values (SQL → Dart `.name`) |
|---|---|---|
| role | `community_members.role` | `RESIDENT` → `resident`, `ADMIN` → `admin` (`UserRole`) |
| membership status (stored) | `community_members.status` | `PENDING` → `pending`, `APPROVED` → `approved`, `REJECTED` → `rejected`, `REMOVED` → `removed` |
| membership status (session) | `get_my_session().membership_status` | the four above plus `NONE` → `none` (no active membership; never stored) (`MembershipStatus`) |

Rule: the Dart name is the SQL value in lower case; an unknown wire value is an adapter error, never a silent default. `get_my_session()` returns `role` null without an active membership; the adapter maps it to `resident` (§5.5). There is no gate-state enum: `gates.is_active` is a boolean (D-67). Enums of P-F02..P-F05 are added with their schema.

### 6.3 Tests

`supabase/tests/database/91_error_enum_registry_contract_test.sql` (SQL side: scans the source of every function in `public` and `porta_private` for `raise`, compares the stored CHECK values and the session value `NONE`); `test/contracts/error_registry_contract_test.dart` (fixture shape, and that the SQL test repeats exactly the fixture's raised codes and enum values, so the two cannot drift). The Dart mapper test against the same fixtures is part of #82.