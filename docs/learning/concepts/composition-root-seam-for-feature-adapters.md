### A composition-root seam: one file where feature owners connect their adapter

| Field | Value |
|---|---|
| File | `lib/app/supabase_features.dart` |
| Class / method | `SupabaseFeatureContext`, `SupabaseFeatures`, `buildSupabaseFeatures` |
| Explanation | The composition root is the one place that knows which concrete classes implement the interfaces. If every owner edits the same long constructor call there, their pull requests touch neighbouring lines and conflict. A seam is a small function that gets the shared things (the one client, the session, the clock) and returns the repositories, so each owner edits only their own line. |
| Why it is used here | Daniel and Avishag build their Supabase repositories from the one shared `SupabaseClient`, which is otherwise a private local variable of `_createSupabase` (readiness audit TR-09). |
| How it works in Porta | `_createSupabase` builds the client and the session, calls `buildSupabaseFeatures(context)` and copies the fields into `AppDependencies`. A field that stays null keeps its screen in the empty state. The gate repository is the first user. |
| Possible exam question | Why does the seam receive the client instead of letting each feature create its own `SupabaseClient`? |
