### 2026-12-23 · Setup run file: demo community on the hosted project (INF #185)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director (independent review of PR #208 at head 7426232) |
| GitHub Issue | #185 (first run file of the setup-run workflow; tracking issue 206) |
| Work completed | `supabase/setup/runs/20261223-demo-community.sql`: a routine run that creates the community `Porta Demo` (Asia/Jerusalem) with the gates `Main gate` and `Parking gate`, both active, and a verify block (community, both gates, two active gates). No `make_administrator` (the demo administrator comes in a second file once the account exists) and no e-mail address in the file |
| Decisions | none new. Routine class, so the run needs no approval; the file reaches `main` through a `hotfix/setup-demo-community` branch as `supabase/setup/README.md` allows, with an independent review at its head |
| Problems encountered | none |
| Tests performed | local lint and classification (`setup-run.py`), `setup_run_check.sh` on the local stack (the file runs twice, the second pass reports only `unchanged`, verify ok, ledger row); CI checks at the head of the PR |
| Commits / PR | PR #208 (`hotfix/setup-demo-community` into `main`, merged as 73f9d5b), back-merged into `develop` by `integration/back-merge-v0.4.0`. Nothing is dispatched by the PR |
