# 2026-12-30 — P-F05.3: the explanation before the notification permission (#65)

- **Sprint:** Sprint 3 (27 Dec 2026 – 9 Jan 2027)
- **Contributor:** Avishag Yonatan (B)
- **AI agent:** Claude Code
- **Work done:** S-05 shows a short explanation with "Allow" and "Not now" after a permission is saved, once for each resident on each phone (rule 6, AC-06.47). Nobody sees it yet: `AppDependencies.entryPushConsent` stays empty until the push package exists.
- **Not done:** the same explanation on Home of a new phone. Home is Lior's screen; it is one widget, `EntryPushExplanation`.
- **Tests:** see the PR.
- **Links:** issue #65
