### Neutral answers against account enumeration

| Field | Value |
|---|---|
| File | `lib/features/auth/data/supabase/recovery_error_mapper.dart`, `supabase_auth_repository.dart` |
| Class / method | `mapRecoveryError` (returns `null` for the request step), `requestPasswordReset` |
| Explanation | A screen that answers differently for a known and an unknown email lets an attacker list who has an account (enumeration). The defence is one answer for both, including for errors that only one of them can produce. |
| Why it is used here | AC-14.35: an unknown address, a mailer refusal on the hosted project and the per-address email limit (which GoTrue answers only for a real account) must look exactly like success. A network error is still reported, so a real outage is not hidden. |
| How it works in Porta | `mapRecoveryError` returns `null` for `email_address_not_authorized`, `unexpected_failure`, status 500 without a code, `user_not_found` and `over_email_send_rate_limit` at the request step; the repository swallows exactly those and returns normally, and S-01 shows the same confirmation. |
| Possible exam question | Why is a rate-limit answer from the IP limiter shown to the user while the per-address email limit is hidden? |
