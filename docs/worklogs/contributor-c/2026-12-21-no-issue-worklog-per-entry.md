### 2026-12-21 · Work log and Code Concepts: one file per entry (D-82)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | Claude Code (Orca worker dispatched by `porta-project-director`) · reviewing: Lior (reserved content, merged by Lior himself) |
| GitHub Issue | none (parallel-PR conflicts on `contributor-c.md` and `CODE_CONCEPTS.md`) |
| Work completed | Each new work-log entry is its own file in `docs/worklogs/contributor-{a,b,c}/`, and each new Code Concepts entry its own file in `docs/learning/concepts/`. The old files keep all earlier entries and gain a one-line note. Rule updated in `AGENTS.md` §8, `docs/team/WORKFLOW.md`, `README.md`; layout in `docs/worklogs/README.md`. This file is the first entry in the new layout |
| Decisions | D-82 (Proposed, effective when Lior merges) |
| Problems encountered | Six PRs on 21 Dec 2026 conflicted on the top of `contributor-c.md` (and two on `CODE_CONCEPTS.md`) after each merge into `develop`, which stopped CI |
| Tests performed | Documentation only: consistency check of every place that states the old rule (`rg`); no build |
| Commits / PR | PR "docs: one work-log file per entry (D-82)", branch `docs/worklog-per-entry` |
