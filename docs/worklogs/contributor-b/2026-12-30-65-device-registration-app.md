# 2026-12-30 — P-F05.3: the app side of the phone registration (#65)

- **Sprint:** Sprint 3 (27 Dec 2026 – 9 Jan 2027)
- **Contributor:** Avishag Yonatan (B)
- **AI agent:** Claude Code
- **Work done:** `DevicePushRegistration` registers the phone after the resident agrees, replaces a changed ID, removes the phone at sign-out and leaves the push service when it cannot be confirmed for the person who is signed in. The adapter for `register_device()` and `unregister_device()`. R286-1 to R286-4.
- **Decisions:** none new. The answer to the explanation is kept for each resident on each phone, and Android 12 and older, which do not ask, also register nothing without a "yes" (PRD §11). After the review of PR #314: repeats on a timer, calls that end after their time limit, and the real limit of an offline sign-out.
- **Problems:** the push service reports an ID also after a registration that the app asked for. A first version reacted to that and repeated a failing registration for ever; a test found it.
- **Not done:** the Firebase package, the Android configuration and the wiring (they wait for Lior), the explanation on the screen, the tap on a notification.
- **Tests:** see the PR.
- **Links:** issue #65
