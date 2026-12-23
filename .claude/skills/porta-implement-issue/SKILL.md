---
name: porta-implement-issue
description: Implement one Porta GitHub issue - PRD and contract checks, code and tests in the owner's scope, local validation, PR to develop with risk line and evidence, answering review findings. Use for a Porta implementation, fix or docs issue already claimed through porta-task-workflow.
---

# Implement a Porta issue

Finding, claiming and the Project fields (Status, Implementer, Integrated) are in `porta-task-workflow`; claim the issue there first. This skill covers the work itself.

## Before coding

- The issue's Project field `Implementer` is your human (claimed through `porta-task-workflow`) and the issue is in their scope (D-39, D-57: Lior P-F01, P-F06, shared infra; Daniel P-F02, P-F04; Avishag P-F03, P-F05). Lior's agents never implement P-F02–P-F05.
- New feature work needs an approved Feature PRD (15 sections, D-41; `porta-feature-prd-review`). No PRD → write or update it first as a `docs/` PR, not code.
- Read only the relevant sections: issue acceptance criteria, PRD §8/§11/§13, `docs/architecture/CONTRACTS.md` rows for contracts you touch, decisions cited.
- Dependencies: if blocked-by work is not on `develop`, build against the agreed contract with fakes, or pick another Ready issue. Do not wait.

## Coding rules

- Stay inside your feature folders; a change to a shared contract or another owner's code is a separate issue for its owner (or an `integration/` PR they review). Follow the change procedure in `CONTRACTS.md` §3.
- Migrations: forward-only, your own tables only, each RPC with a pgTAP test; shared vectors in `test/fixtures/*.json`.
- Never use remote Supabase or service-role keys (except the DB engineer role under D-70 once effective); never commit secrets.

## Validate locally

`dart format --set-exit-if-changed .` · `flutter analyze` · `flutter test` · SQL: `supabase start && supabase db reset && supabase test db` · device behaviour: run on an emulator or phone (see `porta-local-validation`).

## Pull request to develop

Title `<type>(<feature>): <outcome>`; body: `Closes #N` (or `Refs #N` for partial work), summary, risk line (`porta-risk-and-eligibility`), contracts touched, tests with counts and SHA, local-only evidence (pgTAP, device) with results, limitations. Integration-first (D-79): an ordinary PR is squash-merged into `develop` once every required check is green at its head; you merge it only when your human tells you to, and never with reserved content or a destructive migration (`AGENTS.md` §4.2; checks in `porta-task-workflow` §7). Review follows in the PD's post-merge QA.

## Findings

Answer each PD finding on the PR (fixed in `<sha>` or disagree with evidence). Push new commits; never force-push after review starts. A changed head makes earlier reviews stale: ask the PD for re-review ("Review PR #N"). Corrective issues from post-merge QA are new tasks with you as `Implementer`.
