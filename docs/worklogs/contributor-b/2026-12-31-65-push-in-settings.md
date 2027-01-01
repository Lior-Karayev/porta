# 2026-12-31 — P-F05.3 and P-F05.4: this phone's notifications on S-12 (#65, #71)

- **Sprint:** Sprint 3 (27 Dec 2026 – 9 Jan 2027)
- **Contributor:** Avishag Yonatan (B)
- **AI agent:** Claude Code
- **Work done:** S-12 says when entry notifications are off on this phone ("Turn on") or blocked by Android ("Open settings"), AC-06.73 and AC-06.59. Findings PR314-F1 and F6 to F11: a sign-out during a registration leaves no row, an old leave no longer counts for a newer registration, and the known limits say what really happens. Nobody sees the row yet: no build has the push package.
- **Not done:** a registration that reaches the server after its time limit is a known limit (PRD §14). The check for Google Play services comes with the package.
- **Tests:** see the PR.
- **Links:** issues #65 and #71, PR #314
