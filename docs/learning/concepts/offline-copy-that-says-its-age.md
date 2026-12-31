### Offline copy that says its age (a saved list is not the current one)

| Field | Value |
|---|---|
| File | `lib/features/permissions/data/local/permission_cache.dart`, `lib/features/permissions/presentation/permissions_controller.dart` |
| Class / method | `PermissionCache`, `PermissionsController.load()` |
| Explanation | A cache keeps the last answer of the server so that the app can show something without a connection. The answer may be out of date, so the app keeps the time with it, shows that time, and never acts on the copy. |
| Why it is used here | NFR-14: the resident sees their permissions without a connection, and changes are blocked. The status was computed by the server's clock, so an old copy could say "Active" for a permission that has ended. |
| How it works in Porta | The server is always asked. After a good answer the list is saved with the user, the community and the time. While the first answer is awaited, the copy is shown with "Updating. Last updated"; when the server could not be reached, with "Offline: last updated". Both times it has no actions. The repository itself never answers from the copy, because sharing an invitation must check the current status. The copy holds guest names, so it is deleted at sign-out and when somebody else uses the phone. |
| Possible exam question | Two loads run at the same time and the older one answers last. What goes wrong, and how does the call counter in `load()` prevent it? |
