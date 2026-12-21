### 2026-12-22 · Rate limiting: proof of the transaction guarantees, purge grace, isolation precondition, seed re-run (W1, #168)

| Field | Value |
|---|---|
| Sprint | W1 (weekly package, 20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #168 (pre-release QA review B: RQA-B-02, B-08, B-09, B-10) |
| Work completed | B-02: pgTAP (transaction-level lock, a hit followed by a raise is rolled back) and `supabase/tests/concurrency/rate_limit_concurrency.sh` with real parallel sessions (12 `require` + `hit` transactions for a limit of 5 let exactly 5 through; a second session waits for the first commit; no advisory lock stays on the connection; rollback not counted; isolation levels). B-08: migration `20261221110000_rate_limit_purge_grace_and_isolation.sql` makes `rate_limit_purge` remove only buckets expired more than a minute before `p_at`. B-09: the same migration makes `rate_limit_check` and `rate_limit_require` refuse REPEATABLE READ and SERIALIZABLE (`rate-limit-invalid`); CONTRACTS.md 9.3 states the preconditions. B-10: the seed removes the newcomer's membership and pointer on a re-run, `supabase/tests/seed/seed_rerun_check.sh` runs the seed twice on changed data, README documents what a re-run resets |
| Decisions | none new |
| Problems encountered | The #164 migration had already replaced `rate_limit_validate`, so the new version had to keep its `ip_` rule. The argument check became STABLE because it now reads a setting. A two-session proof cannot be a pgTAP file (one session), so it is a script like `ai_quota_concurrency.sh`; wiring it into CI is a reserved workflow change |
| Tests performed | `supabase db reset` + `supabase test db` locally (10 files, 442 tests, PASS); the two-session script (18 checks) and the seed re-run script (9 checks) on the local stack through `heavy-run`; CI at the PR head (see the PR) |
| Commits / PR | PR into `develop` (link in the PR itself) |
