# Supabase shared schema: proposal, dependencies, conflicts and management access

> **Status: Proposed.** Every item below began as a recommendation by the CTO agent (Paperclip, Lior Co.) for Lior. This document decides nothing and records nothing as `Confirmed`. Lior's answers are recorded in `docs/decisions/DECISION_LOG.md` by a separate PR (PR #35: D-67 for SB-16 to SB-20, D-71 for SB-21, D-70 replacing SB-22; not merged yet). The "Lior's answer" column of §1 points to them. Only SB-23 and the small items listed under §1 are still open.
>
> Written 16 Dec 2026 (LIO-85, scope expansion released by the CEO on Lior's authorisation, LIO-103). It is the second half of the LIO-85 brief. The first half is `SUPABASE_SETUP_DECISIONS.md` (PR #28, decisions SB-01 to SB-15). This document continues the numbering at **SB-16**. Where it says "PR #28 §n", it means that document.
>
> **Revised 17 Dec 2026 (LIO-146)** after the Database & Supabase Engineer's advisory review (LIO-138, [PR #31 comment](https://github.com/Lior-Karayev/porta/pull/31#issuecomment-7798271905)): one membership-helper contract shared with PR #28 (F1, High), the full membership state matrix with a reinstatement path for Lior (F4, new **SB-23**), the `decided_by` rule limited to the transition (F3), D-60's configuration names in §8, and the Low findings F5–F10. Everything stays `Proposed`. §11 maps each finding to its fix.
>
> **Revised again 17 Dec 2026 (LIO-165)** after the Database & Supabase Engineer's follow-up review (LIO-149, [PR #31 comment](https://github.com/Lior-Karayev/porta/pull/31#issuecomment-7800169438)) and the QA re-review (LIO-148): §3 trigger step 2 no longer lets the API path rewrite `decided_by`, `decided_at` or `requested_at` on a same-status update (Medium), plus the Low points (script ⊇ API, Edge Functions use RPCs only, the seed sets `decided_at`, `join_community` on a `REMOVED` row, the delete cells, the exceptions sentence, section references instead of stale line numbers). Still `Proposed`; §11 lists the changes.
>
> **Updated 17 Dec 2026 (LIO-146, Lior's answers).** Lior has answered SB-16 to SB-21 (D-67, D-71), and SB-22 is replaced by D-70. §1 shows each answer. Test 3 of §10 now holds the mandatory membership regression rows, including the other-community caller, as an acceptance criterion of the shared migrations (Lior, LIO-145). §5.2 starts with PR #38's token-helper migration. §8 follows D-70. The open items are SB-23 and the three small choices under §1. §11 lists the changes.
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
11. [Database review (LIO-138) → where it is addressed](#11-database-review-lio-138--where-it-is-addressed)

---

## 1. Decisions for Lior at a glance

| ID | Decision | Recommendation (CTO) | Lior's answer | Blocks | § |
|---|---|---|---|---|---|
| SB-16 | Split of the user record | `profiles` (name, id), `communities`, `community_members` (role, status, who and when), `gates`. The app's `AppUser` stays one object, built by the adapter | **Decided** as recommended (D-67) | The shared migrations, the P-F01 adapter | 2 |
| SB-17 | Which community is "the" community when a user has several memberships | Nullable `profiles.active_community_id` with a **composite foreign key** to the user's own membership; the server derives the community from it, never from a parameter (feature RPCs through `require_approved_member()`) | **Decided** as recommended (D-67) | Server `CommunityContext`, every feature RPC | 2.4 |
| SB-18 | Access to the shared tables | RLS **enabled** on all four; **no** table privileges for `anon` and `authenticated`; everything through RPCs | **Decided:** option A (D-67) | The shared migrations | 2.5 |
| SB-19 | What the sign-up trigger may write | Only `profiles.id` and `full_name`; every other metadata value is ignored | **Decided** as recommended (D-67) | P-F01 sign-up | 2.2 |
| SB-20 | Format of app-generated request keys and local IDs | **B′:** keep 128-bit hex; the server accepts hex or a hyphenated UUID and stores 32 lowercase hex as `text` | **Decided:** B′ (D-67) | Every create RPC (P-F02, P-F03) | 4 |
| SB-21 | How membership changes are tested for concurrency | A small shell harness for two-session tests in the first backend PR | **Decided** as recommended (D-71) | Shared RPC tests | 10 |
| SB-22 | Remote access of the Supabase management agent | (Was: none in Sprint 02) | **Replaced by D-70:** the Database & Supabase Engineer may deploy and run non-destructive diagnostics on the hosted project, production included, with least-privilege credentials; D-70 is `Proposed` until Lior merges PR #35, which he approved. **Amended by D-76 and D-77** (effective when Lior merges #120; the deploy path once #122 is merged): the desktop Supabase Engineer dispatches the `Supabase deploy` workflow; the deploy credentials live only in the GitHub environments `supabase-plan` and `supabase-production`, and no agent holds them; remote access by an agent exists only through that workflow | Management agent setup | 8 |
| SB-23 | Membership state machine: the full matrix, and how a removed resident is reinstated | Adopt the matrix of §3. **Reinstatement:** `REMOVED → PENDING` by the setup script, then an administrator approves in the app as for any request (option B in §3). Changes that only the setup script may make are refused on the API path | **Open** (new, from the database review F4) | The transition trigger (§5.2, step 3), `decide_member` | 3 |

**Smaller open choices for Lior (P-F01 owner), each with a default:**

- **Join-code strength (F9, §2.3).** The default is a CSPRNG code of at least 10 characters, and no `join_community` before the attempts table exists.
- **The failure code for `join_community` on a `REMOVED` row (§2.6).** The default is `membership-removed`.
- **Hardening trigger step 2a (§3, optional Low from LIO-172).** Step 2a cannot tell the foreign-key action from a direct `update … set decided_by = null`. The default is to keep 2a and record in test 4 that a direct nulling passes. The alternative, adding `pg_trigger_depth() > 1` to 2a, was prototyped by the database engineer and not verified for other trigger nestings.

---

## 2. Shared tables: definitions, keys, constraints, RLS and grants

### 2.1 Principles (Lior's direction, with the PR #28 privilege model)

1. **`auth.users.id` (a UUID) is the user identifier.** `AppUser.id` is `auth.uid()` as lowercase text (PR #28 SB-07).
2. **Four shared tables:** `profiles`, `communities`, `community_members`, `gates`. Feature tables (permissions, invitations, access events, notification settings) are **not** defined here (D-57).
3. **RLS on every application-exposed table.** Here: `enable row level security` on all four, with no policy for `anon` and `authenticated` (deny by default). `FORCE ROW LEVEL SECURITY` is **not** proposed, and it would not help: the `SECURITY DEFINER` RPCs run as the table owner `postgres`, and on the Supabase image `postgres` has `BYPASSRLS` (checked by the database review), which ignores even a forced policy. So **RLS is not a second line of defence for the logic inside definer RPCs**; that line is the privilege baseline and the catch-all and membership-gate tests of PR #28 §5. The PR #28 privilege baseline applies on top: `anon` and `authenticated` get no table privileges.
4. **Least privilege.** RPCs are `SECURITY DEFINER`, `SET search_path = ''`, owned by `postgres`, with `REVOKE EXECUTE … FROM PUBLIC, anon` (PR #28 §5, rules 1 to 5). The owner and the community come from `auth.uid()` through `porta_private.require_approved_member()` (or `require_admin()`), never from a parameter (§2.4).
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
- **`join_code` strength (F9, decision for Lior, P-F01 owner).** `^[A-Z0-9]{6,12}$` allows 6-character codes: 36⁶ ≈ 2.2·10⁹ (31 bits). With "Confirm email" off (PR #28 SB-04) anyone can create accounts, and the join rate limit is for a later sprint. A right guess gives only a `PENDING` row, not access, but it still puts a stranger in an administrator's pending list. **Recommended:** the setup script generates the code with a CSPRNG (`extensions.gen_random_bytes`), default length **at least 10** (36¹⁰ ≈ 3.6·10¹⁵), the check becomes `{10,12}`, and `join_community` does not ship before the attempts table of §7.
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
  )   -- 'decided_by is not null' on the transition into APPROVED/REJECTED is enforced by decide_member and the transition trigger (§3), not here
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
- **"No membership" (`NONE`)** is the absence of a row. The app's `MembershipStatus.none` is built by the adapter when `get_my_session()` returns `NONE`, which it does when `porta_private.current_member()` returns zero rows. (The adapter cannot call a `porta_private` function; it only ever calls `get_my_session()`.)
- **The membership helpers: two contracts (F1; the same text is in PR #28 §4, SB-07).** Each returns (`user_id`, `community_id`, `role`, `status`) for `auth.uid()`'s active membership.

  | Helper (all in `porta_private`, executable by no client role) | No membership | `PENDING`, `REJECTED`, `REMOVED` | `APPROVED` | Called by |
  |---|---|---|---|---|
  | `current_member()` | **zero rows**, never raises | the row, with its status, never raises | the row | **only** `get_my_session()`, the two helpers below, and, for one use that guards no data, `ai_note_provider_exhausted()` (CONTRACTS.md section 11.5). **Never** used as an authorisation check |
  | `require_approved_member()` | raises `permission-not-allowed` | raises `permission-not-allowed` | the row | **every feature RPC starts with it** (Daniel's and Avishag's too, awaiting owners, D-57), and `get_community_context()`, `list_active_gates()` |
  | `require_admin()` | raises `permission-not-allowed` | raises `permission-not-allowed` | the row if `role = 'ADMIN'`, otherwise raises `permission-not-allowed` | `list_pending_members()`, `decide_member()` |

  `get_my_session()`, `join_community()` and `cancel_join()` are the only client RPCs that start without `require_approved_member()`, because their callers may have no approved membership yet (the same three exceptions as PR #28 §5). `get_my_session()` calls `current_member()`; the other two read `auth.uid()` directly. All three have their own tests (§10, tests 3, 5 and 6). Since P-F06.3, `ai_note_provider_exhausted()` also starts without it: it returns nothing and only records that the AI provider's daily quota is used up (CONTRACTS.md section 11.5).
- **Role.** `ADMIN` is set only by the setup script (D-31: nobody can make anyone an administrator in the app). **No RPC writes `role`**; the behaviour tests of §10 (test 5) check that no client-callable function can produce an `ADMIN` row, and the trigger of §3 refuses it on the API path.
- **Who and when (FR-05, NFR-20):** `decided_by`, `decided_at`. `REMOVED` is set by the setup script; its `decided_by` may be null, which the check allows. The trigger requires `decided_by` only on the transition into `APPROVED` or `REJECTED` (§3, F3).
- **Active community (SB-17).** Options:
  - *A: a partial unique index* allowing only one live membership per user (`unique (user_id) where status in ('PENDING','APPROVED')`). Simple, but it blocks the multi-community schema Lior wants, and removing it later is a migration.
  - *B (recommended; **decided**, D-67): `profiles.active_community_id`* with the composite foreign key above. The database guarantees the active community is one of the user's own memberships (`MATCH SIMPLE`: a null value skips the check, so a user with no active community is allowed). `current_member()` reads the active membership and returns `(user_id, community_id, role, status)`; the `require_*` helpers above build on it. **Pointer rule (F5):** `join_community` moves the pointer to the new membership when the current pointer is null or points at a `REJECTED` or `REMOVED` membership, and **never** when it points at a `PENDING` or `APPROVED` one; `decide_member` sets it on approval only when it is null. `cancel_join()` takes no argument and deletes the `PENDING` row the pointer points at; if the pointer is not on a `PENDING` row it raises `membership-not-pending`. Without the move, a user rejected in community A who enters B's code would keep seeing A's `REJECTED` state and never B's request.
  - *C: the client sends a community ID on every RPC*, and each RPC checks membership. Most explicit for a future switcher, but it puts a client-chosen community into every signature and every test, which PR #28 SB-08 rule 3 avoids.
- **What happens to `active_community_id`.** Deleting a membership row (for example `cancel_join`) sets the pointer to null (`on delete set null (active_community_id)`; without it the foreign key blocks the delete, reproduced by the QA review on PostgreSQL 17). On `REJECTED` and `REMOVED` the row stays, so the pointer stays (until a new join moves it, F5): `current_member()` then returns the **status** (`REJECTED`, `REMOVED`) and not "no membership", so `get_my_session()` lets the app show the matching state screen, while `require_approved_member()` refuses every feature RPC with `permission-not-allowed`. Guest requests (`request_gate_open`, called by the Edge Function, no `auth.uid()`) read the permission owner's membership row directly and return `SUSPENDED` for any status other than `APPROVED` (FR-05); that lookup is the feature owner's (D-57, PR #28 §4).
- **The cycle.** `profiles` and `community_members` reference each other. The migration creates `profiles`, then `community_members`, then adds the foreign key (§5).
- **RLS policies:** none for `anon` and `authenticated`. With SB-18 option B: a user selects their own rows; an approved administrator selects the rows of their own community (see the F7 caveat under SB-18).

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
  - *Option A (recommended; **decided**, D-67):* RLS enabled, **no table privileges**, everything through RPCs: `list_active_gates()`, `get_community_context()`, `get_my_session()`, `join_community(code)`, `cancel_join()`, `list_pending_members()`, `decide_member(user_id, decision)`. Consistent with PR #28 SB-08 and with the rule that columns (`join_code`) cannot be protected by RLS alone. One test shape for every table.
  - *Option B:* direct `select` for `authenticated` with **column-level grants** (never `join_code`) and policies for the intended rows. This keeps `GateRepository.listActiveGates` as a plain `select` (`BACKEND_ARCHITECTURE.md:1745`) and is easy for PostgREST, but it creates a second access pattern and a column list that every later migration must keep in step. **Caveat (F7):** option B also conflicts with PR #28 §5 rule 6. A policy that calls a `porta_private` helper fails for `authenticated` with `permission denied for function` (reproduced by the database review), because that role has no `USAGE` on the schema. And an "administrator reads their own community" policy on `community_members` that selects from `community_members` risks policy recursion (known PostgreSQL behaviour, **not tested**). If Lior picks B, the policies need a separate helper schema with `USAGE` for `authenticated` and definer helpers in it, and rule 6 is relaxed for that schema only. Option A avoids all of this.
  - Either way, **writes are never granted**.

### 2.6 RPCs of the shared layer (names are proposals)

| RPC | Caller | Effect |
|---|---|---|
| `get_my_session()` | any signed-in user | Returns `(user_id, full_name, community_id, role, membership_status)` from `profiles` and `current_member()`. Status is `NONE` when `current_member()` returns zero rows. **Never raises** for a missing or non-approved membership |
| `get_community_context()` | approved member (`require_approved_member()`) | Returns `(id, name, time_zone)` for the active community. This is the server `CommunityContext` (P-F02 PD-F02-20). Any other caller gets `permission-not-allowed` from the helper |
| `list_active_gates()` | approved member (`require_approved_member()`) | The active gates of the active community, sorted by name (`GateRepository.listActiveGates`) |
| `join_community(p_code)` | any signed-in user | Finds the community by `join_code`, inserts `RESIDENT`/`PENDING` (or returns the existing row; a `REJECTED` row goes back to `PENDING`, §3), and moves `active_community_id` by the F5 pointer rule (§2.4). Unknown code → `community-code-not-found`. **An existing `REMOVED` row** in that community → raises `membership-removed` (`P0001`) and writes nothing, the pointer included: only Lior's setup script reinstates (SB-23). The failure code is a proposal for Lior (P-F01 owner); the alternative is to return the row unchanged. Rate limit: §7 |
| `cancel_join()` | the pending user | Deletes the `PENDING` row that `active_community_id` points at (F5); otherwise `membership-not-pending` |
| `list_pending_members()` | approved admin (`require_admin()`) | Pending rows of the admin's community |
| `decide_member(p_user_id, p_decision)` | approved admin (`require_admin()`) | `APPROVED` or `REJECTED`; sets `decided_by = auth.uid()`, `decided_at` |
| `porta_private.current_member()`, `require_approved_member()`, `require_admin()` | other RPCs only (not executable by clients) | The membership helpers of §2.4 and PR #28 §4 |

`join`, `cancel` and `decide` are **not** in the 15 Dec slice (P-F01 line 128). The list shows what the shared layer will contain; the migrations for `join_community`, `cancel_join`, `list_pending_members` and `decide_member` can wait for the sprint that builds FR-02 and FR-05.

---

## 3. The state machine for membership

**Two paths.** The **API path** is every call that arrives through Supabase's Data API (PostgREST): the app's RPCs and the Edge Functions' RPCs. PostgREST connects as the role `authenticator`, so on that path `session_user = 'authenticator'`, whatever role the definer function runs as. The **setup script** is Lior's own SQL run (dashboard SQL editor or `psql`) and the migrations, which do not connect as `authenticator`. The split is a deny-list of one role: **every other login role counts as the setup script.** So **Edge Functions reach shared state only through supabase-js RPC calls (the Data API), never through a direct database connection** (`SUPABASE_DB_URL`, §8): such a connection logs in as `postgres`, would count as the setup script and would bypass the API-path rules below. *To verify at setup (Lior, read-only):* `select session_user` is not `authenticator` in the hosted SQL editor and in a migration applied with `supabase db push`. Not verified either way: the CLI pooler connection and the Auth service's own role (`supabase_auth_admin`, which runs the `auth.users` cascades); the setup PR records what it finds.

**The full matrix (F4).** Rows are the current state, columns the new state. "API" = allowed on the API path, through the RPC named. "Script" = allowed only from the setup script. "—" = refused on both paths. **Script ⊇ API:** the setup script may also make every move the API path may make (for example a script `PENDING → APPROVED`), under the same trigger steps (step 4 still needs a `decided_by`); the script path refuses only the "—" cells.

| From ↓ / To → | (no row) | `PENDING` | `APPROVED` | `REJECTED` | `REMOVED` |
|---|---|---|---|---|---|
| **(no row)** | n/a | **API:** the user, `join_community`; inserted as `RESIDENT`/`PENDING`. Code must exist | **Script:** seeding an administrator or the first members (A-11, D-31; the seed sets `decided_at`, step 5) | **Script** (step 5: the script may insert any valid row; not used today) | **Script** (same) |
| **`PENDING`** | **API:** the user, `cancel_join` (deletes the row the pointer is on, F5). A delete: no trigger, see below | no-op: a second `join_community` returns the row (idempotent) | **API:** an approved admin of **the same community**, `decide_member` | **API:** same, `decide_member` | **Script** |
| **`APPROVED`** | No trigger; blocked by privileges (see below) | — | no-op: the same decision again returns the current state | — (an approval is withdrawn with `REMOVED`, not `REJECTED`) | **Script** (FR-05). Requests then return `SUSPENDED` |
| **`REJECTED`** | No trigger; blocked by privileges | **API:** the user, `join_community` again; clears `decided_by` and `decided_at` (FR-05: may re-apply) | — (the user re-applies, then an admin approves) | no-op | **Script** |
| **`REMOVED`** | No trigger; blocked by privileges | **Script:** reinstatement, SB-23 option B (recommended). `join_community` on this row raises `membership-removed` and writes nothing (§2.6) | **Script:** reinstatement, SB-23 option A | — | no-op |

**The "→ (no row)" column is not enforced by the trigger.** The trigger is `before insert or update`, so it never sees a `DELETE`. Deletes are limited by **privileges**: no client role has `delete` on `community_members` (§2.5, PR #28 §5), and the only RPC that deletes is `cancel_join`, which checks `PENDING` itself. The `on delete cascade` from `profiles` must stay allowed (NFR-10). So test 4's "refused" rows cover the update and insert cells only.

`decide_member` locks the target row (`select … for update`). If the status is no longer `PENDING`, the same decision returns the current state (idempotent) and a different decision raises `membership-not-pending`. A row is deleted on the API path only by `cancel_join` on a `PENDING` row; other deletes happen only through the `on delete cascade` from `profiles` (account deletion, NFR-10, later) or from the setup script.

**SB-23, how a removed resident is reinstated (decision for Lior).** Without a path, the trigger would refuse every way back and Lior would have to disable it.

- *Option A:* `REMOVED → APPROVED` by the setup script, which must set `decided_by` to an administrator's profile and a new `decided_at`. One step; the approval is made outside the app.
- *Option B (recommended):* `REMOVED → PENDING` by the setup script (clears `decided_by` and `decided_at`). The request then appears in the administrator's pending list (S-08) and is approved in the app through `decide_member`, so every resident approval is an in-app administrator decision with `decided_by = auth.uid()` (FR-05, NFR-20). Two steps; the script does the least.
- *Option C:* no reinstatement; a removed person creates a new account. Loses their history and is not recommended.

**The trigger.** One `before insert or update` trigger on `community_members` enforces the matrix **whatever the caller**, so a future RPC with a bug cannot make an illegal move. In this order:

1. **On update:** `community_id` and `user_id` never change (both paths). `role` changes only from the setup script (D-31: making an administrator is a setup-script action); on the API path a `role` change is refused.
2. **On update, if `old.status = new.status`** (after step 1), in this order:
   - **a. The foreign-key action: accept, on both paths,** when `decided_by` goes to null (`old.decided_by is not null and new.decided_by is null`) and every other column is unchanged. This is the F3 fix: the `on delete set null` on `decided_by` is an update that leaves the status unchanged, so deleting an administrator's profile (or their `auth.users` row) after they approved members must not be refused, whichever path started the delete. *Known limit (LIO-172, optional Low; a Lior choice listed under §1):* the trigger cannot tell this foreign-key action from a direct `update … set decided_by = null`. So on the API path an RPC that nulls `decided_by` by mistake would pass, though it could not write another value (2b). By default this is accepted and recorded in test 4.
   - **b. On the API path:** `decided_by`, `decided_at` and `requested_at` must be unchanged (`new.x is not distinct from old.x` for each); otherwise refuse. Then accept (a no-op update passes). This keeps the audit columns of FR-05 and NFR-20: an `APPROVED → APPROVED` update through the API cannot rewrite who decided or when (database follow-up review, LIO-149, finding 1).
   - **c. On the setup-script path:** accept.
3. **On update, a status change:** refused unless the matrix above allows it on this path.
4. **On the transition into `APPROVED` or `REJECTED`** (and only then): `decided_by is not null`. A null `decided_by` is otherwise allowed: on a `REMOVED` row, on a row the setup script inserted (step 5), and after the foreign-key action of step 2a. This rule is not a `CHECK`, because step 2a must be able to clear it later.
5. **On insert (F4b):** on the API path the row must be `RESIDENT`, `PENDING`, with null `decided_by` and `decided_at`. The setup script may insert any valid row (the seeded administrator). An insert is not a transition, so step 4 does not apply: the seeded `ADMIN`/`APPROVED` row has `decided_by` null (the setup script decided, D-31) and **must set `decided_at`** (`porta_private.porta_now()`), because the `CHECK` requires it on every non-`PENDING` row.

The trigger is a backstop; the guarantee is the behaviour tests of §10 (tests 4 and 5).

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
| **B′ (recommended; decided, D-67): accept both, store one canonical form** | `porta_private.normalise_request_key(text)` lowercases its input, accepts **exactly two shapes** (`^[0-9a-f]{32}$` and `^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`), strips the hyphens, and the RPC stores the 32-hex text in the unique key. Uppercase is accepted (lowercased); hyphens in any other position are rejected. **"Rejected" means (F10):** for any non-null input that matches neither shape, the helper raises `raise exception 'invalid-request-key' using errcode = 'P0001'`; the RPC raises the same code for a null key, so a `NOT NULL` violation (`23502`) never reaches the client | Works today with hex, works after Option A with no server change, no adapter mapping, `_findConverted()` unchanged | The check is slightly wider than Option B; one helper function to write and test |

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
| **Profile / membership split** (SB-16) | P-F01 E-01 and E-02 (lines 243 to 244), FR-02 and FR-05 (lines 143, 146), S-08; `AppUser` fields `role`, `membershipStatus`, `communityId` (`app_user.dart:52-58`); every feature's "approved resident" check (`require_approved_member()`, §2.4 and PR #28 §4) |
| **Community ID as `uuid`** | `AppUser.communityId`; `CommunityInfo.id` (`community_context.dart`); `Gate.communityId`; seed `local_seed.dart:81`; P-F02 PD-F02-20 and E-01 read (line 360) |
| **Active community rule** (SB-17) | `CommunityContext.current()` (`community_context.dart:26`); the membership helpers (§2.4, PR #28 §4); every RPC that writes a feature row for a community |
| **Gate ID as `uuid`** | P-F04 `gateId` must be a UUID (lines 145, 255); `Gate.id`; P-F02 form gate selection and the payload field; seed `local_seed.dart:87` |
| **Request-key format** (SB-20) | P-F02 FD-02.16 (line 153), PD-F02-12; PR #28 SB-10; P-F04 `requestId` (lines 132, 145); `create_permission_controller.dart:77-81, 363, 444-452`; `request_id_test.dart`; `permission_draft.dart:22` |
| **Access model** (SB-18) | `BACKEND_ARCHITECTURE.md:1745` (`GateRepository` as `select`), PR #28 SB-08, all pgTAP privilege tests |

### 5.2 Migration order

Everything before step 1 is the first backend PR of PR #28 §10 (harness, schemas, privilege baseline, `porta_now()`). Shared migrations follow, written by Lior's team after this proposal is reviewed (D-57).

| Step | Migration | Depends on |
|---|---|---|
| 0a | **Token helpers, the earliest migration:** `20260101000000_porta_private_invitation_token_helpers.sql` (PR #38, SB-11 decided by Lior: baseline, owned by the Database & Supabase Engineer). It creates `porta_private` (`if not exists`) and the three helpers. A pgTAP guard keeps it earliest (`min(version)` of the applied migrations is `20260101000000`). It is never renamed, re-timestamped or squashed, and it is part of the first `supabase db push` (PR #28 §10) | — |
| 0b | Harness: `porta_private` (`create schema if not exists`; the token helpers are not redefined), `porta_now()`, default-privilege baseline, pgTAP smoke test | 0a, PR #28 §10 |
| 1 | `profiles` (without the active-community column's foreign key) and the `auth.users` trigger | 0 |
| 2 | `communities` (with the time-zone trigger), `gates` | 0 |
| 3 | `community_members`, then the `profiles.active_community_id` foreign key, the transition trigger | 1, 2 |
| 4 | `porta_private.current_member()`, `require_approved_member()`, `require_admin()`, then `get_my_session()`, `get_community_context()`, `list_active_gates()` | 3 |
| 5 | Hosted seed by Lior's SQL run: one community, one gate, one administrator (A-11). **How the administrator is created (F6):** the sign-up trigger refuses an `auth.users` row without a valid `full_name` (§2.2), so the administrator first signs up through the normal app or Auth path with a name; then Lior's SQL run inserts their `ADMIN`/`APPROVED` membership with `decided_at = porta_private.porta_now()` and `decided_by` null (allowed from the setup script, §3 step 5; the `CHECK` requires `decided_at`) and sets their `active_community_id` (D-31). Whether the dashboard's "Add user" form can pass `full_name` is not verified, so it is not the recommended path. Local `supabase/seed.sql` uses fixed UUIDs, and any `auth.users` row it inserts by hand sets `raw_user_meta_data` with a `full_name` | 4 |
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
| K-08 | `docs/architecture/BACKEND_ARCHITECTURE.md:1745` | `GateRepository.listActiveGates` as a `select` under RLS; PR #28 SB-08 proposes RPC-only | **Resolved for PR #28:** Lior chose SB-18 option A (D-67), and PR #28 §5 now gives the four shared tables no client privileges. `BACKEND_ARCHITECTURE.md:1745` (`listActiveGates` via the `list_active_gates()` RPC) is fixed in the next architecture revision | CTO |
| K-15 | PR #28 §4 (SB-07) and §5 (`current_member()`, `require_approved_member()`, `require_admin()`, `get_community_context`, `membership_status`, `permission-not-allowed`) | The database review (F1) found that the two documents gave `current_member()` two contracts. Both now carry the same helper table (this document §2.4, PR #28 §4), revised together in LIO-146. No conflict is left except K-09's `users` → `profiles` | None needed; listed so Lior sees the names and contracts are shared | CTO |
| K-09 | PR #28 `SUPABASE_SETUP_DECISIONS.md`: §1 SB-07 row, §4 SB-07 (the `public.users` bullet) and §10 step 2 | Said "`users` row created by a trigger". With `profiles` it is a `profiles` row | **Resolved:** Lior answered SB-16 (D-67). PR #28 §1 (SB-07), §4 (a note on reading `users` as `profiles` plus `community_members`), §5 and §10 step 2 now use the shared tables | CTO |
| K-10 | `docs/features/P-F04-guest-access-simulated-gate.md:132, 145, 255, 292, 387`; `lib/features/activity/data/local/local_access_event_store.dart:94`; `access_event.dart:137` | Server `requestId` must be a UUID; the local event store fills `requestId` with a hex ID | The local value never reaches the server; keep `access_events.request_id` as `uuid`. If the signed-in twin (S-11) reuses the app generator, see §4.3 (Option A or a UUID helper) | Daniel (P-F04), Lior |
| K-11 | `docs/features/P-F02-permission-management.md:153` (FD-02.16, PD-F02-12); `create_permission_controller.dart:77-81, 363, 444-452` | The key is the draft ID (hex); FD-02.16 also adds a server-only `create_payload_hash` that PR #28 SB-10 drops | §4 (B′); SB-10 option A. The wording follow-up is already in PR #28 §12 | Daniel |
| K-12 | `lib/features/auth/data/local/password_hasher.dart:28` | The password salt comes from `newClientRequestId()`, a function documented as "not a secret" for request IDs. Changing the generator (Option A) would change the salt format too | Give the hasher its own `Random.secure()` salt helper, in a separate small PR, whatever the option. The store is demo-only (AC-14.15) | Lior |
| K-13 | `lib/features/ai_draft/domain/permission_draft.dart:22`; `draft_editor_controller.dart:459` | Drafts already saved on devices carry hex IDs | B′ accepts them. Option A would need a fallback | Lior (P-F06), Daniel |
| K-14 | `lib/features/community/domain/community_context.dart:26`; P-F02 line 360 | `CommunityContext.current()` assumes one community; Lior's schema allows several | SB-17 option B: the server decides through the membership helpers (§2.4); the interface does not change | Lior |

---

## 7. Items kept open, awaiting owners (D-57)

Listed so Lior sees them; **not finalised and not written here.** Daniel and Avishag are reviewing proposed answers.

| Item | State | Options already on record |
|---|---|---|
| Q-24 (demo stand-in for `create_invitation`) | Awaiting owners (D-57) | PR #28 §8 |
| Q-25 (token, digest and link format) and SB-11 (where the helpers live) | **Decided:** Q-25 by D-64; SB-11 by Lior in LIO-145 (baseline, owned by the Database & Supabase Engineer; D-71) | PR #38 implements it; PR #36 has the shared vectors |
| Invitation-token storage and retrieval (C5) | **Decided:** SB-09 option B, Vault, subject to O-8 (D-65); Avishag implements it in P-F03 | PR #28 §6 |
| Feature-specific write rules and RLS for permissions, invitations, access events | Awaiting owners (D-57) | PR #28 §5 gives the baseline only. The tables are theirs |
| The shared invitation and activity-event contracts | Awaiting owners (D-57) | None proposed here |
| Notification preferences and device tokens | Awaiting owners (D-57) | None proposed here |
| Guest-page hosting | **Decided:** Firebase Hosting (Spark), D-68 | — |
| Join-code rate limit (NFR-06) | Awaiting Lior (P-F01, later sprint) | A per-user attempts table inside `join_community`; per-IP is not available to a signed-in RPC |
| What happens to feature rows when a user is deleted (NFR-10) | Awaiting owners (D-57) | `on delete cascade` vs `set null` vs `restrict` on each feature table's foreign key to `profiles` |

---

## 8. Configuration and access for the future Supabase management agent

**What this section is.** A list, with no values. Lior has already created the Supabase Free project. This PR creates nothing and asks for no credential. "Public" means safe in the app bundle. "Server secret" never leaves the server or Lior's machine. "Human-only" is an action only the dashboard owner can do. Names follow PR #28 §10. The app's build-time names are the ones Lior confirmed in **D-60** (PR #27): `PORTA_BACKEND`, `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. PR #26's `config/` name lists are asked to use the same names (LIO-122) and to mark the server secrets Proposed.

**SB-22, replaced by D-70** (Lior's text, `Proposed` until he merges PR #35). The management agent is the **Database & Supabase Engineer**. It may deploy database migrations and Edge Functions to the hosted project, production included, from the latest merged `main` after the reviews, tests and CI that apply. It may inspect the remote environment and run non-destructive diagnostics. It uses least-privilege credentials where supported, and secrets never appear in GitHub, Paperclip comments, logs or reports. Lior's explicit approval is still needed for destructive database operations, irreversible data loss, billing changes, paid services, credential rotation and changes to administrative access. D-70 also requires a recovery strategy that is prepared and verified before schema changes are deployed. The agent gives Lior a **one-time checklist** of the credentials and permissions that need his action. Whether the Free plan offers a lower organisation role than owner for that account is still **unverified** (PR #28 SB-03). The last column below follows D-70.

**Note (20 Dec 2026):** D-76 and D-77 amend this (effective when Lior merges #120; the deploy path once #122 is merged). The deploying agent is the desktop Supabase Engineer, and it deploys only by dispatching the `Supabase deploy` workflow. The deploy credentials live only in the GitHub environments `supabase-plan` and `supabase-production`, set by Lior; no agent or machine holds them, and D-70's agent-held credentials and remote diagnostics end. The rows for the project reference, the database password, the CLI token and the connection string below follow D-77; the full list of deployment names is in `config/SERVER_SECRETS.md`.

| Item | Class | Needed for | Provisioned by | Where it lives | The agent needs it? |
|---|---|---|---|---|---|
| Project URL (`SUPABASE_URL`, D-60) | Public | App build, guest page, probes | Lior, from the dashboard | `config/local.json` (git-ignored); the agent's runtime config | Yes |
| Project reference (the id in the URL) | Public identifier | `supabase link`, the deploy workflow | Lior | `supabase/.temp/` (git-ignored) on Lior's machine; the variable `SUPABASE_PROJECT_REF` of both deploy environments (D-77) | No (the workflow reads it) |
| Publishable key (`SUPABASE_PUBLISHABLE_KEY`, D-60, `sb_publishable_…`) | Public | App and guest page | Lior (created with the project) | `config/local.json` (git-ignored) | Yes |
| Legacy `anon` key | Public | Only if SB-05 chooses legacy keys | Lior | Same file | No (deprecated early 2027) |
| Legacy `service_role` key and legacy JWT secret | Server secret, human-only | Exist in every project; the `service_role` key bypasses RLS | Supabase creates them; Lior can disable the legacy keys in the dashboard once SB-05 picks the new keys | Never copied anywhere | **No** |
| Variables the platform injects into Edge Functions (`SUPABASE_URL`, `SUPABASE_DB_URL`, `SUPABASE_PUBLISHABLE_KEYS`, `SUPABASE_SECRET_KEYS`, `SUPABASE_JWKS`, and the legacy `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`) | Mixed (publishable and URL are public; DB URL and secret keys are server secrets) | Edge Functions | Supabase | Edge Function runtime only | **No.** Nobody sets these by hand. Porta's Edge Functions do not use `SUPABASE_DB_URL`: they call RPCs through supabase-js only (§3) |
| Secret key (`sb_secret_…`; Edge Functions read `SUPABASE_SECRET_KEYS`) | Server secret | Edge Functions; bypasses RLS | Supabase creates it; Lior can rotate | Edge Function environment only | **No.** Never in the repo, CI or an agent |
| Database password | Server secret | `supabase link`, `supabase db push` | Lior, at project creation | Lior's password manager; inside the secrets `SUPABASE_DB_URL` of the GitHub environments `supabase-plan` and `supabase-production` (D-77) | **No** (D-77): only the workflow uses it; never in the repository, a comment, a log or a report; rotation needs Lior |
| Personal access token for the CLI (also the Management API token) | Server secret (account-wide) | `supabase login`, deploys | Each person creates their own | Their own machine; for deploys, the secret `SUPABASE_ACCESS_TOKEN` of the GitHub environment `supabase-production` (D-77) | **No** (D-77): only the workflow uses it; never shared |
| Database connection string and pooler URL | Server secret (contains the password) | Remote SQL, only if ever needed | Lior | Lior's machine; the secrets `SUPABASE_DB_URL` of the two deploy environments (D-77) | **No** (D-77): remote diagnostics by an agent end; the plan job reads the migration history with the read-only role. Tests still run on the local stack |
| Guest-IP HMAC key (`PORTA_IP_HMAC_KEY`) | Server secret | `gate-open`, `invitation-status` | Lior generates 32 random bytes | `supabase secrets set` (Edge Function secret) | **No** |
| FCM service-account JSON (`FCM_SERVICE_ACCOUNT_JSON`) | Server secret | Push after commit (O-2) | Lior, from the D-55 Firebase project | Edge Function secret | **No** |
| Firebase project ID | Public | FCM calls | Lior | Edge Function config | Yes |
| Vault root key (SB-09 option B) | Server secret, managed by Supabase | Link encryption | Supabase | Supabase-managed | No |
| Dashboard actions: Auth settings (Confirm email, URL configuration, rate limits), API keys, Vault, extensions, organisation roles and invites, spend-cap and usage view, pause or delete project, region | **Human-only** | Setup checks O-1 to O-8, SB-03, SB-04 | Lior (organisation owner) | The dashboard | No. The agent writes the checklist; Lior ticks it |
| GitHub environment secrets for the `Supabase deploy` workflow (D-77; names in `config/SERVER_SECRETS.md`) | **Human-only** (credentials and CI are reserved, `AGENTS.md` §4.4) | Automated deploys through the workflow | Lior | The GitHub environments `supabase-plan` and `supabase-production` | No |
| Docker on each developer machine | Human-only | Local stack, `supabase test db` (R7, PR #28 O-3) | Each person | Their machine | n/a |

**Naming caution (to verify with the pinned CLI).** Supabase reserves the `SUPABASE_` prefix for the variables it injects into Edge Functions. The QA review read the CLI source (release v3.6.0): `supabase secrets set` **skips** any name with that prefix with the warning "Env name cannot start with SUPABASE_, skipping", sends the rest, and can exit 0. A custom secret named `SUPABASE_SERVICE_ROLE_KEY` (as in the current PR #26 list) would therefore be dropped silently. It is also unnecessary: Edge Functions already receive it as a default (legacy) variable. The names without the `SUPABASE_` prefix (`PORTA_IP_HMAC_KEY`, `FCM_SERVICE_ACCOUNT_JSON`) avoid the problem. **This applies only to Edge Function secrets.** The app's Dart defines `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (D-60) are read at build time by `--dart-define-from-file` and never pass through `supabase secrets set`, so the prefix rule does not touch them. Run `supabase secrets list` after each `secrets set` and compare it with the intended names; re-check on the pinned CLI version (not recorded yet).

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

1. **Privileges.** `anon` and `authenticated` have no privilege on the four tables (`has_table_privilege` false for every action and `has_any_column_privilege` false, as in the PR #28 §5 catch-all); `relrowsecurity` is true; every shared RPC is executable by `authenticated` and not by `anon` or `PUBLIC`; `porta_private` functions are executable by neither.
2. **Signup trigger.** A user created with metadata `{full_name, role: 'ADMIN', community_id: …}` gets a profile and **no** membership; inserting an out-of-bounds name makes the sign-up fail cleanly.
3. **Authorisation (F1).**
   - **Membership regression rows: mandatory, an acceptance criterion** (Lior, LIO-145). The shared migration of §5.2 step 4, which adds the helpers, **does not merge unless these rows exist and pass** in `supabase test db`. Every feature migration that adds a client RPC must add its rows too (PR #28 §5 has the full caller × RPC-family table and the OID catch-all that enforces this). There is one row per caller state for each protected RPC family. The `require_approved_member()` family is `get_community_context()`, `list_active_gates()` and every feature RPC; the `require_admin()` family is `list_pending_members()` and `decide_member()`.
     - **No membership, `PENDING`, `REJECTED`, `REMOVED`:** each call raises `permission-not-allowed` and writes nothing, in both families. For the admin family, the `PENDING`, `REJECTED` and `REMOVED` callers have `role = 'ADMIN'` on their row, so a `require_admin()` that checks the role and ignores the status fails the test; the approved `RESIDENT` row below keeps the role refusal covered.
     - **Approved `RESIDENT`:** passes the first family (positive control) and is refused by the admin family.
     - **Approved member of another community:** the caller is `APPROVED` (or `ADMIN`) in A, and the target object, member or gate belongs to B. An object ID of B gives the family's not-found code and never B's data. A list returns only A's rows. `decide_member()` on a user of B raises `community-not-pending` and writes nothing (CONTRACTS §14.4).
     - **Approved `ADMIN` of the same community:** passes both families (positive control).
     - The helpers themselves get the same rows, called directly with the caller's claims.
   - **`current_member()` and `get_my_session()` never raise:** zero rows and `NONE` for no membership; the row and its status for `PENDING`, `APPROVED`, `REJECTED` and `REMOVED`.
   - A user cannot read another user's profile. (The "administrator of A against B" case is now the other-community row above.)
4. **Integrity.** The composite foreign key refuses an active community the user is not a member of; the decision-consistency check refuses `PENDING` with `decided_at`; on the API path the trigger refuses `APPROVED → PENDING`, `REJECTED → APPROVED`, `APPROVED → REJECTED` and any change of `role`, `community_id` or `user_id`. Cancelling a join while the pending row is the active community succeeds and leaves `active_community_id` null. The transition into `APPROVED` with a null `decided_by` is refused. **Deleting an administrator's profile (or their `auth.users` row) after they approved a member succeeds (F3)**, and the member stays `APPROVED` with `decided_by` null. **Audit columns (LIO-149):** on the API path, an `APPROVED → APPROVED` update that sets a different **non-null** `decided_by` is refused (setting it to null alone is accepted by step 2a on both paths, the known limit in §3, and this row records that), and so is one that changes `decided_at` or `requested_at`; the same update from the setup script is accepted. From the setup script, `REMOVED → PENDING` (SB-23 option B, or `→ APPROVED` for option A), `PENDING → APPROVED` with a `decided_by` (script ⊇ API) and a `role` change are accepted; the seeded `ADMIN`/`APPROVED` insert with `decided_at` set and `decided_by` null is accepted, and without `decided_at` it fails the `CHECK`. Each other "—" cell of the §3 matrix is refused on both paths. The "→ (no row)" cells are not trigger cells: they are covered by test 1 (no client `delete` privilege) and by `cancel_join`'s own test (test 6).
5. **No client-callable function can produce an `ADMIN` or a non-`PENDING` new row (F4, replaces the earlier scan of function bodies).** Behaviour tests: a new user calls `join_community` and the row is `RESIDENT`/`PENDING` with null `decided_by`; a `REJECTED` user calls it again and the row is `RESIDENT`/`PENDING`; after a resident calls each client RPC of test 3 with valid arguments, there is still no `ADMIN` row for that user; an API-path `insert` of `role = 'ADMIN'` or `status = 'APPROVED'` is refused by the trigger (§3, step 5). The API path needs `session_user = 'authenticator'`. **pgTAP cannot switch it on the local stack** (checked by the database review, LIO-149): `supabase test db` connects as `postgres`, which is not a superuser, so `set local session authorization authenticator` is refused, and `set local role authenticated` changes only `current_user`. So every **API-path** row of tests 4 and 5 runs through the SB-21 shell harness, logged in as `authenticator` (`psql`, then `set local role authenticated` inside a transaction that rolls back; no PostgREST needed). pgTAP covers the script path, the `CHECK`s, the foreign-key actions and the trigger steps where the path does not matter. The alternative, a test-only override of the path predicate (like `porta_now()`), is for the harness owner to choose (Lior's team, D-57).
6. **Idempotency and the pointer.** `join_community` twice returns one row; `decide_member` twice with the same decision is a no-op; with the opposite decision it raises `membership-not-pending`. **Pointer (F5):** a user `REJECTED` in community A who joins B gets a `PENDING` row in B and the pointer moves to B; a user `PENDING` or `APPROVED` in A who joins B keeps the pointer on A; `cancel_join()` deletes only the `PENDING` row under the pointer. A `REMOVED` user who calls `join_community` with the same community's code gets `membership-removed`, and the row and the pointer are unchanged.
7. **Concurrency (SB-21).** Two admins deciding the same pending member at once; two simultaneous joins by one user. pgTAP is one session, so these run as a shell script with two `psql` processes in the first backend PR's harness. **Open:** Lior decides whether that script is part of the CI job later.
8. **Time zone.** `communities` rejects `'Mars/Olympus'` and accepts `'Asia/Jerusalem'`.
9. **Request-key helper (SB-20).** `normalise_request_key` maps the 32-hex form, the hyphenated form and the uppercase form of the same bytes to one value, and rejects a 31-character string, hyphens in other positions, non-hex characters, and a trailing newline or space, each with `P0001` `invalid-request-key` (F10); a create RPC called with a null key raises the same code, never `23502`.

---

## 11. Database review (LIO-138) → where it is addressed

Advisory review by the Database & Supabase Engineer, 17 Dec 2026, on head `12f35e8` ([comment](https://github.com/Lior-Karayev/porta/pull/31#issuecomment-7798271905)). Ratings are the reviewer's (`AGENTS.md` §4.2 matrix). Fixed in the LIO-146 revision unless the row says otherwise.

| # | Rating | Finding | Addressed in |
|---|---|---|---|
| F1 | 3×2 = 6, **High** | `current_member()` had two contracts across PR #28 and this document | §2.4 helper table (non-raising `current_member()`, raising `require_approved_member()` and `require_admin()`), §2.1 item 4, §2.6, §5.2 step 4, K-15, §10 test 3. PR #28 §4 and §5 carry the same contract and the catch-all |
| F2 | 2×2 = 4, Medium | Sequences and table grants in the privilege baseline | PR #28 §5 (rule 5 and the catch-all); referenced from §2.1 item 3 |
| F3 | 2×2 = 4, Medium | `decided_by` rule fired on the FK's `set null` | §3 trigger steps 2 and 4 (only on the transition into `APPROVED`/`REJECTED`); §10 test 4 (delete an administrator's profile after approving) |
| F4 | 2×2 = 4, Medium | State machine half specified; no insert guard; fragile test 5 | §3 full matrix and trigger steps; **SB-23** (reinstatement) for Lior; §10 test 5 replaced by behaviour tests |
| F5 | 2×1 = 2, Low | Sticky active pointer | §2.4 pointer rule, §2.6 `join_community` / `cancel_join`, §10 test 6 |
| F6 | 1×2 = 2, Low | How the administrator account is created | §5.2 step 5 |
| F7 | 2×1 = 2, Low | SB-18 option B conflicts with PR #28 rule 6 | §2.5 caveat under option B; moot now that Lior chose option A (D-67) |
| F8 | 1×1 = 1, Low | `FORCE RLS` wording | §2.1 item 3 (hosted check dropped; RLS is not a second line for definer logic) |
| F9 | 2×1 = 2, Low | Join-code strength | §2.3: recommendation (CSPRNG, ≥ 10 characters, no `join_community` before the attempts table); **decision for Lior** (P-F01) |
| F10 | 1×2 = 2, Low | "Rejects" undefined for `normalise_request_key` | §4.2 B′ (`P0001` `invalid-request-key`), §10 test 9 |

**Follow-up reviews on `9d03666` (Database & Supabase Engineer, LIO-149, [comment](https://github.com/Lior-Karayev/porta/pull/31#issuecomment-7800169438); QA Lead, LIO-148), fixed in the LIO-165 revision:**

| # | Rating | Finding | Addressed in |
|---|---|---|---|
| DB-1 | **Medium** | Step 2 ("status unchanged → accept") let the API path rewrite `decided_by`, `decided_at`, `requested_at` on a same-status update | §3 step 2a (FK action, both paths), 2b (API path: the three columns unchanged), 2c (script free); §10 test 4 audit-column rows |
| DB-2 | Low | Whether the script path may also make the API moves | §3, sentence above the matrix: script ⊇ API |
| DB-3 | Low | A direct DB connection counts as "script" | §3 "Two paths": Edge Functions use supabase-js RPCs only; hosted check also on `supabase db push`; pooler and `supabase_auth_admin` not verified; §8 row |
| DB-4 | Low | Step 4 and the seed | §3 steps 4 and 5, §5.2 step 5: the seed sets `decided_at`, `decided_by` null |
| DB-5 | Low | `join_community` on a `REMOVED` row unspecified | §2.6 (`membership-removed`, nothing written; proposal for Lior), matrix, §10 test 6 |
| DB-6 | (information) | pgTAP cannot simulate the API path on the local stack | §10 test 5: API-path rows of tests 4 and 5 in the shell harness |
| QA N-1 | 1×2 = 2, Low | `(no row)` and delete cells vs the trigger; seed `decided_by` | §3 matrix (`(no row) → REJECTED/REMOVED` = script insert; "→ (no row)" = no trigger, blocked by privileges); steps 4 and 5; §10 test 4 |
| QA N-2 | 1×1 = 1, Low | `get_my_session()` missing from the exceptions sentence | §2.4 |
| QA N-3 | 1×1 = 1, Low | Stale PR #28 line numbers in K-08 and K-09 | K-08, K-09 use section references |

**Lior's answers and requirements (LIO-145, PR #35), and the QA and database re-checks (LIO-171, LIO-172): second LIO-146 revision**

| Source | Change | Where |
|---|---|---|
| Lior's answers recorded in PR #35 (D-67, D-70, D-71) | SB-16 to SB-21 marked decided and SB-22 replaced by D-70. SB-23 and three small choices stay open | §1, §2.4, §2.5, §4.2, §7, §8, K-08, K-09 |
| Lior (LIO-145): regression tests are mandatory | Test 3 now holds the full caller-state rows (no membership, pending, rejected, removed, approved resident, another community, and the positive controls), as an acceptance criterion of the shared migrations; PR #28 §5 has the matching table and catch-all | §10 test 3 |
| SB-11 decided; PR #38 | §5.2 step 0a: the token-helper migration `20260101000000_…` runs first, is kept earliest by a pgTAP guard, and is never renamed | §5.2 |
| QA N-1 (LIO-171) and the optional Low of LIO-172 | Test 4's audit row says "non-null `decided_by`". Step 2a states its known limit (a direct nulling passes), and the `pg_trigger_depth()` hardening is listed as a Lior choice | §3 step 2a, §10 test 4, §1 |
