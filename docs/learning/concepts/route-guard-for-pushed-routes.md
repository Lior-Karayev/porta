### Route guard for a route opened on top of another

| Field | Value |
|---|---|
| File | `lib/app/router.dart` |
| Class / method | `_AdminOnly.build`, `redirectForSession` |
| Explanation | A router redirect decides where a location may lead. A screen that was pushed on top of another page also needs its own check, because a later session change may be judged against the page underneath. |
| Why it is used here | An administrator can lose the role while the pending requests screen (S-08), opened from Settings, is visible (AC-10.14). |
| How it works in Porta | `_AdminOnly` listens to `SessionController`. When `isApprovedAdmin` becomes false it stops showing the screen and, after the frame, goes to Home. The server refuses the calls anyway; this only keeps the screen truthful. |
| Possible exam question | Why is the go_router redirect not enough to close a pushed screen, and why is navigation delayed with `addPostFrameCallback`? |
