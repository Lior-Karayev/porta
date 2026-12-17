# Configuration names (no values)

This file lists **names only**. Never write a value here or anywhere in the repository.

## 1. App configuration (public values, still not committed)

Passed to the Flutter app with `--dart-define-from-file=config/local.json`. Copy
`config/local.example.json` to `config/local.json` (ignored by `config/.gitignore`) and fill in the
values that Lior hands out.

| Name | Meaning | Where the value lives |
|---|---|---|
| `PORTA_BACKEND` | Which backend the app talks to: `local` or `supabase`. In development an empty or absent value means `local`; set `supabase` to use the shared project. Production accepts `supabase` only (D-60, P-F01 AC-14.17) | `config/local.json` on each developer machine |
| `SUPABASE_URL` | URL of the Supabase project | `config/local.json` on each developer machine |
| `SUPABASE_PUBLISHABLE_KEY` | The **publishable** key (replaces the legacy anon key, D-60). Safe to ship in the app because row-level security protects the data, but it is not committed. It is the **only** key allowed in client config: no secret or `service_role` key goes in `local.json` | `config/local.json` on each developer machine |

The app never receives any name from section 2.

## 2. Server-only secrets

Server-only secrets never go into the app, the repository, `config/local.json`, CI, or an agent's
machine. Two kinds exist:

**Provided by Supabase automatically.** Supabase injects `SUPABASE_URL`, `SUPABASE_ANON_KEY` and
`SUPABASE_SERVICE_ROLE_KEY` into every Edge Function. Nobody sets them with `supabase secrets set`
(the CLI skips names starting with `SUPABASE_`). The service-role key still must never leave the
Edge Function environment. The app-side name is `SUPABASE_PUBLISHABLE_KEY` (Lior, LIO-104, D-60). The Edge Function names here are
Supabase platform names and may change with Supabase's publishable/secret key model (LIO-85).

**Custom secrets.** Set only on the hosted project, by the Supabase management role, with
`supabase secrets set` or the dashboard. For local Edge Function testing, a developer may keep a
throwaway `supabase/functions/.env` (ignored by Git) with test values only, never production values.

| Name | Kind | Meaning |
|---|---|---|
| `SUPABASE_SERVICE_ROLE_KEY` | Automatic | Service-role key. Bypasses row-level security. Edge Functions only |
| `GUEST_IP_HMAC_KEY` | Custom | Key for hashing guest IP addresses (HMAC) |
| `FCM_SERVICE_ACCOUNT` | Custom | Firebase Cloud Messaging service-account JSON, for push notifications |

Names above follow the current architecture documents. The CTO's list (LIO-85) is authoritative; update
this file when it is final.

## 3. Rule of thumb

If a value can read or write data without row-level security, it is server-only. If you are unsure,
treat it as server-only and ask Lior.
