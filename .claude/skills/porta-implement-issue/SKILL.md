---
name: porta-implement-issue
description: Implement one Porta GitHub issue on the laptop - PRD and contract checks, code and tests in the owner's scope, local validation, PR to develop with risk line and evidence, answering review findings. Use for any Porta implementation, fix or docs issue whose Implementer is your human.
---

# Implement a Porta issue (laptop)

## Before coding

- The issue's Project field `Implementer` is your human or their laptop bot (view "By Owner"; only epics and submission features carry an assignee, the parent feature's, `ORCA_OPERATING_MODEL.md` §13.4), and the issue is in their scope (D-39, D-57: Lior P-F01, P-F06, shared infra; Daniel P-F02, P-F04; Avishag P-F03, P-F05). Lior's agents never implement P-F02–P-F05.
- New feature work needs an approved Feature PRD (15 sections, D-41; `porta-feature-prd-review`). No PRD → write or update it first as a `docs/` PR, not code.
- Read only the relevant sections: issue acceptance criteria, PRD §8/§11/§13, `docs/architecture/CONTRACTS.md` rows for contracts you touch, decisions cited.
- Dependencies: if blocked-by work is not on `develop`, build against the agreed contract with fakes, or pick another Ready issue. Do not wait.

## Coding rules

- Stay inside your feature folders; a change to a shared contract or another owner's code is a separate issue for its owner (or an `integration/` PR they review). Follow the change procedure in `CONTRACTS.md` §3.
- Migrations: forward-only, your own tables only, each RPC with a pgTAP test; shared vectors in `test/fixtures/*.json`.
- Never use remote Supabase or service-role keys (except the DB engineer role under D-70 once effective); never commit secrets.

## Validate locally (laptop only)

`dart format --set-exit-if-changed .` · `flutter analyze` · `flutter test` · SQL: `supabase start && supabase db reset && supabase test db` · device behaviour: run on an emulator or phone (see `porta-local-validation`).

## Pull request to develop

Title `<type>(<feature>): <outcome>`; body: `Closes #N`, summary, risk line (`porta-risk-and-eligibility`), contracts touched, tests with counts and SHA, local-only evidence (pgTAP, device) with results, limitations. Squash-merge happens after review; you may merge your own PR only when the eligibility rules are met by someone else's review.

## Findings

Answer each PD finding on the PR (fixed in `<sha>` or disagree with evidence). Push new commits; never force-push after review starts. A changed head makes earlier reviews stale: ask the PD for re-review ("Review PR #N").
