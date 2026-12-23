### 2026-12-23 · Setup run file: demo administrator on the hosted project (INF #185)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director (independent review) |
| GitHub Issue | #185 (second run file; tracking issue 206) |
| Work completed | `supabase/setup/runs/20261223-demo-members-administrator.sql`: a privileged run (`-- privileged: yes`, `make_administrator`) that makes the demo account the approved administrator of `Porta Demo`, with a `verify_member` block (ADMIN, APPROVED). Lior decided that his alias `wwwlior2003+porta-demo@gmail.com` is named in this public file |
| Decisions | Lior (relayed by the Project Director, 23 Dec 2026): the demo account uses his alias and the alias is in the public run file. The run uses `porta_setup_admin` in `supabase-production`, so Lior approves it before it executes |
| Problems encountered | `setup_run_check.sh` runs every real run file in name order, so a file named `...demo-administrator` would run before `...demo-community` and fail in CI (the community does not exist yet); the file is named `20261223-demo-members-administrator.sql` so that it sorts after the community file |
| Tests performed | local lint and classification (`setup-run.py`: class privileged), `setup_run_check.sh` on the local stack (the file runs with the privileged role, second pass only `unchanged`, verify ok, ledger row; the local test user is created for the e-mail); CI checks at the head of the PR |
| Commits / PR | branch `hotfix/185-setup-demo-administrator` (PR into `main`). Nothing is dispatched by this PR |
