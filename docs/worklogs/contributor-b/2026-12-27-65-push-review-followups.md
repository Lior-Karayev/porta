### 2026-12-27 · P-F05.3, P-F05.4, P-F05.5: follow-ups of the reviews

| Field | Value |
|---|---|
| Sprint | Sprint 3 (27 Dec 2026 – 9 Jan 2027) |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #65 (also #63, #64, #71) |
| Work completed | Low and Medium findings of the reviews of #284, #274 and #275: a push lives 10 minutes, no redirects, more tests, a concurrency script, the duties of the app in CONTRACTS §18.7, PRD wording |
| Decisions | none new; the PRD edits need Lior's confirmation |
| Problems encountered | none open |
| Tests performed | pgTAP, `push_devices_concurrency.sh` (also without the lock, where it fails), Deno, `flutter test` |
| Commits / PR | branch `fix/65-push-review-followups` |
