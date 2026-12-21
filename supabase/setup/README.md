# Setup runs: how gates, communities and administrators reach the hosted project

Porta's communities, gates, administrators and removed members are not created by the app (no client path writes them,
AC-10.26). The team does it with a **reviewed run file** that the workflow `Supabase setup run` executes on the hosted project
in one transaction, with a least-privilege database role. Not the SQL editor. (INF #185, P-F01.4 F014-8, CONTRACTS section 13.)

## The idea in four sentences
1. A run file holds only calls of the `porta_setup.*` procedures and a verify block. It is a pull request like any other, with
   an independent review before it reaches `main`.
2. The workflow runs it from `main` only, rebuilds the SQL from the parsed calls (never the file itself), and runs the calls,
   the verify block and the ledger row in **one transaction**: a failed verify rolls everything back.
3. Routine runs (new communities, adding, renaming, switching on and ordinary switching off of gates, reinstating members) need
   **no approval**. Privileged runs (`make_administrator`, `remove_member`, switching off a community's **last active gate**)
   run with another credential that only exists in the environment `supabase-production`, where **Lior approves**.
4. The database refuses a privileged call made with the routine credential, whatever the workflow decided.

## Writing a run file
`supabase/setup/runs/YYYYMMDD-<slug>.sql` (lower case, digits, hyphens). The name is public (the run page, the artifact and
the tracking comment show it): the slug names the community or the operation, **never a person**. Only these lines are allowed; anything else makes the
check fail:

```sql
-- Free comment lines (a comment is always a whole line).
-- privileged: yes          <- optional: this run needs the privileged role (needed for switching off a last active gate)
select porta_setup.create_community(p_name => 'Porta Demo', p_time_zone => 'Asia/Jerusalem');
select porta_setup.add_gate(p_community => 'Porta Demo', p_gate => 'Main gate');
select porta_setup.set_gate_active(p_community => 'Porta Demo', p_gate => 'Main gate', p_active => true);
-- verify:
select porta_setup.verify_community(p_name => 'Porta Demo', p_time_zone => 'Asia/Jerusalem');
select porta_setup.verify_gate(p_community => 'Porta Demo', p_gate => 'Main gate', p_active => true);
select porta_setup.verify_gate_count(p_community => 'Porta Demo', p_active => true, p_expected => 1);
```

Arguments are **named** (`name => value`); a value is a single-quoted string, `true`, `false` or an integer. A call may span
lines. The `-- verify:` line and at least one `verify_*` call are required.

| Procedure | Arguments | Privileged |
|---|---|---|
| `create_community` | `p_name`, `p_time_zone` (IANA) | no (the join code is generated, never shown) |
| `add_gate` | `p_community`, `p_gate` | no |
| `rename_gate` | `p_community`, `p_gate`, `p_new_name` | no |
| `set_gate_active` | `p_community`, `p_gate`, `p_active` | **only** when it switches off the community's last active gate |
| `make_administrator` | `p_community`, `p_email` (the user has signed up) | **yes** |
| `remove_member` | `p_community`, `p_email` | **yes** |
| `reinstate_member` | `p_community`, `p_email` (REMOVED to PENDING; a former administrator returns as a resident) | no |
| `verify_community`, `verify_gate`, `verify_gate_count`, `verify_member` | see CONTRACTS 13.2 | read-only |

**Write it so that a second run changes nothing.** Every procedure is idempotent on its own, but a file as a whole is not if it
adds a gate and later renames it, or switches a gate off and on again: the second run would change the state again. The CI check
runs each file twice and refuses such a file (the second run must report only `unchanged`).

A run file contains an e-mail address only for `make_administrator`, `remove_member`, `reinstate_member` and `verify_member`.
It is in the repository and in the review; the workflow log and the tracking-issue comment never show an argument.

## Review and merge
The run file reaches `main` through a pull request: a `hotfix/setup-<slug>` branch or a release. **A new file under
`supabase/setup/runs/` needs an eligible independent review at its head** before Lior or the Project Director merges it (the
Project Director's rule; the reserved-paths list in AGENTS.md section 4.4 is Lior's to extend). CI checks every file: the
allowlist lint, and on a local database the two runs, the verify block and the ledger (`supabase/tests/setup/setup_run_check.sh`).
Because CI runs the file on a local stack, the e-mail addresses it names are created there as test users.

## Running it
After the merge, the Supabase Engineer dispatches the run through the deploy GitHub App (actions only):

```
node porta-deploy-dispatch.mjs setup --file supabase/setup/runs/20261230-demo-community.sql
```

(`porta-deploy-dispatch.mjs` lives outside the repository; its `setup` mode is the patch `dispatch-tool-setup-mode.patch` in
this folder, which Lior applies: `patch -p1 porta-deploy-dispatch.mjs < dispatch-tool-setup-mode.patch`. The mode is refused
until Lior creates the file `setup-enabled` next to `deploy-enabled`.)

Concurrency: a pull request run has a group per pull request, a dispatch has a group per file; a run that is already running
is never cancelled, but a newer dispatch of the same file replaces an older one that is still pending (it leaves no tracking
comment; the content is the same). A privileged run that waits for Lior's approval therefore never blocks a routine dispatch of
another file. Different files can run at the same moment: the database serialises what must not overlap (a lock per checksum and
the ledger's unique key for one file, a row lock on a community's gates for the last-active-gate rule, a per-user lock for the
one-active-membership rule).

The workflow:
1. **Validate** (no secret): runs only from `main`; the file name rule; the file on `main` equals the dispatched commit; the
   allowlist lint; the class (routine or privileged) and the sha256.
2. **Run**, in `supabase-setup` (routine, no reviewer) or `supabase-production` (privileged, Lior approves): lint again, check
   that the checksum is the one validated, build the psql script from the parsed calls, run it in one transaction, write the
   job summary, check the log for secrets, keep the log as the artifact `setup-run-log-<run id>`, and comment once on the
   tracking issue (`SETUP_TRACKING_ISSUE`).
3. A file whose sha256 is already in the ledger is a **reported no-op** (`applied`). A file that failed changed nothing and left
   no ledger row: fix the file in a new pull request (a new checksum) and dispatch again.

Reading the result: the job summary lists each call and its result (`created`, `updated`, `unchanged`) and each verify (`ok`),
never an argument. The ledger (`porta_private.setup_runs`: file, sha256, git sha, run id, role, privileged flag, results) is
the permanent record.

## What a run cannot do
It cannot run anything but the procedures above (the lint), cannot change tables directly (the roles have no table privilege),
cannot approve a member (a reinstated member waits for the in-app approval), cannot reach a client-visible secret (the join
code is never returned), and cannot be repeated by mistake (the ledger). A wrong class is harmless: the routine credential
cannot execute `make_administrator` or `remove_member` and cannot switch off a last active gate.

## Lior, one time
1. Merge the reserved PR of #185 (the workflow, the executor, the lint, the CI job).
2. Create the GitHub environment `supabase-setup` (deployment branches: `main` only, no reviewers, no admin bypass) **before the
   first dispatch** (GitHub creates an unprotected environment the first time a job names it), then add the secret
   `SUPABASE_SETUP_DB_URL` (the connection string of the role `porta_setup`). Check the policy:
   `gh api repos/Lior-Karayev/porta/environments/supabase-setup/deployment-branch-policies` must list `main` only.
3. In the environment `supabase-production` add the secret `SUPABASE_SETUP_ADMIN_DB_URL` (the role `porta_setup_admin`). The
   environment keeps Lior as the only reviewer, `prevent_self_review` and no bypass (deploy workflow, D-77).
4. Set the two passwords and allow login after the migration is deployed:
   `alter role porta_setup login password '...'; alter role porta_setup_admin login password '...';` (dashboard SQL editor,
   reserved), and use the pooler connection strings of those two roles.
5. Create the repository variable `SETUP_TRACKING_ISSUE` (the number of the issue that collects one comment per run).
6. Apply `dispatch-tool-setup-mode.patch` to `porta-deploy-dispatch.mjs` and create `setup-enabled` in its secrets folder.
7. Optional, for the review rule: add `supabase/setup/runs/` to the reserved-paths list of AGENTS.md section 4.4 and to CODEOWNERS.

No agent holds either database credential. The Supabase Engineer dispatches; Lior approves the privileged runs.
