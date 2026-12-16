# Supabase shared schema: proposal, dependencies, conflicts and management access

> **Status: Proposed.** Every item below is a recommendation by the CTO agent (Paperclip, Lior Co.) for Lior. Nothing here is decided, and nothing is recorded as `Confirmed`. Lior answers each `SB-xx` item. The PM records the answers in `docs/decisions/DECISION_LOG.md` in a separate PR.
>
> Written 16 Dec 2026 (LIO-85, scope expansion released by the CEO on Lior's authorisation, LIO-103). It is the second half of the LIO-85 brief. The first half is `SUPABASE_SETUP_DECISIONS.md` (PR #28, decisions SB-01 to SB-15). This document continues the numbering at **SB-16**. Where it says "PR #28 §n", it means that document.
>
> **What this PR does not do.** It creates no Supabase project, applies no remote change, changes no project setting, and requests or exposes no privileged credential. It writes **no migration** and **no P-F02 to P-F05 table** (D-57). It changes no file owned by Daniel, Avishag or Lior. The SQL below is a **proposal for review**, not a migration; the shared-table migrations are written after Lior reviews it (D-57: Lior's team owns them).

## Contents

1. [Decisions for Lior at a glance](#1-decisions-for-lior-at-a-glance)
2. [Shared tables: definitions, keys, constraints, RLS and grants](#2-shared-tables-definitions-keys-constraints-rls-and-grants)
3. [The state machine for membership](#3-the-state-machine-for-membership)
4. [The ID format question: options and impact](#4-the-id-format-question-options-and-impact)
5. [Dependency analysis and migration order](#5-dependency-analysis-and-migration-order)
6. [Conflict list against merged work and PRDs](#6-conflict-list-against-merged-work-and-prds)
7. [Items kept open, awaiting owners (D-57)](#7-items-kept-open-awaiting-owners-d-57)
8. [Configuration and access for the future Supabase management agent](#8-configuration-and-access-for-the-future-supabase-management-agent)
9. [Related work in flight](#9-related-work-in-flight)
10. [Tests this proposal needs](#10-tests-this-proposal-needs)

---

## 1. Decisions for Lior at a glance

| ID | Decision | Recommendation | Blocks | § |
|---|---|---|---|---|
| SB-16 | Split of the user record | Follow Lior's direction: `profiles` (name, id), `communities`, `community_members` (role, status, who and when). `gates` is the fourth shared table. The app's `AppUser` stays one object, built by the adapter | The shared migrations, the P-F01 adapter | 2 |
| SB-17 | Which community is "the" community when a user has several memberships | Keep the schema multi-community. Add a nullable `profiles.active_community_id` with a **composite foreign key** to the user's own membership. Every RPC derives the community from it through `porta_private.current_member()`, never from a parameter | Server `CommunityContext`, every feature RPC | 2.4 |
| SB-18 | Access to the shared tables | RLS **enabled** on all four. **No** table privileges for `anon` and `authenticated` (PR #28 SB-08). Reads and writes go through RPCs. Direct `select` with column grants is the alternative | The shared migrations | 2.5 |
| SB-19 | What the sign-up trigger may write | Only `profiles.id` and `full_name`. Never a role, a community or a status. Any value in user metadata other than `full_name` is ignored | P-F01 sign-up | 2.2 |
| SB-20 | Format of app-generated request keys and local IDs | **Option B′:** keep `newClientRequestId()` (128-bit hex); the server RPCs **accept hex or a hyphenated UUID** and store one canonical form (32 lowercase hex, `text`). Switching the generator to UUID v4 text later then needs no server change | Every create RPC (P-F02, P-F03), PR #28 SB-10 | 4 |
| SB-21 | How membership changes are tested for concurrency | pgTAP runs in one session, so two-session tests (two admins, two joins) need a small shell harness in the first backend PR | Shared RPC tests | 10 |
| SB-22 | Whether the future management agent gets any remote access | **Not in Sprint 02.** The agent prepares files and commands; Lior runs them (PR #28 SB-13). The agent gets only the public values. A scoped role is considered later | Management agent setup | 8 |

---

## 2. Shared tables: definitions, keys, constraints, RLS and grants

### 2.1 Principles (Lior's direction, with the PR #28 privilege model)

1. **`auth.users.id` (a UUID) is the user identifier.** `AppUser.id` is `auth.uid()` as lowercase text (PR #28 SB-07).
2. **Four shared tables:** `profiles`, `communities`, `community_members`, `gates`. Feature tables (permissions, invitations, access events, notification settings) are **not** defined here (D-57).
3. **RLS on every application-exposed table.** Here: `enable row level security` on all four, with no policy for `anon` and `authenticated` (deny by default). `FORCE ROW LEVEL SECURITY` is **not** proposed: the `SECURITY DEFINER` RPCs run as the table owner, and a forced policy would also bind them. Whether `postgres` bypasses RLS on the hosted project is checked at setup (add it to the pgTAP smoke test). The PR #28 privilege baseline applies on top: `anon` and `authenticated` get no table privileges.
4. **Least privilege.** RPCs are `SECURITY DEFINER`, `SET search_path = ''`, owned by `postgres`, with `REVOKE EXECUTE … FROM PUBLIC, anon` (PR #28 §5, rules 1 to 5). The owner and the community come from `auth.uid()` and `porta_private.current_member()`, never from a parameter.
5. **Sensitive operations server-side:** joining a community, deciding on a join request, reading the join code. Nothing is decided by the client.
6. **Atomic transactions** for related operations: one RPC does one state change and its audit columns in one transaction, with row locks where two callers could race (§3).
7. **UUID-based idempotency where it applies.** The shared state changes are idempotent **by construction** (§3: the primary key and the transition rules), so they need no request key. Request keys apply to the *creates* of feature entities (permission, invitation, gate opening). Their format is §4.
8. **pgTAP coverage** for authorisation, integrity and concurrency (§10).

**Time.** Columns the server writes use `porta_private.porta_now()` (PR #28 §10, the test clock) and not `now()`.

### 2.2 `profiles`

One row per Supabase Auth user. Holds only what is about the person, nothing about a community.

```sql
create table public.profiles (
  id                  uuid primary key references auth.users (id) on delete cascade,
  full_name           text        not null
                      check (char_length(btrim(full_name)) between 2 and 80),
  active_community_id uuid        null,
  created_at          timestamptz not null default porta_private.porta_now(),
  -- the composite foreign key to community_members is added after that table exists (§5, step 3)
  constraint profiles_full_name_trimmed check (full_name = btrim(full_name))
);
alter table public.profiles enable row level security;
```

- **Name bounds.** The PRD (FR-01) gives no bounds for the full name. 2 to 80 is a proposal; the migration copies whatever bounds the app validator uses, so a value the form accepts is never refused by the database.
- **No `email` column.** `auth.users.email` is the source. The adapter reads it from the session (`session.user.email`). **Open:** if S-08 (the pending list) must show an email address to the administrator, add a read-only copy written by the trigger and returned only by the admin RPC. P-F01 line 226 describes S-08 without naming the fields; Lior decides.
- **Creation:** a trigger `after insert on auth.users`, `SECURITY DEFINER`, `SET search_path = ''`, inserts `(id, full_name)` with `full_name` taken from `raw_user_meta_data->>'full_name'`, trimmed. There is no sign-up RPC: `supabase.auth.signUp` goes to Auth and the trigger runs inside it. The adapter validates the name before the call, as `LocalAuthRepository` does today. If a client bypasses the adapter with a missing or out-of-bounds name, the trigger raises and Auth returns a generic "Database error saving new user" (the backstop, test 2). **SB-19:** the trigger reads nothing else from metadata. A crafted `data: {role: 'ADMIN', community_id: …}` in `signUp` therefore has no effect (this is AC-14.19's server-side twin). The trigger must stay trivial: if it raises, sign-up fails for everyone.
- **RLS policies:** none for `anon` and `authenticated` (deny by default). With SB-18 option B (below), one policy: `select` where `id = auth.uid()`.
- **Grants:** none. A user reads their own profile through `get_my_session()` (§2.6).
- **Account deletion (NFR-10)** is later. `on delete cascade` from `auth.users` is the right start for `profiles`, but the feature tables' foreign keys to `profiles` decide what happens to their rows. That rule belongs to the feature owners (§7).

### 2.3 `communities`

```sql
create table public.communities (
  id         uuid primary key default gen_random_uuid(),
  name       text        not null check (char_length(btrim(name)) between 2 and 80),
  time_zone  text        not null,                -- IANA name, for example 'Asia/Jerusalem' (E-01 timeZone)
  join_code  text        not null unique
             check (join_code ~ '^[A-Z0-9]{6,12}$'),
  created_at timestamptz not null default porta_private.porta_now()
);
alter table public.communities enable row level security;
```

- **Written only by the setup script** (A-11, FR-04): Lior's migration or SQL run. No RPC creates or edits a community (self-service creation is out of scope, P-F01 line 132).
- **`time_zone` validation:** a `before insert or update` trigger rejects a value not in `pg_timezone_names`. A `CHECK` cannot query a view. PR #28 check O-7 (time-zone canary) covers the database's tz data.
- **`join_code`:** shape and alphabet are a proposal (P-F01 does not fix them). The code is not secret enough to hash (the administrator must show it to new residents), so it is stored as text and **never granted to a client**. The join RPC compares it; an admin RPC returns it. Brute-force protection is NFR-06 and belongs to the later join feature (§7). **Open (Lior, P-F01 owner):** hash the code and show it once at creation instead.
- **Read:** `get_community_context()` (§2.6) returns `id`, `name`, `time_zone` to approved members. It never returns `join_code`.

### 2.4 `community_members`

```sql
create table public.community_members (
  community_id uuid not null references public.communities (id) on delete restrict,
  user_id      uuid not null references public.profiles (id)    on delete cascade,
  role         text not null default 'RESIDENT' check (role in ('RESIDENT', 'ADMIN')),
  status       text not null default 'PENDING'
               check (status in ('PENDING', 'APPROVED', 'REJECTED', 'REMOVED')),
  requested_at timestamptz not null default porta_private.porta_now(),
  decided_by   uuid        null references public.profiles (id) on delete set null,
  decided_at   timestamptz null,
  primary key (community_id, user_id),
  constraint members_decision_consistent check (
    (status = 'PENDING' and decided_at is null and decided_by is null)
    or (status <> 'PENDING' and decided_at is not null)
  )   -- 'decided_by is not null' for APPROVED/REJECTED is enforced by decide_member and the transition trigger (§3), not here
);
create index community_members_user_idx on public.community_members (user_id);
alter table public.community_members enable row level security;

alter table public.profiles
  add constraint profiles_active_membership_fk
  foreign key (active_community_id, id)
  references public.community_members (community_id, user_id)
  on delete set null (active_community_id);   -- column list needs PostgreSQL 15 or later
```

- **Multiple communities per user:** the primary key is `(community_id, user_id)`, so the schema allows many. **No UI for it now** (P-F01 line 132 keeps multi-community out of the app).
- **"No membership" (`NONE`)** is the absence of a row. The app's `MembershipStatus.none` is built by the adapter when `current_member()` finds nothing.
- **Role.** `ADMIN` is set only by the setup script (D-31: nobody can make anyone an administrator in the app). **No RPC writes `role`**; a pgTAP test lists every function that updates the table and asserts none touches `role` (§10).
- **Who and when (FR-05, NFR-20):** `decided_by`, `decided_at`. `REMOVED` is set by the setup script; its `decided_by` may be null, which the check allows.
- **Active community (SB-17).** Options:
  - *A: a partial unique index* allowing only one live membership per user (`unique (user_id) where status in ('PENDING','APPROVED')`). Simple, but it blocks the multi-community schema Lior wants, and removing it later is a migration.
  - *B (recommended): `profiles.active_community_id`* with the composite foreign key above. The database guarantees the active community is one of the user's own memberships (`MATCH SIMPLE`: a null value skips the check, so a user with no active community is allowed). `join` and `approve` set it when the user has none. `current_member()` reads the active membership and returns `(user_id, community_id, role, status)`; this is the helper PR #28 §4 already names.
  - *C: the client sends a community ID on every RPC*, and each RPC checks membership. Most explicit for a future switcher, but it puts a client-chosen community into every signature and every test, which PR #28 SB-08 rule 3 avoids.
- **What happens to `active_community_id`.** Deleting a membership row (for example `cancel_join`) sets the pointer to null (`on delete set null (active_community_id)`; without it the foreign key blocks the delete, reproduced by the QA review on PostgreSQL 17). On `REJECTED` and `REMOVED` the row stays, so the pointer stays: `current_member()` then returns the **status** (`REJECTED`, `REMOVED`) and not "no membership", which is how the app shows the matching state screen and how requests return `SUSPENDED`.
- **The cycle.** `profiles` and `community_members` reference each other. The migration creates `profiles`, then `community_members`, then adds the foreign key (§5).
- **RLS policies:** none for `anon` and `authenticated`. With SB-18 option B: a user selects their own rows; an approved administrator selects the rows of their own community.

### 2.5 `gates` and the access model (SB-18)

```sql
create table public.gates (
  id           uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities (id) on delete restrict,
  name         text not null check (char_length(name) between 2 and 40 and name = btrim(name)),
  is_active    boolean not null default true,
  created_at   timestamptz not null default porta_private.porta_now()
);
create unique index gates_community_name_uq on public.gates (community_id, lower(name));
alter table public.gates enable row level security;
```

- **Rules from FR-04:** name 2 to 40 characters, unique per community, active flag. Created by the setup script only.
- **Why `restrict` on `communities`:** deleting a community must never silently delete its gates, permissions or history.
- **Access model (SB-18).**
  - *Option A (recommended):* RLS enabled, **no table privileges**, everything through RPCs: `list_active_gates()`, `get_community_context()`, `get_my_session()`, `join_community(code)`, `cancel_join()`, `list_pending_members()`, `decide_member(user_id, decision)`. Consistent with PR #28 SB-08 and with the rule that columns (`join_code`) cannot be protected by RLS alone. One test shape for every table.
  - *Option B:* direct `select` for `authenticated` with **column-level grants** (never `join_code`) and policies for the intended rows. This keeps `GateRepository.listActiveGates` as a plain `select` (`BACKEND_ARCHITECTURE.md:1745`) and is easy for PostgREST, but it creates a second access pattern and a column list that every later migration must keep in step.
  - Either way, **writes are never granted**.

### 2.6 RPCs of the shared layer (names are proposals)

| RPC | Caller | Effect |
|---|---|---|
| `get_my_session()` | any signed-in user | Returns `(user_id, full_name, community_id, role, membership_status)` from `profiles` and the active membership. Status is `NONE` when there is no row |
| `get_community_context()` | approved member | Returns `(id, name, time_zone)` for the active community. This is the server `CommunityContext` (P-F02 PD-F02-20). Raises `community-unavailable` otherwise |
| `list_active_gates()` | approved member | The active gates of the active community, sorted by name (`GateRepository.listActiveGates`) |
| `join_community(p_code)` | any signed-in user | Finds the community by `join_code`, inserts `PENDING` (or returns the existing row), sets `active_community_id` if null. Unknown code → `community-code-not-found`. Rate limit: §7 |
| `cancel_join()` | the pending user | Deletes their own `PENDING` row |
| `list_pending_members()` | approved admin | Pending rows of the admin's community |
| `decide_member(p_user_id, p_decision)` | approved admin | `APPROVED` or `REJECTED`; sets `decided_by = auth.uid()`, `decided_at` |
| `porta_private.current_member()` | other RPCs only (not executable by clients) | The server `CommunityContext` helper of PR #28 §4 |

`join`, `cancel` and `decide` are **not** in the 15 Dec slice (P-F01 line 128). The list shows what the shared layer will contain; the migrations for `join_community`, `cancel_join`, `list_pending_members` and `decide_member` can wait for the sprint that builds FR-02 and FR-05.

---

## 3. The state machine for membership

| From | To | Who, through what | Rules |
|---|---|---|---|
| (no row) | `PENDING` | The user, `join_community` | Code must exist. The primary key makes a second call return the existing row (idempotent) |
| `PENDING` | `APPROVED` or `REJECTED` | An approved admin of **the same community**, `decide_member` | Locks the target row (`select … for update`). If the status is no longer `PENDING`, the same decision returns the current state (idempotent) and a different decision raises `membership-not-pending` |
| `REJECTED` | `PENDING` | The user, `join_community` again | Clears `decided_by` and `decided_at` (FR-05: may re-apply) |
| `PENDING` | (no row) | The user, `cancel_join` | Deletes the row |
| any | `REMOVED` | The setup script only | Not reachable from any RPC. Requests then return `SUSPENDED` (FR-05) |
| `APPROVED`, `REMOVED` | `PENDING` | **Nobody** | Not allowed: a removed user cannot re-apply through the app |

A `before update` trigger on `community_members` **enforces this table** whatever the caller, so a future RPC with a bug cannot make an illegal move. The trigger also rejects any change to `role`, `community_id` or `user_id`. It also requires `decided_by is not null` for `APPROVED` and `REJECTED` (only `REMOVED` may have a null, set by the setup script). That rule is not a `CHECK`, because `on delete set null` on `decided_by` would otherwise block deleting an administrator's profile.

---

## 4. The ID format question: options and impact

### 4.1 Facts

- `newClientRequestId()` (`lib/core/ids/request_id.dart:5-14`) returns **32 lowercase hex characters** (128 random bits), not a hyphenated UUID. `test/core/request_id_test.dart:6-10` asserts exactly `^[0-9a-f]{32}$`.
- It is used for: local user IDs (`local_auth_repository.dart:79`), the P-F02 request key and draft IDs (`create_permission_controller.dart:77-81`, `:363`; `draft_editor_controller.dart:459`), local permission, invitation and event IDs (`local_permission_repository.dart:279`, `local_invitation_repository.dart:101`, `local_access_event_store.dart:85, 94, 114`), and, outside its purpose, as the password salt (`password_hasher.dart:28`).
- The **guest page** (P-F04) is different: its `requestId` and `gateId` **must be UUIDs**, otherwise HTTP 400 (FD-04.04 line 132, FD-04.17 line 145, AC-07.16 line 255, AC-08.28 line 292, interface table line 387). The page generates a UUID v4 in the browser. The PRDs of P-F02, P-F03, P-F05 and P-F06 name no ID format (checked with a search for "uuid").
- PostgreSQL's `uuid` type **accepts the 32-digit form without hyphens** and prints it back **with hyphens**. So a hex key stored as `uuid` comes back in a different string form. That matters because `_findConverted()` (`create_permission_controller.dart:444-452`) compares strings (PR #28 §7).
- Server-created entity IDs (permission, invitation, event, gate, community) can be `uuid` with `gen_random_uuid()`. The app treats `Permission.id` and the others as opaque `String`s, so hyphens or not does not change any screen.

### 4.2 Options

| Option | What changes | Pros | Cons |
|---|---|---|---|
| **A. Switch the shared generator to UUID v4 text** | `request_id.dart` (Lior's shared code) returns `xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx`; update `request_id_test.dart` | One format everywhere, matches the P-F04 page and Lior's wording | Touches shared code and its test. Hex drafts already saved on devices (`permission_draft.dart:22`) stay hex and need a fallback anyway. The password salt must get its own generator (`password_hasher.dart:28`). Gains nothing security-wise (32 random hex characters carry 128 random bits and a v4 UUID carries 122, since 6 bits are fixed) |
| **B. Accept 128-bit hex as equivalent** (PR #28 SB-10) | Nothing in the app. Server stores `text` with a 32-hex check | No shared-code change | The check rejects a hyphenated UUID, so Option A later breaks the server |
| **C. Map at the adapter** | The adapter inserts hyphens when sending and strips them when reading; server column `uuid` | Server type is a true `uuid`; indexes smaller | Every adapter needs the mapping and a test; a missed read mapping breaks `_findConverted()` silently; version bits are not v4, which looks like a v4 but is not |
| **B′ (recommended): accept both, store one canonical form** | `porta_private.normalise_request_key(text)` lowercases its input, accepts **exactly two shapes** (`^[0-9a-f]{32}$` and `^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`), strips the hyphens, and the RPC stores the 32-hex text in the unique key. Uppercase is accepted (lowercased); hyphens in any other position are rejected | Works today with hex, works after Option A with no server change, no adapter mapping, `_findConverted()` unchanged | The check is slightly wider than Option B; one helper function to write and test |

**Recommendation: B′.** It satisfies "UUID-based idempotency for applicable requests" without a shared-code change, and keeps Option A open as a later, separate, small PR. If Lior prefers one visible format now, choose A and keep B′'s server side as is.

### 4.3 Impact on P-F02 to P-F05 (per option)

| Feature | A (generator → UUID) | B (hex only) | C (map at adapter) | B′ (both accepted) |
|---|---|---|---|---|
| **P-F02** create key and drafts (FD-02.16, PD-F02-12) | Key is a UUID. Old hex drafts need the server to accept hex too, so B′ is needed anyway | Unchanged | Mapper converts the draft ID both ways | Unchanged; works with either generator |
| **P-F03** invitation `permission_id` replay (PR #28 §7) | `create_invitation` is keyed by `permission_id` (a server `uuid`); no change | Same | Same | Same |
| **P-F04** `gate-open` `requestId`, `gateId` | Page already sends UUIDs. If the signed-in twin (S-11, `channel = APP`) reuses the app generator, A makes it valid; hex would be a 400 | The signed-in twin must generate its own UUID | Mapper adds hyphens | The twin may send either; the function should keep its strict UUID check (FD-04.17) for the anonymous page |
| **P-F05** event IDs, `requestId` on `AccessEvent` (`access_event.dart:137`) | Local events become UUID-shaped | Local events stay hex (never sent to the server) | Not needed | Not needed |

---

## 5. Dependency analysis and migration order

### 5.1 What depends on each choice

| Choice | Contracts, local IDs and PRD statements that depend on it |
|---|---|
| **User ID = `auth.uid()`** (SB-07) | `AppUser.id` (`app_user.dart:43`); local user IDs `local_auth_repository.dart:79` and seed `local_seed.dart:95, 104`; `Permission.residentId` (`permission.dart:169`) and the unique key (resident, request key) of FD-02.16; P-F03 owner and P-F04 owner resolution (invitation → permission → resident); P-F05 event recipient; P-F01 E-02 (line 244), AC-14.13, AC-14.19 |
| **Profile / membership split** (SB-16) | P-F01 E-01 and E-02 (lines 243 to 244), FR-02 and FR-05 (lines 143, 146), S-08; `AppUser` fields `role`, `membershipStatus`, `communityId` (`app_user.dart:52-58`); every feature's "approved resident" check (PR #28 `current_member()`) |
| **Community ID as `uuid`** | `AppUser.communityId`; `CommunityInfo.id` (`community_context.dart`); `Gate.communityId`; seed `local_seed.dart:81`; P-F02 PD-F02-20 and E-01 read (line 360) |
| **Active community rule** (SB-17) | `CommunityContext.current()` (`community_context.dart:26`); PR #28 `current_member()`; every RPC that writes a feature row for a community |
| **Gate ID as `uuid`** | P-F04 `gateId` must be a UUID (lines 145, 255); `Gate.id`; P-F02 form gate selection and the payload field; seed `local_seed.dart:87` |
| **Request-key format** (SB-20) | P-F02 FD-02.16 (line 153), PD-F02-12; PR #28 SB-10; P-F04 `requestId` (lines 132, 145); `create_permission_controller.dart:77-81, 363, 444-452`; `request_id_test.dart`; `permission_draft.dart:22` |
| **Access model** (SB-18) | `BACKEND_ARCHITECTURE.md:1745` (`GateRepository` as `select`), PR #28 SB-08, all pgTAP privilege tests |

### 5.2 Migration order

Everything before step 1 is the first backend PR of PR #28 §10 (harness, schemas, privilege baseline, `porta_now()`). Shared migrations follow, written by Lior's team after this proposal is reviewed (D-57).

| Step | Migration | Depends on |
|---|---|---|
| 0 | Harness: `porta_private`, `porta_now()`, default-privilege baseline, pgTAP smoke test | PR #28 §10 |
| 1 | `profiles` (without the active-community column's foreign key) and the `auth.users` trigger | 0 |
| 2 | `communities` (with the time-zone trigger), `gates` | 0 |
| 3 | `community_members`, then the `profiles.active_community_id` foreign key, the transition trigger | 1, 2 |
| 4 | `porta_private.current_member()`, then `get_my_session()`, `get_community_context()`, `list_active_gates()` | 3 |
| 5 | Hosted seed by Lior's SQL run: one community, one gate, one administrator (A-11). Local `supabase/seed.sql` uses fixed UUIDs | 4 |
| 6 | `join_community`, `cancel_join`, `list_pending_members`, `decide_member` (FR-02, FR-05; not in the 15 Dec slice) | 4 |
| 7 | Feature migrations: P-F02, P-F04 (Daniel), P-F03, P-F05 (Avishag). Their foreign keys point at `profiles`, `communities`, `gates` | 4 (and 6 for real membership) |

The first app-side use is the P-F01 adapter after step 4, plus step 5 for data.

---

## 6. Conflict list against merged work and PRDs

Each row reports a conflict and options. **None is resolved in the owners' files** by this PR.

| # | Where | What conflicts | Options | Owner |
|---|---|---|---|---|
| K-01 | `lib/core/ids/request_id.dart:5-14`; `test/core/request_id_test.dart:6-10` | Returns 32 hex, not a UUID. Lior's "UUID-based idempotency" and "Auth UUID as user ID" suggest UUID text | §4: A, B, C or B′ (recommended) | Lior (shared code) |
| K-02 | `lib/features/auth/data/local/local_auth_repository.dart:79` | Local user IDs are hex; `auth.uid()` is a hyphenated UUID. `local_session_store.dart` keeps the user ID across restarts, so a build switched from local to Supabase finds a hex ID in secure storage | Clear the stored session when `BackendKind` changes (add to the SB-06 swap, PR #28 §4); keep local IDs local | Lior (P-F01) |
| K-03 | `lib/core/local_seed/local_seed.dart:81, 87, 95, 104` | Seed IDs are `'community-demo'`, `'gate-main'`, `'user-resident'`, `'user-admin'`. None is a UUID, so none can be a server key; the P-F04 page requires a UUID `gateId` | Keep the local seed as is; write a **separate** server seed with fixed UUIDs in `supabase/seed.sql`; never share IDs between them. A search found no use of these strings in `lib/` outside the seed | Lior |
| K-04 | `lib/features/auth/domain/app_user.dart:43-58` | One `AppUser` carries `role`, `membershipStatus` and `communityId`. The proposed schema splits them into `profiles` and `community_members` | Keep `AppUser` unchanged; the adapter builds it from `get_my_session()`. No domain change | Lior |
| K-05 | `docs/features/P-F01-authentication.md:243-244` (E-01, E-02) | E-02 lists user, role, community, status and `decidedBy`/`decidedAt` as one entity; E-01 lists `joinCode` | Reword E-02 as "profile + membership", or keep E-02 as the app-level view and add a note that storage is split | Lior (P-F01 PRD) |
| K-06 | `docs/features/P-F01-authentication.md:132` | "multi-community membership (A-02)" is listed as out of scope; the schema now supports it | Reword to "no multi-community **UI**; the schema allows it" | Lior |
| K-07 | `docs/architecture/BACKEND_ARCHITECTURE.md:1740` | "a trigger that inserts the `users` row (role `RESIDENT`, membership `NONE`)" | With the split: the trigger inserts `profiles` only; membership is the absence of a row. Edit in the next architecture revision | CTO |
| K-08 | `docs/architecture/BACKEND_ARCHITECTURE.md:1745` | `GateRepository.listActiveGates` as a `select` under RLS; PR #28 SB-08 proposes RPC-only | SB-18 option A (RPC) or B (column-granted `select`). The same choice changes the `select` on `users` with RLS `id = auth.uid()` in PR #28 §5 (line 151), which option A removes | CTO, after SB-18 |
| K-15 | PR #28 §4 line 136 and §5 (`current_member()`, `get_community_context`, `membership_status`, `permission-not-allowed`) | This document uses the same names. Differences found in review are corrected here, so there is no conflict left except K-09's `users` → `profiles` | None needed; listed so Lior sees the names are shared | CTO |
| K-09 | PR #28 `SUPABASE_SETUP_DECISIONS.md`, SB-07 row (line 38) and §4 (line 130) | Says "`users` row created by a trigger". With `profiles` it is a `profiles` row. PR #28 is not changed here, so its review stays valid | Fix the wording when Lior answers SB-16 | CTO |
| K-10 | `docs/features/P-F04-guest-access-simulated-gate.md:132, 145, 255, 292, 387`; `lib/features/activity/data/local/local_access_event_store.dart:94`; `access_event.dart:137` | Server `requestId` must be a UUID; the local event store fills `requestId` with a hex ID | The local value never reaches the server; keep `access_events.request_id` as `uuid`. If the signed-in twin (S-11) reuses the app generator, see §4.3 (Option A or a UUID helper) | Daniel (P-F04), Lior |
| K-11 | `docs/features/P-F02-permission-management.md:153` (FD-02.16, PD-F02-12); `create_permission_controller.dart:77-81, 363, 444-452` | The key is the draft ID (hex); FD-02.16 also adds a server-only `create_payload_hash` that PR #28 SB-10 drops | §4 (B′); SB-10 option A. The wording follow-up is already in PR #28 §12 | Daniel |
| K-12 | `lib/features/auth/data/local/password_hasher.dart:28` | The password salt comes from `newClientRequestId()`, a function documented as "not a secret" for request IDs. Changing the generator (Option A) would change the salt format too | Give the hasher its own `Random.secure()` salt helper, in a separate small PR, whatever the option. The store is demo-only (AC-14.15) | Lior |
| K-13 | `lib/features/ai_draft/domain/permission_draft.dart:22`; `draft_editor_controller.dart:459` | Drafts already saved on devices carry hex IDs | B′ accepts them. Option A would need a fallback | Lior (P-F06), Daniel |
| K-14 | `lib/features/community/domain/community_context.dart:26`; P-F02 line 360 | `CommunityContext.current()` assumes one community; Lior's schema allows several | SB-17 option B: the server decides through `current_member()`; the interface does not change | Lior |

---

## 7. Items kept open, awaiting owners (D-57)

Listed so Lior sees them; **not finalised and not written here.** Daniel and Avishag are reviewing proposed answers.

| Item | State | Options already on record |
|---|---|---|
| Q-24 (demo stand-in for `create_invitation`) and Q-25 (token helper and vector) | Awaiting owners (D-57) | PR #28 §8 (SB-11) |
| Invitation-token storage and retrieval (C5) | Awaiting owners (D-57) | PR #28 §6 (SB-09): Vault; owner-only access; HMAC-derived fallback |
| Feature-specific write rules and RLS for permissions, invitations, access events | Awaiting owners (D-57) | PR #28 §5 gives the baseline only. The tables are theirs |
| The shared invitation and activity-event contracts | Awaiting owners (D-57) | None proposed here |
| Notification preferences and device tokens | Awaiting owners (D-57) | None proposed here |
| Guest-page hosting | Awaiting owners (D-57) | None proposed here |
| Join-code rate limit (NFR-06) | Awaiting Lior (P-F01, later sprint) | A per-user attempts table inside `join_community`; per-IP is not available to a signed-in RPC |
| What happens to feature rows when a user is deleted (NFR-10) | Awaiting owners (D-57) | `on delete cascade` vs `set null` vs `restrict` on each feature table's foreign key to `profiles` |

---

## 8. Configuration and access for the future Supabase management agent

**What this section is.** A list, with no values. Lior has already created the Supabase Free project. This PR creates nothing and asks for no credential. "Public" means safe in the app bundle. "Server secret" never leaves the server or Lior's machine. "Human-only" is an action only the dashboard owner can do. Names follow PR #28 §10; PR #26's `config/SERVER_SECRETS.md` is asked to use the same names and to mark them Proposed.

**Recommendation (SB-22).** In Sprint 02 the agent gets **only the public rows**. It prepares migrations, config files and commands. Lior runs everything that needs a secret (PR #28 SB-13). If a remote role is wanted later, the agent would use a **separate account invited to the organisation with the lowest role that can do the task**. Whether the Free plan offers such roles must be checked at setup (PR #28 SB-03); this is **unverified**.

| Item | Class | Needed for | Provisioned by | Where it lives | The agent needs it? |
|---|---|---|---|---|---|
| Project URL (`PORTA_SUPABASE_URL`) | Public | App build, guest page, probes | Lior, from the dashboard | `config/local.json` (git-ignored); the agent's runtime config | Yes |
| Project reference (the id in the URL) | Public identifier | `supabase link` | Lior | `supabase/.temp/` (git-ignored) | Yes, for `link` commands Lior runs |
| Publishable key (`PORTA_SUPABASE_PUBLISHABLE_KEY`, `sb_publishable_…`) | Public | App and guest page | Lior (created with the project) | `config/local.json` (git-ignored) | Yes |
| Legacy `anon` key | Public | Only if SB-05 chooses legacy keys | Lior | Same file | No (deprecated early 2027) |
| Legacy `service_role` key and legacy JWT secret | Server secret, human-only | Exist in every project; the `service_role` key bypasses RLS | Supabase creates them; Lior can disable the legacy keys in the dashboard once SB-05 picks the new keys | Never copied anywhere | **No** |
| Variables the platform injects into Edge Functions (`SUPABASE_URL`, `SUPABASE_DB_URL`, `SUPABASE_PUBLISHABLE_KEYS`, `SUPABASE_SECRET_KEYS`, `SUPABASE_JWKS`, and the legacy `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`) | Mixed (publishable and URL are public; DB URL and secret keys are server secrets) | Edge Functions | Supabase | Edge Function runtime only | **No.** Nobody sets these by hand |
| Secret key (`sb_secret_…`; Edge Functions read `SUPABASE_SECRET_KEYS`) | Server secret | Edge Functions; bypasses RLS | Supabase creates it; Lior can rotate | Edge Function environment only | **No.** Never in the repo, CI or an agent |
| Database password | Server secret | `supabase link`, `supabase db push` | Lior, at project creation | Lior's password manager | **No** while SB-13 holds |
| Personal access token for the CLI (also the Management API token) | Server secret (account-wide) | `supabase login`, deploys | Each person creates their own | Their own machine | **No** in Sprint 02 |
| Database connection string and pooler URL | Server secret (contains the password) | Remote SQL, only if ever needed | Lior | Lior's machine | **No.** Tests run on the local stack |
| Guest-IP HMAC key (`PORTA_IP_HMAC_KEY`) | Server secret | `gate-open`, `invitation-status` | Lior generates 32 random bytes | `supabase secrets set` (Edge Function secret) | **No** |
| FCM service-account JSON (`FCM_SERVICE_ACCOUNT_JSON`) | Server secret | Push after commit (O-2) | Lior, from the D-55 Firebase project | Edge Function secret | **No** |
| Firebase project ID | Public | FCM calls | Lior | Edge Function config | Yes |
| Vault root key (SB-09 option B) | Server secret, managed by Supabase | Link encryption | Supabase | Supabase-managed | No |
| Dashboard actions: Auth settings (Confirm email, URL configuration, rate limits), API keys, Vault, extensions, organisation roles and invites, spend-cap and usage view, pause or delete project, region | **Human-only** | Setup checks O-1 to O-8, SB-03, SB-04 | Lior (organisation owner) | The dashboard | No. The agent writes the checklist; Lior ticks it |
| GitHub repository secrets for a future CI deploy | **Human-only** (reserved High category, `AGENTS.md` §4.3A) | Automated deploys (SB-13) | Lior | GitHub settings | No |
| Docker on each developer machine | Human-only | Local stack, `supabase test db` (R7, PR #28 O-3) | Each person | Their machine | n/a |

**Naming caution (to verify with the pinned CLI).** Supabase reserves the `SUPABASE_` prefix for the variables it injects into Edge Functions. The QA review read the CLI source (release v3.6.0): `supabase secrets set` **skips** any name with that prefix with the warning "Env name cannot start with SUPABASE_, skipping", sends the rest, and can exit 0. A custom secret named `SUPABASE_SERVICE_ROLE_KEY` (as in the current PR #26 list) would therefore be dropped silently. It is also unnecessary: Edge Functions already receive it as a default (legacy) variable. The names without the `SUPABASE_` prefix (`PORTA_IP_HMAC_KEY`, `FCM_SERVICE_ACCOUNT_JSON`) avoid the problem. Run `supabase secrets list` after each `secrets set` and compare it with the intended names; re-check on the pinned CLI version (not recorded yet).

**What the agent can do without any secret:** write and review migrations and pgTAP tests; run the local stack and `supabase test db` (needs Docker); produce the dashboard checklist for Lior; read the public URL and publishable key to run a probe from the app; read Edge Function logs only if Lior pastes redacted extracts.

---

## 9. Related work in flight

This PR **coordinates with, and does not duplicate**:

| Work | Owner | Relation |
|---|---|---|
| Repo-side Supabase scaffolding: `supabase/` folder, config templates, migration and pgTAP harness skeleton (PR #26, LIO-107) | DevOps Engineer | §5 step 0 builds on it. This PR asks that its secret names follow §8 and are marked Proposed. Backups and the CLI pin of PR #28 §10 are for that folder's README |
| Environment configuration in the composition root | Backend Developer | SB-06 of PR #28. The `BackendKind` and `config/local.json` work is theirs; K-02 adds "clear the stored session on a backend switch" to it |
| D-51, D-52, D-53 and D-60 records (PR #27), the Q-23 governance PR (D-59, PR #29) | PM | None of this PR's items is recorded as decided |
| Shared-table migrations | Lior's team (D-57) | Written after this proposal is reviewed |

---

## 10. Tests this proposal needs

Written with the shared migrations (not in this PR). Each is a pgTAP assertion unless noted.

1. **Privileges.** `anon` and `authenticated` have no privilege on the four tables (`has_table_privilege` false for every action); `relrowsecurity` is true; every shared RPC is executable by `authenticated` and not by `anon` or `PUBLIC`; `porta_private` functions are executable by neither.
2. **Signup trigger.** A user created with metadata `{full_name, role: 'ADMIN', community_id: …}` gets a profile and **no** membership; inserting an out-of-bounds name makes the sign-up fail cleanly.
3. **Authorisation.** A pending, rejected or removed user gets `permission-not-allowed` from `list_active_gates()` and `get_community_context()`. An administrator of community A cannot list or decide members of community B. A user cannot read another user's profile.
4. **Integrity.** The composite foreign key refuses an active community the user is not a member of; the decision-consistency check refuses `PENDING` with `decided_at`; the transition trigger refuses `APPROVED → PENDING` and any change of `role`. Cancelling a join while the pending row is the active community succeeds and leaves `active_community_id` null; an `APPROVED` row with a null `decided_by` is refused by the trigger.
5. **No RPC writes `role`.** List functions whose definition updates `community_members` and assert none assigns `role`.
6. **Idempotency.** `join_community` twice returns one row; `decide_member` twice with the same decision is a no-op; with the opposite decision it raises `membership-not-pending`.
7. **Concurrency (SB-21).** Two admins deciding the same pending member at once; two simultaneous joins by one user. pgTAP is one session, so these run as a shell script with two `psql` processes in the first backend PR's harness. **Open:** Lior decides whether that script is part of the CI job later.
8. **Time zone.** `communities` rejects `'Mars/Olympus'` and accepts `'Asia/Jerusalem'`.
9. **Request-key helper (SB-20).** `normalise_request_key` maps the 32-hex form, the hyphenated form and the uppercase form of the same bytes to one value, and rejects a 31-character string, hyphens in other positions, non-hex characters, and a trailing newline or space.
