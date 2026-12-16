# Configuration names (no values)

This file lists **names only**. Never write a value here or anywhere in the repository.

## 1. App configuration (public values, still not committed)

Passed to the Flutter app with `--dart-define-from-file=config/local.json`. Copy
`config/local.example.json` to `config/local.json` (ignored by `config/.gitignore`) and fill in the
values that Lior hands out.

| Name | Meaning | Where the value lives |
|---|---|---|
| `SUPABASE_URL` | URL of the Supabase project | `config/local.json` on each developer machine |
| `SUPABASE_ANON_KEY` | The **anon** (publishable) key. Safe to ship in the app because row-level security protects the data, but it is not committed | `config/local.json` on each developer machine |

The app never receives any name from section 2.

## 2. Server-only secrets

These live **only** as Supabase Edge Function secrets on the hosted project (set by the Supabase
management role with `supabase secrets set` or the dashboard). They never go into the app, the
repository, `config/local.json`, CI, or an agent's machine. For local Edge Function testing, a
developer may keep a throwaway local file `supabase/functions/.env` (ignored by Git) with test values
only, never production values.

| Name | Meaning |
|---|---|
| `SUPABASE_SERVICE_ROLE_KEY` | Service-role key. Bypasses row-level security. Edge Functions only |
| `GUEST_IP_HMAC_KEY` | Key for hashing guest IP addresses (HMAC) |
| `FCM_SERVICE_ACCOUNT` | Firebase Cloud Messaging service-account JSON, for push notifications |

Names above follow the current architecture documents. The CTO's list (LIO-85) is authoritative; update
this file when it is final.

## 3. Rule of thumb

If a value can read or write data without row-level security, it is server-only. If you are unsure,
treat it as server-only and ask Lior.
