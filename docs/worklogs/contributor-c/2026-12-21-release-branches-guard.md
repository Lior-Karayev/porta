### 2026-12-21 · Release guard for release/v* and a Deno check that passes with no function (W1)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director (independent review), Lior (reserved) |
| GitHub Issue | none: Lior's decision of 21 Dec 2026 on the selective release (report `files/reviews/RELEASE-SELECTIVE-v0.4.0.md`, 2.4 and 4.1) |
| Work completed | `.github/scripts/release-guard.sh` (the Release guard job now calls it): besides `develop` and `hotfix/*`, a head `release/v*` may enter `main` when (1) its merge base is the current `main` head, (2) every commit in `main..head` has a `(cherry picked from commit X)` trailer with X reachable from `origin/develop`, or is listed by SHA in a "Backports" section of the PR body, (3) its `supabase/migrations` entries (blob id and name) have main's as a prefix and are a prefix of develop's (nothing of main deleted or edited), (4) the PR body has an "Independent review" line with a link and the full head SHA. The reserved-path report is kept; no protection or ruleset changes. `.github/scripts/ci-deno-functions.sh` (the Deno job calls it): no function with an `index.ts` passes with a notice; an `index.ts` without `deno.json`, or any failing fmt, lint or test, fails. `ci-selftest.sh` grows to 94 cases. Review round 1 (PR200-01 to -06): the migration rule compares blob ids; the Backports section and the review line are read from the visible body only (no HTML comment, no code block) and read at run time with `pull-requests: read`; every exempted commit is named in a `::warning` and the job summary, with an advisory patch-id comparison for cherry-picks; the review SHA is bounded; the Deno cases cover fmt, lint and a missing `deno` |
| Decisions | none new. The review rule is a line `Independent review: <link> <full 40-hex head SHA>`; any push changes the head and so asks for the review line again |
| Problems encountered | The guard script cannot see whether the linked report really is an independent review of that head, only that the PR body claims one for exactly this head; Lior's merge is the approval, as decided |
| Tests performed | `ci-selftest.sh` locally (94 cases pass); the workflow YAML parses; CI at the PR head |
| Commits / PR | branch `ci/release-branches` (reserved: `.github/**`, Lior merges) |
