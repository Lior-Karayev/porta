### 2026-12-21 · Deploy workflow follow-ups (W1, #124)

| Field | Value |
|---|---|
| Sprint | W1 (weekly package, 20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director and independent reviewers (reserved content) |
| GitHub Issue | #124 (follow-ups of #120 and #122) |
| Work completed | PR122-F24 `--skip-vault` on `db push` (dry run and apply); F25 a line break in the function list is refused (exit 10); F26 the setup script keeps wait timer, `prevent_self_review` and reviewers on a rerun (`-PreventSelfReview` and `-WaitTimer`, for `supabase-production` only); F27 `lint_bad` requires exit 1, new scan cases, stale wording; R6-01..R6-07 in `destructive-scan.py`; L1 CR stripped from psql output; PR120-R2-02 and R2-03 documented. Review rounds: dollar-quoted strings and upper-case or non-ASCII dollar tags stay whole when quoted identifiers are masked, masking runs before normalising, the trigger regex is linear |
| Decisions | none new. PR120-R2-03 (AGENTS.md 4.3) is a wording of Lior's own rule, for his confirmation |
| Problems encountered | The working tree has CRLF (autocrlf), so the bash self-test runs on an LF copy. Quoted identifiers and dollar-quoted strings cannot be masked by two separate passes: a `"` inside a string pairs with a later one, so the strings must be tokenised first and the masking must run before the text is lower-cased |
| Tests performed | `deploy-selftest-unit.sh` on an LF copy (Python 3.13, Git Bash): all cases pass (216 before this PR); the new cases fail against the previous scripts; the F26 PowerShell cases run locally and in `Deploy simulation`; database cases are the `Deploy simulation` job in CI |
| Commits / PR | PR into `develop` (retargeted after #122 merged); reserved content, merged by Lior |
