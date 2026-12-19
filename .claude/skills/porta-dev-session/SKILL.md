---
name: porta-dev-session
description: Start, run and end a time-bounded Porta development session on a laptop - pick the next issue from GitHub Projects, work in an isolated worktree, checkpoint to GitHub, stop safely. Use when a person starts a Porta development session, says "continue", "resume", or gives a time budget.
---

# Porta development session (laptop)

Development runs only on the laptops. The desktop Project Director (PD) reviews; it never builds or runs code, and it does not wake you. GitHub is the only shared queue and memory.

## Start

1. Budget: take the time limit from the person (default 2 h) and the end time; note it.
2. Resume first: your open PRs (`gh pr list --author @me`), then the Project items whose field `Implementer` is your human or their laptop bot, with Status In progress, then Ready. Tasks are owned through `Implementer`, not GitHub assignees (`docs/team/ORCA_OPERATING_MODEL.md` §13.4). Once per laptop, `gh auth refresh -s read:project` (the Project commands need that scope). Use the board view "By Owner" (grouped by Implementer, https://github.com/users/Lior-Karayev/projects/3/views/13) or, with your human's name in place of Daniel: `gh project item-list 3 --owner Lior-Karayev --format json -L 500 --jq '.items[] | select(.implementer == "Daniel" or .implementer == "Laptop bot (Daniel)") | select(.status == "In progress" or .status == "Changes requested" or .status == "Blocked" or .status == "Ready") | "\(.content.number) \(.status) \(.title)"'`. Prefer the PD's open findings on your PRs and `validation` issues before new work.
3. Read the issue's latest `## Status` comment and the PR's latest PD review (marker `porta-pd:review`) to continue where the last session stopped. Check the head SHA it names against the branch.
4. One worktree per issue: `git fetch origin && git worktree add ../porta-wt/<issue> -b feature/<issue>-<slug> origin/develop` (or the existing branch).

## Work

Follow `porta-implement-issue`. Keep each PR small. Move the Project item to In progress.

## Checkpoint (every ~30 min and before stopping)

Commit and push work in progress to your branch (draft PR if none). Update **one** `## Status` comment on the issue (edit, do not add a new one): done, next step, blockers with owners, branch and head SHA, checks run with results. This is what the next session, the PD and your teammates rely on.

## End (budget reached or work done)

Finish the current small step, run the checks, push, update the Status comment and the Project status (In review when the PR is ready). Stop workers and Docker/Supabase containers you started (`supabase stop`). Never leave uncommitted work only on the laptop.
