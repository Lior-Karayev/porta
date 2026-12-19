# Proposed rulesets (D-73, not applied)

**Lior applies these rulesets himself** (and changes the default branch and creates `develop`), in the order of `../ORCA_OPERATING_MODEL.md` §6.1. An agent may run one of the commands below only when Lior has explicitly approved that exact command in his own words; a general or reported approval is not enough (`../GITHUB_PROTECTION.md`, "Who applies"; `AGENTS.md` §4.4). The commands, for Lior:

1. Update existing rulesets in place (keeps their ids and history):
   `gh api -X PUT repos/Lior-Karayev/porta/rulesets/29622745 --input main-integrity.json`
   (but apply the `required_status_checks` rule only after the new CI jobs exist on `main`; first PUT a copy without it)
   `gh api -X PUT repos/Lior-Karayev/porta/rulesets/29622898 --input main-restrict-updates.json`
2. After `develop` exists: `gh api -X POST repos/Lior-Karayev/porta/rulesets --input develop-integrity.json`, same for `develop-review.json` and `release-tags.json`.
3. Verify: `gh api repos/Lior-Karayev/porta/rules/branches/main` and `.../rules/branches/develop`.

Status-check contexts are the job names in `.github/workflows/flutter-ci.yml`. `strict` is on for `main` (a release must be tested on top of the current `main`) and off for `develop` (avoids rebase churn between three contributors; the PD re-verifies the merge result).
