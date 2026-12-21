# Rulesets (D-73, amended by D-79)

**Applied by Lior on 21 Dec 2026.** Live ids, verified read-only on 21 Dec 2026 (`gh api repos/Lior-Karayev/porta/rulesets`): `main-integrity` 29622745, `main-restrict-updates` 29622898, `develop-integrity` 30089139, `release-tags` 30089141, all active. The verified rule details are in `../GITHUB_PROTECTION.md`. Ruleset changes are reserved for Lior (`AGENTS.md` §4.4); agents only verify them read-only.

Commands Lior used, in the order of `../ORCA_OPERATING_MODEL.md` §6.1 (kept for re-application and recovery):

1. Update existing rulesets in place (keeps their ids and history):
   `gh api -X PUT repos/Lior-Karayev/porta/rulesets/29622745 --input main-integrity.json`
   (but apply the `required_status_checks` rule only after the new CI jobs exist on `main`; first PUT a copy without it)
   `gh api -X PUT repos/Lior-Karayev/porta/rulesets/29622898 --input main-restrict-updates.json`
2. After `develop` exists: `gh api -X POST repos/Lior-Karayev/porta/rulesets --input develop-integrity.json`, same for `release-tags.json`.
3. Verify: `gh api repos/Lior-Karayev/porta/rules/branches/main` and `.../rules/branches/develop`.

Status-check contexts are the job names in `.github/workflows/flutter-ci.yml`. `strict` is on for `main` (a release must be tested on top of the current `main`) and off for `develop` (avoids rebase churn between three contributors; the PD re-verifies the merge result).

## Retired: `develop-review`

`develop-review.json` (one required approval on `develop`, admin bypass in pull-request mode) was removed by the PR that adds D-79. Under the integration-first model, an ordinary PR merges into `develop` once the required checks are green, with no approval, and review moves to post-merge quality assurance and the release review (`../ORCA_OPERATING_MODEL.md` §5.1, §5.4). Lior never applied it: on 21 Dec 2026 no ruleset named `develop-review` exists. Its content stays in Git history.
