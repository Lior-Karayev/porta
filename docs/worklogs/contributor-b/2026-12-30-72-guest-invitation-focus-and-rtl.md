# 2026-12-30 — S-11: findings of the review of #316 (#72)

- **Sprint:** Sprint 3 (27 Dec 2026 – 9 Jan 2027)
- **Contributor:** Avishag Yonatan (B)
- **AI agent:** Claude Code
- **Work done:** SEC-316-01 and 02, L2-1 to L2-4. "From" and "Until" keep the date before the time in Hebrew. A line break in a name becomes a space. The focus stays on "Check again" with large text too, and moves to the message when the button goes away. A screen reader is told that the app is checking.
- **Problems:** SEC-316-01 came from the fix of PR309-F5: the filter for texts from outside also removed the app's own direction marks around dates. The filter now runs only on texts from outside.
- **Tests:** see the PR.
- **Links:** issue #72, PR #316
