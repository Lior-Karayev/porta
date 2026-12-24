### 2026-12-24 · Gemini review: no blocking finding from outdated library knowledge

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | Claude Code · reviewing: `Gemini review` on the pull request; Lior merges |
| GitHub Issue | none (Lior's instruction of 24 Dec 2026; follow-up of #245) |
| Work completed | One paragraph in the review instructions: not knowing a method or version is not proof that it is missing |
| Decisions | None new |
| Problems encountered | False High 15 on #221: Gemini said that the `register()` and `onRegistered` interfaces of `firebase_messaging` do not exist. They exist since 17.0.0, and Firebase recommends installation IDs instead of tokens (pub.dev and the Firebase migration guide, read 24 Dec 2026) |
| Tests performed | `test_review_gates.py` (35 tests), local. The effect on the model shows only in a live review of #221 after the merge |
| Commits / PR | Branch `fix/gemini-outdated-knowledge` |
