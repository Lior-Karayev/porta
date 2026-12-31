# 2026-12-31 — P-F05.3: the notification names nobody (#65, RC3)

- **Sprint:** Sprint 3 (27 Dec 2026 – 9 Jan 2027)
- **Contributor:** Avishag Yonatan (B)
- **AI agent:** Claude Code
- **Work done:** the push message has a general text without the names of the guest and the gate. The PRD of P-F05.3 and CONTRACTS §18.7 say so.
- **Decisions:** Lior's release condition RC3 of 31 Dec (#65). The database function `entry_push_targets` still returns the names, because dropping its columns needs a `DROP FUNCTION`; the module does not read them.
- **Problems:** none.
- **Tests:** see the PR.
- **Links:** issue #65
