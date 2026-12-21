### 2026-12-21 · Setup procedures: one active membership under parallel runs (W1, #185)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #185 (review finding PR202-V2-01) |
| Work completed | Migration `20261221140000_setup_membership_lock.sql`: `make_administrator` and `reinstate_member` take a per-user advisory transaction lock before the one-active-membership check (AC-10.7a), re-created with `create or replace` as the owner role (owner and grants kept). Two-session proof in `setup_concurrency.sh`: two different run files, one user, two communities at the same moment: exactly one succeeds, the other is refused with `setup-member-elsewhere`, the user is active in one community. CONTRACTS 13.2 notes the lock |
| Decisions | none new. The fix is in the database and does not depend on the workflow's concurrency groups |
| Problems encountered | Without the migration the new test fails (2 succeeded, the user active in 2 communities), which proves the race and the fix. Two runs that touch two users in opposite order can deadlock; PostgreSQL aborts one whole run (fails closed) |
| Tests performed | `supabase db reset`, `setup_concurrency.sh` (21 checks), `supabase test db` (12 files, 586 tests); the new test run without the migration (fails as described); destructive scan: no finding |
| Commits / PR | branch `feature/185-membership-lock` (PR "Refs #185") |
