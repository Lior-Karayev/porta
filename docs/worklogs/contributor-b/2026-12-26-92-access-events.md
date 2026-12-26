### 2026-12-26 · P-F05.2: the activity log on the server

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W3 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #92, #93 |
| Work completed | Tables `access_events` and `device_tokens`; `record_gate_receipt`, `record_rate_limit_summary` and `list_my_access_events`; the contract that Daniel confirmed is CONTRACTS section 18; error codes, two enums and the role-matrix row |
| Decisions | none new |
| Problems encountered | `destructive-scan.py` reports the trigger that refuses `TRUNCATE`, because it looks for the word. The trigger stays (AC-06.61) and the PR says so |
| After the review | A summary must start on a full minute; shorter `push_token`; clearer contract on account deletion, locks and what the trigger covers; tests no longer depend on the year |
| Tests performed | pgTAP on the local stack, all files; two-session script with 30 parallel calls; `flutter test` |
| Commits / PR | branch `feature/92-access-events` |
