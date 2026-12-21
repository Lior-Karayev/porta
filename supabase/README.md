# Supabase (local development and migrations)

Backend for Porta is Supabase Free (D-34). This folder holds the **repository side** only: the
Supabase CLI layout, migrations and database tests. It contains no project ref, no key and no secret.

## Hard rules

1. **Nothing is ever pushed to the remote project from an agent or contributor machine.** Do not run
   `supabase link`, `supabase db push`, `supabase config push`, `supabase functions deploy` or
   `supabase secrets set` against the hosted project. Migrations and Edge Functions reach the hosted
   project only through the `Supabase deploy` workflow (D-77, once #122 is merged) for release tags on
   `main`, dispatched by Lior or by the Supabase Engineer; the engineer dispatches deploy mode only under
   its separate deploy-dispatch identity, the GitHub App `porta-deploy-agent` (issue #104), which must
   exist before the first production deploy
   (`docs/team/ORCA_OPERATING_MODEL.md` §6.4). The workflow changes no project settings: settings and
   secrets are Lior's own administrative actions, outside this rule (D-77).
2. Never commit a key, token, `.env`, project ref or service account. See `../config/SERVER_SECRETS.md`
   for the names of what exists and where each value lives.
3. Free tier only, no billing (D-38, AGENTS.md §6).
4. Do not write migrations for features you do not own (see Ownership).

## Layout

| Path | Purpose |
|---|---|
| `config.toml` | Local-stack settings (ports, auth, Postgres version). No project ref |
| `migrations/` | SQL migrations (see its `README.md`) |
| `tests/database/` | pgTAP tests, run by `supabase test db` |
| `seed.sql` | Idempotent demo seed for the local stack: fixed UUIDs, four demo accounts (see Seed) |
| `.temp/`, `.branches/`, `functions/**/.env` | CLI state and local secrets, ignored by Git |

## CLI version

`config.toml` was checked to load with **Supabase CLI 3.6.0** (`npx supabase@3.6.0 status` parses the
config without pulling images or binding ports). Use that version, or re-check the file when you
change it. CLI 3.x `supabase init` generates `config.jsonc`; this repo stays on `config.toml`. Pinning
the version in CI and deciding on `config.jsonc` is a follow-up for Lior.

## Run the local stack

Needs [Docker](https://docs.docker.com/get-docker/) and the [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started).

```bash
supabase start        # starts the local stack in Docker; first run pulls images
supabase status       # prints the local URL and throwaway local keys
supabase db reset     # recreates the local database: all migrations, then seed.sql
supabase test db      # runs every file in supabase/tests/ with pgTAP
supabase stop         # stops the stack
```

The local stack uses ports 54320 to 54324. Only one stack can run on a machine at a time. If another
Supabase project is running, stop it first.

The local keys that `supabase status` prints are for the local stack only. Do not paste them into
`config/local.json` when you build against the hosted project.

## Seed

`seed.sql` runs after the migrations on `supabase start`, `supabase db start` (fresh volume) and
`supabase db reset`. It is for the **local stack only**: the accounts share a published, test-only
password, so never apply it to the hosted project (the hosted seed is a separate setup script, run later
through the deploy workflow with Lior's approval). The ids below are a contract (`docs/architecture/CONTRACTS.md`
section 5.8): tests and demos may rely on them. They do not collide with the pgTAP fixtures
(`00000000-0000-4000-8000-0000000000NN`).

| What | Id |
|---|---|
| Demo community "Porta Demo Community" (`Asia/Jerusalem`) | `5eed0001-0000-4000-8000-000000000001` |
| Gate "Main gate" (active) | `5eed0002-0000-4000-8000-000000000001` |
| Gate "Parking gate" (active) | `5eed0002-0000-4000-8000-000000000002` |
| Gate "Service gate (closed)" (inactive, never listed) | `5eed0002-0000-4000-8000-000000000003` |

Demo logins. Password for all four: `Porta-Demo-2026!` (**test-only, local-only**). Each account has a
confirmed email and goes through the sign-up trigger, so its `profiles` row exists.

| Login (email) | User id | Membership (`get_my_session()`) |
|---|---|---|
| `resident@demo.porta.test` | `5eed0003-0000-4000-8000-000000000001` | `RESIDENT` / `APPROVED` |
| `admin@demo.porta.test` | `5eed0003-0000-4000-8000-000000000002` | `ADMIN` / `APPROVED` |
| `pending@demo.porta.test` | `5eed0003-0000-4000-8000-000000000003` | `RESIDENT` / `PENDING` |
| `none@demo.porta.test` | `5eed0003-0000-4000-8000-000000000004` | no membership: `NONE` (null community and role) |

Idempotency: every statement is `on conflict ... do update` or `do nothing`, so running the file again
changes nothing and creates no duplicate. To check it by hand on a running local database:

```bash
docker exec -i supabase_db_porta-local psql -U postgres -v ON_ERROR_STOP=1 -q -f - < supabase/seed.sql
```

Run it twice and compare the row counts and `md5` of the seeded rows; the PR for #76 records this check.

What a re-run does to local changes (INF #168, RQA-B-10): the **three demo memberships are reset to the seeded state** (a
`PENDING` demo account you approved by hand goes back to `PENDING`, `decided_at` is kept for approved rows), the newcomer
`none@demo.porta.test` loses any membership and active-community pointer a local session gave it (it has none by design),
and the AI kill switch is turned on again (CONTRACTS.md section 11.3). Rows of other accounts are never touched. A local
account that uses a demo email with another user id makes the run stop on the email unique index: delete that account
first, or run `supabase db reset`.
The pgTAP file `tests/database/30_seed_demo_test.sql` checks the state the seed leaves (`supabase test db` mounts only
`supabase/tests`, so it cannot re-run the seed itself). Tests of other features must filter by their own fixture
ids and never count whole tables, because the seed rows are present.

Password recovery: `config.toml` allows the redirect `il.ac.kinneret.porta://recovery-callback/` (with and
without the trailing slash) for the local Auth service. The hosted allow-list is set on the dashboard by Lior.

## Migration naming

`<UTC timestamp YYYYMMDDHHMMSS>_<snake_case_description>.sql`, generated with
`supabase migration new <description>`. One concern per migration. Never edit a merged migration; add
a new one. Every table enables row-level security in the migration that creates it and gets a pgTAP
test in `tests/database/` (name tests `NN_<topic>_test.sql`).

## Ownership (D-57)

- **Feature owners write their feature's migrations, RLS policies and database functions:**
  Daniel for P-F02 and P-F04, Avishag for P-F03 and P-F05. Lior's team (agents included) writes the
  shared schema (`profiles`, `communities`, `community_members`) and the shared infrastructure,
  coordinated with Lior.
- **Agents never write P-F02 to P-F05 migrations.**
- The shared schema follows the CTO's schema proposal (LIO-85) and is not written until that is
  reviewed. Database permissions, RLS rules and invitation-token storage are critical logic
  (AGENTS.md §9) and open in GitHub issue #23.
- Merge rules (D-42) are unchanged. Anything under `supabase/` that touches database rules,
  permissions or secrets is High tier.

## Tests

- Database tests are pgTAP files under `tests/database/`. The first one,
  `00_pgtap_smoke_test.sql`, only proves the harness works.
- CI does not run them yet. Adding a CI job is a change to `.github/workflows/**`, which is Lior only.
  The proposal is in the LIO-107 PR description.
- CI and unit tests must never call the real Supabase project (integration guide §4.1a, step 6).
