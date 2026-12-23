### 2026-12-23 · Project Director merge authority, freeze lifted, selective releases (D-86)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | Claude Code (Orca worker dispatched by `porta-project-director`) · reviewing: an isolated independent reviewer (PR #224); Lior merges |
| GitHub Issue | none (Lior's instruction of 23 Dec 2026) |
| Work completed | Recorded D-86 and amended the rules it changes: merge authority, the end of the D-85 freeze, and selective releases with their migration-order rule. After the independent review of `7974410`: findings R1–R5, R7 and R8 fixed; R6 (workflow file headers) left for a separate `.github/**` PR. Added Lior's rule that findings below High do not hold Daniel's or Avishag's work (D-86 part 5); their next task's issue counts as the required issue |
| Decisions | D-86 (Proposed, effective when Lior merges) |
| Problems encountered | A release cannot skip an earlier-timestamped migration: the release guard and the deploy plan both refuse it. Documented in operating model §5.2; no workflow changed |
| Tests performed | Documentation only: search for every place that states the old rule; no build |
| Commits / PR | Branch `docs/pd-merge-authority-selective-releases` |
