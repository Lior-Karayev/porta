### 2026-12-21 · Post-merge QA follow-ups: HAR token check, one cutoff per load, purge contract row (W1, #187)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #187 (PMQ-03, PMQ-04, PMQ-06; the other findings of the report are the FE's) |
| Work completed | `scripts/har_to_nfr02.py`: the `#` fragment warning now covers the whole HAR except response and post bodies (request and redirect URLs, any other link, header values, and `pages[].title`, where Chrome writes the page URL) and names the place (for example `log.pages[0].title`), never the value (PMQ-03). `--cutoff-ms` takes one value per load (`LABEL=MS`, repeatable, or `--cutoff-file` with `label,ms` rows); a bare number is accepted for a one-load run only, and a value that fits no load, or a run that gives values for only some loads, is exit code 2 (PMQ-04). An entry time that is not a number is exit code 2, not a traceback (PMQ-04). `docs/architecture/CONTRACTS.md` K15: the `rate_limit_purge` row now says "expired more than one minute before `p_at`", as the migration and the paragraph below it do (PMQ-06). `docs/testing/NFR_VERIFICATION_PLAN.md` 4.2 describes both changes |
| Decisions | none. The label of a load is the one the script prints (the path as given, plus `#n` for a HAR with several pages); the file name alone also matches |
| Problems encountered | A page title is free text, so the title check flags any `#` in it (a warning only, exit code unaffected); response bodies are skipped because CSS and JavaScript hold `#` in normal use |
| Tests performed | `python -I -m unittest discover -s scripts/tests` (22 passed: 13 before, 9 new; the 7 that cover the new behaviour fail on the old script) |
| Commits / PR | branch `feature/187-postmerge-qa-followups` (PR "Closes #187") |
