### A mark before a change in two places

| Field | Value |
|---|---|
| File | `lib/features/activity/data/device_push_registration.dart` |
| Class / method | `DevicePushRegistration`, `_syncOnce` and `_leave` |
| Explanation | Two systems must change together, but no transaction covers both. The app writes down that it has started, makes the changes, and removes the note only when the last one is confirmed. Every step may run twice without harm (it is idempotent), so repeating is always safe. |
| Why it is used here | A phone that gets pushes is known to the push service, which delivers, and to Porta's server, which decides who receives. If the connection drops between the two, they disagree. A resident who signs out offline would leave a phone that still receives the entry notifications of the previous resident. |
| How it works in Porta | The mark is saved before the first registration, first without an owner. It names the resident only after the server confirmed them. When the phone cannot be confirmed for the person who is signed in, the app leaves the push service, which needs no session, and deletes the mark only after that succeeded. |
| Possible exam question | Why is the mark written before the registration and deleted after the end of it, and not the other way round? |
