### 2026-12-26 · The deploy scan accepts a TRUNCATE-refusing trigger (#271)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (A) |
| AI agent used | Claude Code (Claude Sonnet 5.6), porta-supabase-engineer |
| GitHub Issue | #271 |
| Work completed | `destructive-scan.py` no longer counts `TRUNCATE` as destructive when it is the event of a top-level `CREATE TRIGGER`. A `TRUNCATE` statement is still flagged, and nothing is skipped inside a `DO` body. 15 self-test cases |
| Decisions | none new; Lior approved this script change on 26 Dec 2026 (recorded on #271, D-77) |
| Problems encountered | On Windows the self-test needs `PYTHON=python`; the default `python3` there is a Store stub and every scan case fails |
| Tests performed | `deploy-selftest-unit.sh` (all pass); the real `plan` command with a stubbed history (v0.4.0 applied): exit 3 before the change, exit 0 after |
| Commits / PR | Branch `feature/271-scan-truncate-trigger` |
