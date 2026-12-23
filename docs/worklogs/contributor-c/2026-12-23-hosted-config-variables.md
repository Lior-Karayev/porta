### 2026-12-23 · Docs: hosted config from repository variables

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | none (PD handoff) |
| Work completed | `README.md` (Choosing the backend) and `docs/team/INTEGRATION_GUIDE.md` (§4.1a) now say how to fill the ignored `config/local.json` from the repository variables `PORTA_SUPABASE_URL` and `PORTA_SUPABASE_PUBLISHABLE_KEY` (`gh variable get ... -R Lior-Karayev/porta`, collaborator access), that the hosted project has no seed users, and that the demo community "Porta Demo" will be created by a setup run. No value is written in the repository |
| Decisions | none (Lior decided that the hosted config reaches engineers through repository variables) |
| Problems encountered | `config/SERVER_SECRETS.md` still said the values are "handed out by Lior" and the README said the gate list is empty with Supabase (outdated since #197); both fixed in this PR at the PD's request |
| Tests performed | documentation only; `git grep` of the pull request diff finds no URL or key value |
| Commits / PR | branch `docs/hosted-config-variables` |
