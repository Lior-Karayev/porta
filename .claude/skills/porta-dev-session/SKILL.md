---
name: porta-dev-session
description: Start, run and end a time-bounded Porta development session on a contributor's machine - take the time budget, pick and claim the next task through porta-task-workflow, work in an isolated worktree, checkpoint to GitHub, stop safely. Use when a person starts a Porta development session with a time budget, says "resume", or asks to stop or wrap up a session.
---

# Porta development session (contributor's machine)

This skill is for sessions a student directs on their own machine (Lior's laptop included). Lior's autonomous agents run on the desktop as Orca bots (D-76) with their own skills. The desktop Project Director (PD) reviews and runs post-merge QA (D-79); it never wakes you. GitHub is the only shared queue and memory.

## Start

1. Budget: take the time limit from the person (default 2 h) and the end time; note it.
2. Find, resume and claim the task with **`porta-task-workflow`** (identify the contributor, list their tasks by `Implementer`, resume Changes requested / In progress first, then pick a Ready task, claim it). Do not pick tasks any other way.
3. Read the issue's latest `## Status` comment and the PR's latest PD review (marker `porta-pd:review`) to continue where the last session stopped. Check the head SHA it names against the branch.
4. One worktree per issue: `git fetch origin && git worktree add ../porta-wt/<issue> feature/<issue>-<slug>` for the branch the claim pushed (or `-b feature/<issue>-<slug> origin/develop` if you claim inside the worktree).

## Work

Follow `porta-implement-issue`. Keep each PR small. Project fields are set as `porta-task-workflow` says.

## Checkpoint (every ~30 min and before stopping)

Commit and push work in progress to your branch (draft PR if none). Edit your **one** status comment on the issue (the one with the `porta-claim` marker; never add a new one): done, next step, blockers with owners, branch and head SHA, checks run with results. This is what the next session, the PD and your teammates rely on.

## End (budget reached or work done)

Finish the current small step, run the checks, push, update the status comment and the Project fields (`porta-task-workflow`: In review when the PR is open; release the claim if you will not continue the task). Stop workers and Docker/Supabase containers you started (`supabase stop`). Never leave uncommitted work only on the local machine.
