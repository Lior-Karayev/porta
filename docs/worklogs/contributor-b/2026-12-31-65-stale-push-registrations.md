# 2026-12-31 — P-F05.3: a phone that was left stops getting pushes (#65, RC2)

- **Sprint:** Sprint 3 (27 Dec 2026 – 9 Jan 2027)
- **Contributor:** Avishag Yonatan (B)
- **AI agent:** Claude Code
- **Work done:** looked at the ways to deal with registrations that nobody removed. The server now sends only to a phone whose sign-in session still exists, and only for 30 days after it last registered.
- **Decisions:** for Lior to confirm: rule 8 of the PRD and the 30 days. Not chosen: data messages that the app shows itself, because Firebase expects a visible notification for urgent messages and slows down apps that show none. Proposed for later, with the Firebase package: a job of Android that leaves the push service when the connection returns, also while Porta is closed.
- **Problems:** an offline sign-out does not end the session on the server, so only the 30 days limit that case.
- **Tests:** see the PR.
- **Links:** issue #65
