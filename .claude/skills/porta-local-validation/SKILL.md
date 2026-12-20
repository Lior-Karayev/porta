---
name: porta-local-validation
description: Produce validation evidence that only a local machine or a device can produce (local Supabase/pgTAP before CI covers it, device or emulator runs, demo scripts) and post it on GitHub with the exact SHA. Use when an issue or PR is labelled validation or the Project Director reports a validation gap.
---

# Local validation evidence (own machine or device)

The PD never runs PR code; when CI cannot produce the evidence, the PD opens a `validation` issue (or a PR comment) with the commands and the SHA. The evidence comes from the SE's local run on the desktop (SQL, within the resource limits of `ORCA_OPERATING_MODEL.md` §2.5) or from a person's own machine or device. Produce it exactly:

1. `git fetch origin && git worktree add ../porta-wt/val-<N> <sha>` (detached at the named SHA; never a moving branch).
2. Run the requested commands, e.g.:
   - SQL: `supabase start` → `supabase db reset` → `supabase test db`
   - Flutter: `flutter test`, `flutter build apk --debug`
   - Device: run the PRD demo script on an emulator or phone; capture screenshots for UI claims
3. Post one comment on the PR or issue: SHA, machine (OS), tool versions (`flutter --version`, `supabase --version`), each command with exit status and counts (tests passed/failed/skipped), screenshots if relevant, and anything that could not be run.
4. Clean up: `supabase stop`, remove the worktree.

Evidence is valid only for the SHA it names. Report failures as they are; never edit results.
