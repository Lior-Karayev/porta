---
name: porta-dev-session
description: Start, run and end a time-bounded Porta development session directed by a person on their own machine - pick the next issue from GitHub Projects, work in an isolated worktree, checkpoint to GitHub, stop safely. Use when a person starts a Porta development session, says "continue", "resume", or gives a time budget.
---

# Porta development session (human-directed, own machine)

This skill is for sessions a student directs on their own machine (Lior's laptop included). Lior's autonomous agents run on the desktop as Orca bots (D-76) with their own skills. The Project Director reviews; it never wakes you. GitHub is the only shared queue and memory.

## Start

1. Budget: take the time limit from the person (default 2 h) and the end time; note it.
2. Resume first: your open PRs (`gh pr list --author @me`), then issues assigned to you in the Project with Status In progress, then Ready (`gh issue list --assignee @me --label ready`). Prefer the PD's open findings on your PRs and `validation` issues before new work.
3. Read the issue's latest `## Status` comment and the PR's latest PD review (marker `porta-pd:review`) to continue where the last session stopped. Check the head SHA it names against the branch.
4. One worktree per issue: `git fetch origin && git worktree add ../porta-wt/<issue> -b feature/<issue>-<slug> origin/develop` (or the existing branch).

## Work

Follow `porta-implement-issue`. Keep each PR small. Move the Project item to In progress.

## Checkpoint (every ~30 min and before stopping)

Commit and push work in progress to your branch (draft PR if none). Update **one** `## Status` comment on the issue (edit, do not add a new one): done, next step, blockers with owners, branch and head SHA, checks run with results. This is what the next session, the PD and your teammates rely on.

## End (budget reached or work done)

Finish the current small step, run the checks, push, update the Status comment and the Project status (In review when the PR is ready). Stop workers and Docker/Supabase containers you started (`supabase stop`). Never leave uncommitted work only on your machine.
