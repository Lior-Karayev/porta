# Supabase (local development and migrations)

Backend for Porta is Supabase Free (D-34). This folder holds the **repository side** only: the
Supabase CLI layout, migrations and database tests. It contains no project ref, no key and no secret.

## Hard rules

1. **Nothing is ever pushed to the remote project from an agent or contributor machine.** Do not run
   `supabase link`, `supabase db push`, `supabase config push`, `supabase functions deploy` or
   `supabase secrets set` against the hosted project. Migrations and Edge Functions reach the hosted
   project only through the `Supabase deploy` workflow (D-77, `.github/workflows/supabase-deploy.yml`) for release tags on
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
| `demo/` | SQL that fills the local stack for a demo, run by hand (see Demo data). Never a migration |
| `.temp/`, `.branches/`, `functions/**/.env` | CLI state and local secrets, ignored by Git |

## CLI version

`config.toml` was checked to load with **Supabase CLI 3.6.0** (`npx supabase@3.6.0 status` parses the
config without pulling images or binding ports). Use that version, or re-check the file when you
change it. CI pins the same version: the `Supabase pgTAP` job in `.github/workflows/flutter-ci.yml`
and the deploy workflow both install CLI 3.6.0. CLI 3.x `supabase init` generates `config.jsonc`; this
repo stays on `config.toml`.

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

CI runs `supabase db start` (the database only) and then `supabase test db`; that is enough for the
pgTAP tests. Use `supabase start` when you also need Auth, for example for the app or the integration
tests under `test/integration/`.

### On Windows

1. Install [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) with the
   **WSL 2 backend** (the default on Windows 10 and 11), and start it before any `supabase` command.
   `docker version` must print a `Server` section; if it reports that it cannot connect to the Docker
   API, Docker Desktop is not running.
2. Use the Supabase CLI version that CI pins, **3.6.0**. With Node.js installed, prefix every command
   with `npx supabase@3.6.0` instead of `supabase` (no global install). If you install the CLI another
   way (see the CLI guide linked above), check that `supabase --version` prints `3.6.0`.
3. The commands are the same in PowerShell:

   ```powershell
   npx supabase@3.6.0 start      # or: npx supabase@3.6.0 db start (database only, as in CI)
   npx supabase@3.6.0 test db
   ```

4. PowerShell has no `<` input redirect, so the seed re-run in Seed below does not work there. Copy the
   file into the database container and run it with `psql -f` instead:

   ```powershell
   docker cp supabase/seed.sql supabase_db_porta-local:/tmp/seed.sql
   docker exec supabase_db_porta-local psql -U postgres -v ON_ERROR_STOP=1 -q -f /tmp/seed.sql
   ```

   `supabase_db_porta-local` is the database container of this repo's local stack (`project_id` in
   `config.toml`).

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

In PowerShell, use the two commands in "On Windows" above.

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

## Demo data

`demo/p_f05_2_events.sql` (P-F05.2) gives `resident@demo.porta.test` one permission and, on every run, a granted entry, a
denied entry and a burst of 30 refused attempts. It uses the same recording functions as the gate. Local stack only,
after the seed; the events go away only with `supabase db reset`, because the log is append-only.

```bash
docker cp supabase/demo/p_f05_2_events.sql supabase_db_porta-local:/tmp/events.sql
docker exec supabase_db_porta-local psql -U postgres -v ON_ERROR_STOP=1 -q -f /tmp/events.sql
```

On Windows run these two lines in PowerShell, not in Git Bash, which rewrites `/tmp/events.sql`. `test/integration/supabase_activity_test.dart` reads these events through the app's client.

`test/integration/supabase_invitations_test.dart` (P-F03.2) needs no demo file: it creates its own permissions for the seeded
resident and reads their invitation links. Every run leaves four permissions; `supabase db reset` removes them.

## AI drafts: operating the limits (runbook, Lior)

Run these in the SQL editor of the project concerned (CONTRACTS.md sections 11.3 and 11.5). No agent runs them on the hosted
project. Each change takes effect on the next request, with no deploy.

