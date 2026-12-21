### A recovery session that is not a sign-in (PKCE reset link)

| Field | Value |
|---|---|
| File | `lib/features/auth/data/supabase/supabase_auth_repository.dart`, `supabase_client_auth_port.dart`, `lib/features/auth/domain/recovery_link.dart` |
| Class / method | `SupabaseAuthRepository.requestPasswordReset`, `openRecoveryLink`, `completePasswordReset`; `SupabaseClientAuthPort.exchangeRecoveryLink` |
| Explanation | PKCE (Proof Key for Code Exchange) ties a one-time code to the install that asked for it: the app keeps a secret (the code verifier) and the server accepts the code only together with it. A reset link that opens on another phone has no verifier and fails. |
| Why it is used here | A reset email must not let anyone who sees the link set the password from somewhere else, and the temporary session the link creates must never count as being signed in (AC-14.36, AC-14.37). |
| How it works in Porta | `resetPasswordForEmail` stores the verifier on this install. `openRecoveryLink` exchanges the code from the deep link; the SDK then holds a session that the app does not publish, whose saved record is removed, and that `completePasswordReset` ends after `updateUser(password)`. A link opened on another install fails with `AuthRecoveryLinkFailure`. |
| Possible exam question | Why does the app not show Home after a valid reset link, although the SDK holds a session for the user? |
