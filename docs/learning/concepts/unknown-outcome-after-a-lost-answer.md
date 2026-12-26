### An unknown outcome is not a failure (read again after a lost answer)

| Field | Value |
|---|---|
| File | `lib/features/activity/presentation/entry_notifications_tile.dart` |
| Class / method | `_EntryNotificationsTileState._set`, `_read` |
| Explanation | When a request to a server times out, the app knows only that no answer came. The change may have been stored or not. Treating every error as "not saved" can show a wrong value. |
| Why it is used here | The switch on S-12 must never show a value that the server does not have (P-F05.4 rule 4). |
| How it works in Porta | After a failed save the tile calls `allEntriesOn()` again and shows that answer. If this read fails too, the state becomes `notLoaded`: no position, only Retry. |
| Possible exam question | The resident turns the switch off and the connection drops. Why is putting the switch back to "on" not always correct? |