```sql
-- State: kill switch, provider switch-off and limits
select ai_enabled, provider_paused_until, provider_paused_by, provider_reset_zone, user_daily_limit, global_daily_limit, updated_at
  from porta_private.ai_settings;

-- Usage: the last 7 days, then per user on the latest day
select usage_day, used from porta_private.ai_usage_global order by usage_day desc limit 7;
select user_id, used, last_used_at from porta_private.ai_usage_daily
 where usage_day = (select max(usage_day) from porta_private.ai_usage_global) order by used desc;

-- Kill switch off, and on again
update porta_private.ai_settings set ai_enabled = false, updated_at = porta_private.porta_now();
update porta_private.ai_settings set ai_enabled = true, updated_at = porta_private.porta_now();

-- Change the limits (D-75: not lowered without a decision)
update porta_private.ai_settings set user_daily_limit = 20, global_daily_limit = 200, updated_at = porta_private.porta_now();
```

**Provider switch-off.** When Gemini answers that the day's quota is used up, AI answers "switched off" until the provider
resets it (midnight in `provider_reset_zone`). It ends by itself. To end it early, first read who reported it, then clear it:

```sql
select u.email, s.provider_paused_until, s.updated_at
  from porta_private.ai_settings s left join auth.users u on u.id = s.provider_paused_by;

update porta_private.ai_settings set provider_paused_until = null, updated_at = porta_private.porta_now();
```

`updated_at` is when the switch-off was set, until somebody changes a setting. `email` is empty when that account was
deleted. Turning `ai_enabled` on does not clear the switch-off.

**The recorded member is normally innocent:** when the quota really is used up, whoever's draft met it first is recorded.
An approved resident who has just used a draft can also set the switch-off by calling the database directly, again and
again up to their daily limit. To tell the two apart, look in the function log around `updated_at`:

- a `provider_exhausted` or `report_failed` line: the function reported it, after Gemini answered that the day's quota is
  used up. A report logged `report_failed` may still have been stored, for example after the function's 1.5 s timeout;
- neither line, while the log of that time is still kept: it was set by a direct call. That is abuse.

In case of abuse, remove that member with a privileged setup run of `porta_setup.remove_member` (CONTRACTS.md section 13);
a removed member's reports do nothing. **Warning:** that setup run is a file in this repository and carries the member's
e-mail address, and the repository is public. Do not put a real resident's address in it without Lior's decision.

**Which cause is it?** The function log shows `refused:AI_QUOTA_USER`, `refused:AI_QUOTA_GLOBAL` or `refused:AI_DISABLED`.
The last one is either the kill switch or the provider switch-off: the `ai_settings` row above tells which. The report itself
is logged `provider_exhausted`, or `report_failed` when no successful answer came back in time; the database may still
have stored it.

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
- **Lior's agents (the desktop engineer bots) never write P-F02 to P-F05 migrations** (D-57). Each
  feature owner's own development agent (for example Daniel's or Avishag's Claude Code session) may
  write that owner's feature migrations, under that owner's direction.
- The shared baseline is in `migrations/20261221034247_baseline_shared_schema.sql` (contract:
  `docs/architecture/CONTRACTS.md` section 5). A feature migration builds on it and does not change
  the shared tables; a change to them is coordinated with Lior. Database permissions, RLS rules and
  invitation-token storage are critical logic (AGENTS.md §9).
- Merge rules are AGENTS.md §4 (D-79): an ordinary PR merges into `develop` once every required check
  is green at its head. A PR that changes `supabase/migrations/**` pastes the destructive-operation
  scan of its changed migrations in the PR body (AGENTS.md §4.3); a destructive operation is reserved
  to Lior. Anything under `supabase/` that touches database rules, permissions or secrets is at least
  High class, which sets the depth of the review after the merge and before release.

## Tests

- Database tests are pgTAP files under `tests/database/`. The first one,
  `00_pgtap_smoke_test.sql`, only proves the harness works.
- CI runs them in the `Supabase pgTAP` job, a required check on `develop` and `main`
  (`docs/team/GITHUB_PROTECTION.md`). The job runs only when the PR changes `supabase/`,
  `test/fixtures/` or `.github/workflows/`, and reports success without starting Docker otherwise.
- CI and unit tests must never call the real Supabase project (`docs/team/INTEGRATION_GUIDE.md` §4.1a).
