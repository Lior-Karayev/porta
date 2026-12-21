### 2026-12-22 · Supabase session in secure storage, backup off, loopback spellings (W2, #162)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · QA source: `porta-project-director` (pre-release review A of develop `21dee0f`) |
| GitHub Issue | #162 (RQA-A-01, RQA-A-06) and the app part of #116 (RQA-A-03) |
| Work completed | `SecureSupabaseLocalStorage` and `SecureGotrueAsyncStorage` give the SDK session (refresh token included) and the PKCE verifier to secure storage, wired in `initializeSupabaseClient`, with a migration of a session that an earlier build left in `SharedPreferences` (copy, read back, remove; if secure storage is unusable the old copy is removed and the user signs in again); `android:allowBackup="false"` with data-extraction rules and backup rules that exclude every domain (device-to-device transfer needs them on Android 12+); a 3 s bound on the secure I/O before the first frame; sessions of other hosts scrubbed; iOS keychain `first_unlock_this_device`; `isLoopbackHost` parses the host (`0.0.0.0`, `inet_aton` forms, IPv6 spellings, IPv4-mapped, `.localhost`) for the production refusal; the D-69 history scan runs `git log -p -m` so merge diffs are scanned |
| Decisions | none |
| Problems encountered | Plain `git log -p` prints nothing for a merge commit, so a secret added in a merge resolution was never scanned; a test with an "evil merge" now proves it and fails without `-m`. The CI part of #116 (`fetch-depth: 0`) stays reserved for Lior |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop; an SDK-level test with a mocked secure-storage channel shows the old session moved by `initializeSupabaseClient`; a device check of the migration on an updated install is for Lior; see the PR for CI |
| Commits / PR | branch `feature/162-secure-session-storage` (PR "Closes #162") |
