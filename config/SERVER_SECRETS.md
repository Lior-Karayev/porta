# Configuration names (no values)

This file lists **names only**. Never write a value here or anywhere in the repository.

## 1. App configuration (public values, still not committed)

Passed to the Flutter app with `--dart-define-from-file=config/local.json`. Copy
`config/local.example.json` to `config/local.json` (ignored by `config/.gitignore`) and fill in the
values of the hosted project, which are the repository variables `PORTA_SUPABASE_URL` and
`PORTA_SUPABASE_PUBLISHABLE_KEY` of `Lior-Karayev/porta` (`gh variable get <name> -R Lior-Karayev/porta`,
collaborator access needed).

| Name | Meaning | Where the value lives |
|---|---|---|
| `PORTA_BACKEND` | Which backend the app talks to: `local` or `supabase`. In development an empty or absent value means `local`; set `supabase` to use the shared project. Production accepts `supabase` only (D-60, P-F01 AC-14.17) | `config/local.json` on each developer machine |
| `SUPABASE_URL` | URL of the Supabase project | `config/local.json` on each developer machine |
| `SUPABASE_PUBLISHABLE_KEY` | The **publishable** key (replaces the legacy anon key, D-60). Safe to ship in the app because row-level security protects the data, but it is not committed. It is the **only** key allowed in client config: no secret or `service_role` key goes in `local.json` | `config/local.json` on each developer machine |
| `PORTA_INVITE_BASE_URL` | Base URL of the invitation link the app builds and shares (scheme, host and path prefix, ending in `/`; no token). Hosted on Firebase Hosting (D-68, CONTRACTS C13); the host is a placeholder until Lior sets up Hosting. The host must be one **the team controls**: whoever runs the page at that address can read the token of every link opened there. Until Firebase Hosting exists, use a reserved name (`https://guest.example/i/`, development builds only) or leave it empty. Valid values: `https`, a path that ends in `/`, no user info, query or `#`; the full rule is in the P-F03.2 PRD §11. A public value, not a secret | `config/local.json` on each developer machine; the release build define |

The app never receives any name from section 2.

## 2. Server-only secrets

Server-only secrets never go into the app, the repository, `config/local.json` or an agent's
machine. They go into CI only as the deployment secrets of D-77 (below), which live only in GitHub
environments. Three kinds exist:

**Provided by Supabase automatically.** Supabase injects `SUPABASE_URL`, `SUPABASE_ANON_KEY` and
`SUPABASE_SERVICE_ROLE_KEY` into every Edge Function. Nobody sets them with `supabase secrets set`
(the CLI skips names starting with `SUPABASE_`). The service-role key still must never leave the
Edge Function environment. The app-side name is `SUPABASE_PUBLISHABLE_KEY` (Lior, LIO-104, D-60). The Edge Function names here are
Supabase platform names and may change with Supabase's publishable/secret key model (LIO-85).

**Custom secrets.** Set only on the hosted project, by Lior (credentials are reserved), with
`supabase secrets set` or the dashboard. For local Edge Function testing, a developer may keep a
throwaway `supabase/functions/.env` (ignored by Git) with test values only, never production values.

| Name | Kind | Meaning |
|---|---|---|
| `SUPABASE_SERVICE_ROLE_KEY` | Automatic | Service-role key. Bypasses row-level security. Edge Functions only |
| `GUEST_IP_HMAC_KEY` | Custom | Key for hashing guest IP addresses (HMAC) |
| `FCM_SERVICE_ACCOUNT` | Custom | Firebase Cloud Messaging service-account JSON, for push notifications |
| `PORTA_GUEST_ORIGIN` | Custom, a public value | The address of the guest page, for example `https://<project>.web.app`. The Edge Function `invitation-status` lets only a page from this address read its answer (CORS; CONTRACTS §19). Without it the guest page shows "could not check" for every link |

**Deployment secrets (D-77).** Used only by the `Supabase deploy` workflow. They live only in the
GitHub environments `supabase-plan` and `supabase-production` (both restricted to the branch `main`),
set by Lior with `.github/scripts/setup-supabase-environments.ps1`. No agent and no machine holds them.

| Name | Environment | Meaning |
|---|---|---|
| `SUPABASE_DB_URL` | `supabase-plan` | Connection string of the read-only role `porta_plan` (reads the hosted migration history) |
| `SUPABASE_DB_URL` | `supabase-production` | Connection string of the write role, used only by the deploy job after Lior's approval |
| `SUPABASE_ACCESS_TOKEN` | `supabase-production` | Supabase CLI access token, used by the deploy job |
| `BACKUP_PASSPHRASE` | `supabase-production` | Encrypts the pre-deploy backup |
| `SUPABASE_PROJECT_REF` | both (a variable, not a secret) | Project reference |

Names above follow the current architecture documents. The CTO's list (LIO-85) is authoritative; update
this file when it is final.

## 3. Rule of thumb

If a value can read or write data without row-level security, it is server-only. If you are unsure,
treat it as server-only and ask Lior.
