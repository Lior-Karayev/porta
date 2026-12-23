### Moving a stored session to a safer store (read back, then remove)

| Field | Value |
|---|---|
| File | `lib/core/backend/secure_supabase_storage.dart`, `lib/core/backend/supabase_client_factory.dart` |
| Class / method | `SecureSupabaseLocalStorage.initialize`, `SecureGotrueAsyncStorage` |
| Explanation | When an app changes where it keeps a secret, users of the old version already have it in the old place. A migration copies it, proves the copy works by reading it back, and only then deletes the old one, so a crash in the middle never loses the session. |
| Why it is used here | The SDK kept the refresh token in `SharedPreferences`, which Android backs up. Secure storage keeps it in the Keystore-protected area. The update must not sign everyone out, and must not leave a plain-text copy behind. |
| How it works in Porta | `initializeSupabaseClient` passes the secure store as the SDK's `localStorage`. At start `initialize` moves the old value; if secure storage fails, the old copy is deleted anyway and the user signs in again (fail closed). `android:allowBackup="false"` keeps the rest of the app data out of backups. |
| Possible exam question | Why is the old copy deleted even when the migration failed, and what does the user see? |
