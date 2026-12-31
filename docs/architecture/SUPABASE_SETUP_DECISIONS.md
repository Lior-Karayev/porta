# Supabase setup: decisions to take before the project and schema exist

> **Status: Proposed.** Every item below is a recommendation by the CTO agent (Paperclip, Lior Co.) for Lior. Nothing here is decided, and nothing here is recorded as `Confirmed` anywhere. Lior answers each `SB-xx` item, and the answers are recorded in `docs/decisions/DECISION_LOG.md` by a separate PR. Until then the PRDs and `BACKEND_ARCHITECTURE.md` stay as they are.
>
> Written 16 Dec 2026 (LIO-85), from the LIO-78 review round: PR #20 ([review](https://github.com/Lior-Karayev/porta/pull/20#issuecomment-7748018791)), PR #21 ([review](https://github.com/Lior-Karayev/porta/pull/21#issuecomment-7748019691)) and PR #22 ([review](https://github.com/Lior-Karayev/porta/pull/22#issuecomment-7748020516)). It answers the Supabase rows of GitHub issue #23. No Supabase project, key, package or migration is added by this document. No paid service is proposed. No credential is written here.
>
> **Revised 17 Dec 2026 (LIO-146)** after the Database & Supabase Engineer's advisory review (LIO-138, [PR #28 comment](https://github.com/Lior-Karayev/porta/pull/28#issuecomment-7798278530), [PR #31 comment](https://github.com/Lior-Karayev/porta/pull/31#issuecomment-7798271905)): one membership-helper contract shared with `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` (§4, §5, finding A / F1), sequences and table grants in the privilege baseline (§5, B / F2), both SB-11 options side by side (§8, D), the token-test byte counts (§8, C), and the configuration names Lior confirmed in D-60 (SB-05, SB-06, §4, §10). Everything stays `Proposed`. §11 maps each finding to its fix.
>
> **Revised again 17 Dec 2026 (LIO-165)** after the Database & Supabase Engineer's follow-up review (LIO-149, [PR #28 comment](https://github.com/Lior-Karayev/porta/pull/28#issuecomment-7800170194)) and the QA re-review (LIO-148): the table catch-all in §5 now uses `has_table_privilege` and `has_any_column_privilege` over `pg_class` instead of `information_schema.role_table_grants` (Medium); the membership-gate catch-all compares function OIDs, not names; server-only RPCs are named as outside that catch-all; two wording fixes. Still `Proposed`; §11 lists the changes.
>
> **Updated 17 Dec 2026 (LIO-146, Lior's answers).** §1 has a "Lior's answer" column. SB-01, SB-03 to SB-06, SB-09 to SB-11 and SB-15 are answered (D-60, D-62 to D-71 in PR #35, and LIO-145 for SB-11). SB-13 is replaced by D-70. SB-02 (a fact), SB-07, SB-08, SB-12 and SB-14 stay **Open**. Two more changes: §5 now specifies the mandatory membership regression tests as an acceptance criterion of the baseline, and §8 and §10 follow PR #38 (the token helpers as the earliest migration). §11 lists the changes.

**Who does what.** Lior decides. Under D-57, Lior owns the shared infrastructure and the shared schema (project setup, the `supabase/` folder, the harness, the privilege baseline, `users`, `communities`, `gates`). Daniel writes the P-F02 and P-F04 migrations and functions. Avishag writes the P-F03 and P-F05 ones. This document only fixes the rules their work follows.

## Contents

1. [Decisions for Lior at a glance](#1-decisions-for-lior-at-a-glance)
2. [Free-plan facts, checked on the provider's pages (C1)](#2-free-plan-facts-checked-on-the-providers-pages-c1)
3. [Checks still open at setup time (C2)](#3-checks-still-open-at-setup-time-c2)
4. [What the app-side swap really changes (C3)](#4-what-the-app-side-swap-really-changes-c3)
5. [Privilege model: who may write what (C4)](#5-privilege-model-who-may-write-what-c4)
6. [The owner's invitation link at rest (B2, C5)](#6-the-owners-invitation-link-at-rest-b2-c5)
7. [Request keys and replays (A4, A5, C7)](#7-request-keys-and-replays-a4-a5-c7)
8. [One SQL helper for the token and its digest (B5)](#8-one-sql-helper-for-the-token-and-its-digest-b5)
9. [Keeping app-made tokens local-only (B3)](#9-keeping-app-made-tokens-local-only-b3)
10. [The first backend PR and the secrets Lior provisions](#10-the-first-backend-pr-and-the-secrets-lior-provisions)
11. [Traceability: review finding → section](#11-traceability-review-finding--section)
12. [Follow-ups this PR does not make](#12-follow-ups-this-pr-does-not-make)

---

## 1. Decisions for Lior at a glance

Each line is one decision. The section gives the options and the reasons. "Blocks" says which work cannot start before the answer. **"Lior's answer"** shows where Lior has already answered: his answers to the LIO-86 decision cards are recorded in `docs/decisions/DECISION_LOG.md` by PR #35 (D-62 to D-71, **not merged yet**), and SB-11 was decided in LIO-145. This document records no decision itself; where Lior has answered, his answer replaces the recommendation, and only the rows marked **Open** still need him.

| ID | Decision | Recommendation (CTO) | Lior's answer | Blocks | § |
|---|---|---|---|---|---|
| SB-01 | How many hosted projects | **One** hosted project for the demo. Everyone develops and tests on the local stack. The second free slot stays empty as a spare | **Decided:** as recommended (D-71); the project already exists (D-62). Amended by D-89: `develop` builds may also connect to it | Project creation | 2 |
| SB-02 | Region of the hosted project | The region nearest to Israel offered in the creation dialog (expected: Frankfurt, `eu-central-1`) | **Open, a fact only:** the project already exists, so its region is fixed; Lior tells us which it is and it is recorded (D-71) | Latency tests (O-4) | 2 |
| SB-03 | Who may open the dashboard, and with which role | Lior: owner. Daniel and Avishag: the lowest role that can read logs and run the SQL editor, if the Free plan offers one; otherwise owner-level access only for Lior, and the others work locally | **Decided:** as recommended (D-71) | Dashboard invites | 10 |
| SB-04 | Auth email on the hosted project | **Turn off "Confirm email"** for the demo project. The built-in mailer sends only to the organisation's own members, 2 per hour. Password reset by email (FR-01) stays in P-F01.2: demonstrated on the local stack with the mail inbox, and on the hosted project only with organisation-member addresses; other addresses get the neutral answer (D-81) | **Decided:** as recommended (D-71), recovery amended by D-81 | P-F01 backend adapter | 3 |
| SB-05 | API keys | Use the **new publishable and secret keys**, not the legacy `anon` and `service_role` JWT keys, which Supabase deprecates in early 2027 | **Decided:** new keys (D-69); the app reads the publishable key as `SUPABASE_PUBLISHABLE_KEY` (D-60) | P-F01 adapter, Edge Functions | 2, 4 |
| SB-06 | How the app gets the backend kind, URL and key | `--dart-define-from-file` with the git-ignored `config/local.json` and an example file with empty values | **Decided:** names `PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` (D-60, final in D-69); git-ignored `--dart-define-from-file`, AC-13.15 (b)/(c) re-scope and `supabase_flutter` approved (D-60, D-69) | App adapters | 4 |
| SB-07 | Identity mapping | `AppUser.id` = `auth.uid()` as a lowercase UUID string. A `profiles` row (D-67) created by a trigger. Role and membership read from the tables, never from user metadata or JWT claims | **Open** (D-71) | Every feature adapter | 4 |
| SB-08 | Privilege model for the **feature** tables | **No table privileges** for `anon` and `authenticated` on feature tables; every write and every feature read goes through `SECURITY DEFINER` RPCs; helpers in a non-exposed schema; each rule asserted in pgTAP | **Open** (D-71). D-67's SB-18 already decides this for the four shared tables only | Every feature migration | 5 |
| SB-09 | How the owner's link is stored | **Owner-only RPC access plus Vault encryption** of the link. Fallback: an HMAC-derived token | **Decided:** option B, Vault, subject to check O-8; option C comes back to Lior if Vault is unavailable (D-65) | P-F03 schema (E-07) | 6 |
| SB-10 | Request-key column and replay rule | `text` with a 32-hex check, unique per resident. Compare the normalised stored columns instead of a payload hash. Return `createRequestId` in `PermissionView` | **Decided:** compare stored normalised fields, explicit `p_from_draft`, conditional on Daniel confirming which fields are mutable (D-66); key format per SB-20 (D-67) | P-F02 create functions | 7 |
| SB-11 | Where the token helper lives | One helper set in `porta_private`, in the shared baseline | **Decided** (Lior, LIO-145; D-71): in the **baseline**, owned by the **Database & Supabase Engineer**; P-F03 and P-F04 call the same implementation and the same contract tests (D-64 vectors, PR #36). Implemented by PR #38 as the earliest migration | P-F03 and P-F04 functions | 8 |
| SB-12 | How "local-only" code is enforced | Split the local wiring into `lib/app/dependencies_local.dart` and add an import-boundary test that runs inside the existing `flutter test` job (no CI workflow change) | **Open** (D-71) | Shared-infra task | 9 |
| SB-13 | Who deploys migrations and Edge Functions to the hosted project | (Was: Lior only) | **Replaced by D-70:** the Database & Supabase Engineer deploys routinely, production included, from the latest merged `main` after reviews, tests and CI; destructive operations, data loss, billing, paid services, credential rotation and administrative-access changes still need Lior. D-70 is `Proposed` until Lior merges PR #35, which he approved. **Amended by D-76 and D-77** (effective when Lior merges #120; the deploy path once #122 is merged): the desktop Supabase Engineer dispatches the `Supabase deploy` workflow; the deploy credentials live only in the GitHub environments `supabase-plan` and `supabase-production`, and no agent holds them | First hosted deploy | 10 |
| SB-14 | Client-IP header, if the setup probe finds no trustworthy header | Decide only if the probe fails (§3, check O-1) | **Open, only if O-1 fails.** The IP rule itself is decided (D-68: only the platform's documented trusted header, no raw IP stored) | P-F04 rate limits | 3 |
| SB-15 | What "warm" means for NFR-01 | Measure cold and warm Edge Function calls separately and report both; NFR-01 stays measured on warm calls, as it says "warm page" | **Decided:** as recommended (D-71) | P-F04 performance tests | 3 |

---

## 2. Free-plan facts, checked on the provider's pages (C1)

Checked on **16 Dec 2026** by the CTO agent on Supabase's public pages. Each figure replaces the "from memory" figures of `BACKEND_OPTIONS_Q09.md`, P-F02 §11.4 and P-F04 §11.4. All three documents now agree with this table (§12 lists the wording follow-ups).

| Item | Free plan, as published | Source (checked 16 Dec 2026) | What it means for Porta |
|---|---|---|---|
| Active projects | "Limit of 2 active projects." Paused projects do not count | <https://supabase.com/pricing>, <https://supabase.com/docs/guides/platform/billing-faq> | One demo project is enough (SB-01). Keep the second slot free |
| Inactivity pause | "Free projects are paused after 1 week of inactivity." A paused project is restored with one click; the pausing guide gives a restore window of up to 1 year (a 2024 changelog said 90 days) | <https://supabase.com/pricing>, <https://supabase.com/docs/guides/platform/free-project-pausing> | R-05 stands. Keep the day-before check (NFR-13). Plan for the shorter 90-day window to be safe |
| API requests | "Unlimited API requests" | <https://supabase.com/pricing> | S-10 polling is not limited by request count, only by egress |
| Egress | 5 GB included, plus 5 GB cached egress | <https://supabase.com/pricing> | P-F04 §11.4's estimate (about 7 MB per hour of S-10 polling) fits |
| Edge Function invocations | 500,000 per month. Every call counts, whatever its status code; `OPTIONS` preflight calls do not | <https://supabase.com/pricing>, <https://supabase.com/docs/guides/platform/manage-your-usage/edge-function-invocations> | Guest visits use 2–4 calls each. Far below the quota |
| Database size | 500 MB per project | <https://supabase.com/pricing> | Far above demo data |
| Auth monthly active users | 50,000 | <https://supabase.com/pricing> | Far above three developers and demo users |
| File storage | 1 GB | <https://supabase.com/pricing> | Not used |
| Going over a quota | An email and a **grace period**; after it, **restrictions**: API requests answer HTTP 402, projects may be paused or made read-only. Data is not deleted. Paid plans list overage prices; the Free plan lists none | <https://supabase.com/docs/guides/platform/billing-faq>, <https://supabase.com/kb/faqs/platform/exceed-egress-quota> | Matches D-38: going over **blocks**, it does not bill, as long as no payment method is attached (D-34). A restriction during a demo is the real risk, so watch the usage page before demos |
| Payment method | Neither page lists a payment method as a requirement of the Free plan. Card payment is the only payment type for paid plans | <https://supabase.com/pricing>, <https://supabase.com/docs/guides/platform/billing-faq> | Never add one (D-34). At sign-up, confirm that none is asked for and write that into the setup PR |
| API keys | Publishable key (`sb_publishable_…`): "safe to expose" in a mobile app. Secret key (`sb_secret_…`): server only, bypasses RLS. `anon` and `service_role` are their legacy versions, **deprecated in early 2027** | <https://supabase.com/docs/guides/api/api-keys> | SB-05: start with the new keys, so nothing has to be migrated around M2 (30 Jan 2027) |
| Edge Function limits | Memory 256 MB. Wall clock 150 s (Free). **CPU time 2 s** per worker (async I/O not counted). Request idle timeout 150 s. 100 functions per project. Cold starts are not documented | <https://supabase.com/docs/guides/functions/limits> | The gate-open function does little CPU work, so 2 s is enough. Cold starts must be measured (§3, O-4) |
| Auth email (built-in mailer) | **2 emails per hour**, same on every plan. **Sends only to addresses that are members of the organisation's team**; others get "Email address not authorized". Best effort, for non-production use | <https://supabase.com/docs/guides/auth/rate-limits>, <https://supabase.com/docs/guides/auth/auth-smtp> | Sign-up confirmation and password reset do not work for demo users (SB-04) |
| Auth rate limits | Sign-up and sign-in: 30 requests per 5 minutes per IP. Token requests (including refresh): 150 per 5 minutes per IP | <https://supabase.com/docs/guides/auth/rate-limits> | A class demo from one Wi-Fi network shares one IP: 30 sign-ins per 5 minutes is the ceiling. Spread demo sign-ins, or raise the limit in the dashboard (free setting) |
| Local stack | Runs in containers: Docker Desktop, Podman, Rancher Desktop, OrbStack or colima. An experimental native runtime exists for Linux and Apple-silicon macOS | <https://supabase.com/docs/guides/local-development/cli/getting-started> | Every contributor who runs backend tests needs one of these (§3, O-3) |
| pgTAP | Available; `supabase test db` runs every `.sql` file in `supabase/tests/database/` | <https://supabase.com/docs/guides/database/testing> | The harness of P-F04 §13.1 uses it as written |

**SB-01: how many hosted projects. Decided: option A (D-71); the project already exists (D-62).**

- *Option A (recommended): one hosted project* for the demo and the course submission. All development and all tests run on each contributor's local stack. Nobody points a debug build at the hosted project with test data. The second free slot stays empty, so a broken project can be replaced without deleting the first.
- *Option B: two hosted projects* (shared development and demo). Uses both free slots, doubles the pause checks, and leaves no spare.
- *Amended by D-89 (31 Dec 2026):* still one hosted project, but `develop` builds may now connect to it for integration and demonstrations, so the sentence of option A about debug builds no longer applies. Destructive and automated database tests stay local ([environments](../operations/ENVIRONMENTS.md)).
- *Option C: no hosted project until Sprint 4.* Too late: P-F04's latency (G5) and the client-IP check (O-1) can only be measured on the hosted platform.

**SB-02: region. Open, a fact only (D-71):** the project already exists, so its region is fixed; Lior tells us which region it is, and it is recorded. NFR-01 asks for ≤ 2 s at the 95th percentile on Fast 4G. Edge Functions run near the caller, but every gate opening also talks to the database, so the database should be close to Israel. Recommendation: the nearest region the creation dialog offers (expected: Frankfurt). The region cannot be changed later without a new project.

---

## 3. Checks still open at setup time (C2)

These cannot be settled by reading documentation. Each one is run once on the local stack or the new hosted project, and its result is written into the setup PR. None needs a payment method.

| ID | Check | How to run it | Pass condition | If it fails |
|---|---|---|---|---|
| O-1 | **Trusted client-IP header in Edge Functions** (PD-F04-13, FD-04.06, AC-08.27) | Deploy a throw-away function to the hosted project that returns every request header (never the body). Call it from two networks: once plainly, once with forged `X-Forwarded-For`, `X-Real-IP` and `CF-Connecting-IP` values. Delete the function afterwards | One header always carries the caller's real address and is never replaced by the forged value. Public reports (a 2025 community thread, unanswered by Supabase) say that a forged `X-Forwarded-For` value is kept and the real address is **appended**, and that `cf-connecting-ip` carried the real address | **SB-14.** Option 1: use the right-most `X-Forwarded-For` entry added by the platform, if the probe shows it is stable. Option 2: drop the per-IP limit for invalid links and rely on the per-invitation limit only (amends NFR-06, Lior's decision). Never use a client-controlled value |
| O-2 | **FCM HTTP v1 credential** (FD-04.14, PD-F04-10) | Check that the Firebase project of D-55 (Spark, no billing) can create a service account key for Cloud Messaging | A service-account JSON key can be created and FCM sends a test message from the local stack | The legacy FCM server key no longer exists, so there is no simpler credential. If a key cannot be created, push (FR-29, Should) waits; the gate still opens |
| O-3 | **Container runtime on every contributor machine** (R7) | Each contributor runs `supabase start` and `supabase test db` on an empty project | Both run on Lior's, Daniel's and Avishag's machines | Use Podman (free) or the experimental native runtime. If neither works, that contributor's backend tests run on a teammate's machine until a CI job exists (a High CI change by Lior) |
| O-4 | **Edge Function cold starts and time limits vs NFR-01** (G5, PD-F04-12) | 50 calls to the deployed `gate-open` function after ≥ 15 minutes idle, and 50 warm calls, from the NFR-01 device | Warm calls meet NFR-01. The cold result is recorded | **SB-15.** NFR-01 says "warm page". The recommendation is to read it as a warm function too, and to report the cold numbers separately. The 2 s CPU limit is not a risk: retries wait on I/O, which does not count |
| O-5 | **Auth email** (P-F01, FR-01) | With "Confirm email" on, sign up with an address outside the organisation | Expected to fail: "Email address not authorized" | **SB-04.** Option A (recommended): turn "Confirm email" off for the demo project. Sign-up still needs an administrator's approval (FR-02), so an unconfirmed address gains nothing. Option B: a free custom SMTP provider: a new external account and a new secret, checked for no-card first (D-38). Option C: add testers to the organisation: gives them dashboard access, so no |
| O-6 | **Publishable key and Edge Function JWT checks** | On the local stack, call a function with the publishable key and `verify_jwt` on and off | Known behaviour recorded in the setup PR | The guest functions (`gate-open`, `invitation-status`) take no sign-in, so they are deployed with `verify_jwt = false` in `supabase/config.toml` and check their own input. To verify: whether the new publishable key passes `verify_jwt` |
| O-7 | **Postgres time-zone data** (A3 of PR #20) | `select now() at time zone 'Asia/Jerusalem'` and the canary of P-F02 §13.2 (`2027-03-26T00:00Z` → 03:00 +03:00) on the hosted project | The canary passes | Record the server's tzdata next to the `timezone 0.9.4` package's version in P-F02 §13.2 |
| O-8 | **Vault from a `SECURITY DEFINER` function** (only if SB-09 picks Vault) | On the local stack, create and read one secret from a function owned by `postgres`, and check the same on the hosted Free project. Then try to read `vault.decrypted_secrets` as `anon`, as `authenticated`, and as `service_role`, and record each result | Both work; `anon` and `authenticated` cannot read it. The `service_role` result is **recorded, not required**: if it can read, the secret key is as sensitive as the links (the SB-09 "does not protect against" row) | SB-09 falls back to option C (§6) |

---

## 4. What the app-side swap really changes (C3)

`BACKEND_OPTIONS_Q09.md` §4 and P-F02 §11.3 say that the swap "changes only `lib/app/dependencies.dart`" and "no screen changes". The second half holds: screens talk to interfaces. The first half does not. The swap also needs:

1. **A new `BackendKind.supabase`** in `lib/core/config/app_config.dart`, read from configuration.
2. **A reworked AC-14.17 guard** in `AppDependencies.create`, following the rules Lior confirmed in D-60 (PR #27; being implemented by PR #30 and PR #33, both still open when this was written):

   | Build | `BackendKind.local` | `BackendKind.supabase` |
   |---|---|---|
   | development (debug) | allowed, **default** when `PORTA_BACKEND` is not given | allowed, only when selected explicitly |
   | demo (profile, or release with `PORTA_DEMO=true`) | allowed, **the only choice** | **refuses to start** |
   | production (release without `PORTA_DEMO`) | **refuses to start** (unchanged), no silent fallback | **required**; refuses to start if `SUPABASE_URL` or `SUPABASE_PUBLISHABLE_KEY` is missing or empty |

   `isDemoMode` is `false` in the Supabase branch, so the Demo Mode banner, D-49's auto-approval and "Simulate entry" are unreachable there. Tests: the existing flavor tests plus "production + supabase + empty key → throws", "demo + supabase → throws" and "production + supabase + config → builds".
3. **`Supabase.initialize(...)` in `lib/main.dart`** before `AppDependencies.create`, only in the Supabase branch.
4. **One `data/supabase/` adapter and one mapper per feature**, each written by its owner (D-57): auth (Lior), community and gates (Lior), permissions (Daniel), invitations (Avishag), activity and notification settings (Avishag). The offline cache of FD-02.14 belongs to the permissions adapter.
5. **Error mapping.** Each RPC raises `raise exception '<failure-code>' using errcode = 'P0001'` with the app's failure code as the message (for example `permission-not-found`). Each adapter maps that message to its sealed failure, and maps network errors to `…-unavailable`. One convention for all features.

**SB-06: how the app gets the backend kind, URL and key. Decided: option A (D-60, D-69).** The repository is **public**, so whatever is committed is published.

**Already decided (D-60, Lior, 16 Dec 2026, recorded in PR #27):** the build-time names are `PORTA_BACKEND`, `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (the publishable key replaces the legacy `SUPABASE_ANON_KEY`); privileged or secret keys never go into the client; `supabase_flutter` is approved; and the P-F06 AC-13.15 and P-F01 AC-14.17 amendments are approved, to be applied by a separate PM PR. The options below only choose **how the values reach the build**. (Supabase reserves the `SUPABASE_` prefix for **Edge Function secrets** only, see `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §8; a Dart define with that prefix is not affected.)

- *Option A (recommended):* the three **non-secret** defines, `PORTA_BACKEND` (`local` or `supabase`), `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`, passed with `--dart-define-from-file=config/local.json`. That file is git-ignored; `config/local.example.json` with empty values is committed. Only `lib/main.dart` and `app_config.dart` read them. The publishable key is designed to be public (it ships inside every APK anyway), but keeping it out of the public repository avoids advertising the endpoint to anyone who would drain the free quota.
- *Option B:* commit the URL and publishable key as Dart constants. Simplest; Supabase says it is safe. It publishes the project's endpoint in a public repository, and every quota-draining abuse becomes a demo risk (402 restrictions, §2).
- *Option C:* fetch the configuration at runtime. Needs a second service. No.

Option A relies on the **P-F06 AC-13.15 re-scope that D-60 approved** (today the criterion allows only `PORTA_DEMO` and `PORTA_DEBUG_SIGNED_IN`; the PM's separate PR applies the wording). What the re-scope must say:

- **(b)** allows exactly the three names above, and still fails on any other define.
- **(c)** allows `supabase_flutter` (free, open source, MIT; it brings in `http`, `app_links` and `shared_preferences`). Firebase stays limited to D-55's re-scope.
- **(a)** also scans for `sb_secret_[0-9A-Za-z_-]+` and for a JWT whose payload says `"role":"service_role"`, in history and in tracked files. The secret key never reaches the app or the repository (NFR-08).

**SB-07: identity mapping (P-F01, D-57). Open (D-71).** Under D-67 (SB-16) the user record is split: read `public.users` below as `profiles` (id, full name) plus `community_members` (role, status, community), `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §2.

- **`public.users`** (E-02): `id uuid primary key references auth.users (id) on delete cascade`, `full_name`, `role`, `membership_status`, `community_id uuid null references public.communities (id)`. The email stays in `auth.users`; the adapter reads it from the session.
- **Creation:** an `after insert` trigger on `auth.users` inserts the row with role `RESIDENT`, membership `NONE` and no community (`BACKEND_ARCHITECTURE.md` §8). It copies `full_name` from the sign-up metadata after trimming it and checking its length, and nothing else.
- **`AppUser.id`** = `auth.uid()` as text: the lowercase hyphenated UUID. **`AppUser.communityId`** = `users.community_id`. Local demo IDs (32 hex characters) are never migrated: local data stays on the device.
- **Authorisation reads the table, not the token.** `raw_user_meta_data` can be changed by the signed-in user through `auth.updateUser`, so role, membership and community are **never** read from it. Custom JWT claims are not used either: a removed resident (FR-05) would keep a valid token until it expires, and the table changes at once.
- **Server-side `CommunityContext`: two kinds of helper, two contracts** (finding A of the database review; the same text is in `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §2.4). Each returns (`user_id`, `community_id`, `role`, `membership_status`) for `auth.uid()`'s active membership.

  | Helper (all in `porta_private`, executable by no client role) | No membership | `PENDING`, `REJECTED`, `REMOVED` | `APPROVED` | Called by |
  |---|---|---|---|---|
  | `current_member()` | **zero rows**, never raises | the row, with its status, never raises | the row | **only** `get_my_session()` (so the app can show the matching state screen), the two helpers below, and, for one use that guards no data, `ai_note_provider_exhausted()` (whether a report counts, CONTRACTS.md section 11.5). **Never** used as an authorisation check |
  | `require_approved_member()` | raises `permission-not-allowed` | raises `permission-not-allowed` | the row | **every feature RPC starts with it**, and every shared RPC for approved members (`get_community_context()`, `list_active_gates()`) |
  | `require_admin()` | raises `permission-not-allowed` | raises `permission-not-allowed` | the row if `role = 'ADMIN'`, otherwise raises `permission-not-allowed` | every administrator RPC (`list_pending_members()`, `decide_member()`) |

  `permission-not-allowed` is raised as `raise exception 'permission-not-allowed' using errcode = 'P0001'` (the error convention, item 5 above). The client-callable RPC `public.get_community_context()` returns `id`, `name` and `time_zone` for an approved member. The app's `SupabaseCommunityContext` calls it.
- **Guest paths have no `auth.uid()`.** The server-only RPCs called by the Edge Functions (`request_gate_open`, `get_invitation_status`) find the permission's owner through the invitation and read that owner's membership row directly; any status other than `APPROVED` makes the request `SUSPENDED` (FR-05). That lookup is written by its feature owner (D-57) and is not one of the helpers above.
- **The client never sends `residentId` or `communityId`.** Every RPC takes them from `require_approved_member()` or `require_admin()` (FD-02.01).

---

## 5. Privilege model: who may write what (C4)

**Why RLS is not enough.** Row-level security decides which **rows** a role sees or changes. It cannot stop a resident who may update their own permission row from also writing `used_openings` or `stored_status` in that row. FD-02.11 ("row-level rules deny those writes") must therefore be enforced by **privileges**: the client role simply has no write privilege on these tables, and every write goes through a function.

**Supabase defaults.** Supabase sets default privileges so that new tables and functions in `public` are granted to `anon` and `authenticated`, and Postgres grants `EXECUTE` on every new function to `PUBLIC`. The baseline migration revokes these explicitly, so the result does not depend on the defaults. The setup PR records `select grantee, privilege_type from information_schema.role_table_grants where table_schema = 'public'` before and after, as evidence. That view does not show grants to `PUBLIC` or column grants, so the guarantee is the `has_table_privilege` catch-all below, not this listing.

**SB-08, recommended model. Open for the feature tables (D-71);** the four shared tables are decided by D-67 (SB-18 option A). The `service_role` column below lists only what the baseline *adds*. The baseline revokes from `anon` and `authenticated` only, so the secret key (`service_role`) keeps Supabase's default table grants, unless a feature's migration revokes them (`permissions`, `recurrence_rules`, `invitations`, `access_events` and `device_tokens` do), and bypasses RLS: "RPC-only" in this table does **not** mean "also for the secret key". That is why the key lives only in Edge Functions (§10).

| Object | `anon` | `authenticated` | `service_role` | Read and write path |
|---|---|---|---|---|
| The four shared tables (`profiles`, `communities`, `community_members`, `gates`; D-67) | none | **none** (Lior chose SB-18 option A, D-67) | — | Read and written only through the shared RPCs of `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §2.6 (`get_my_session()`, `list_active_gates()`, …) and the sign-up trigger. RLS enabled, no policy |
| `permissions`, `recurrence_rules`, `invitations`, `access_events`, rate-limit buckets, device tokens | **none** | **none** (no `select`, `insert`, `update` or `delete`) | — | Only through RPCs. The reads too: FD-02.17 already needs server-computed views, which a table select cannot give |
| Client RPCs (`create_one_time_permission`, `create_recurring_permission`, `list_my_permissions`, `get_permission`, `suspend_permission`, `resume_permission`, `cancel_permission`, `set_notify_on_entry`, `link_for`, `list_my_access_events`, `get_community_context`, device-token registration, `ai_draft_authorize` (D-75, called by `ai-draft` with the caller's JWT)) | none | `execute` | — | `SECURITY DEFINER`, `SET search_path = ''`, owner from `auth.uid()` through `require_approved_member()` (the first statement of each RPC, §4 SB-07) |
| Server-only RPCs (`request_gate_open`, `get_invitation_status`) | none | none | `execute` | Called only by the Edge Functions with the secret key (FD-04.06) |
| Helpers in **`porta_private`**: `create_invitation`, the status, window and next-window functions, the token helpers (§8), `porta_now()`, `current_member()`, `require_approved_member()`, `require_admin()` | none | none | none | Called only from inside the definer functions. The schema is not in the API's exposed schemas, so it has no `/rpc` endpoint at all |

**Rules for every function** (each one is checked in pgTAP, below):

1. `SECURITY DEFINER`, owned by `postgres`, with `SET search_path = ''`. Every name inside is schema-qualified (`public.permissions`, `porta_private.porta_now()`, `extensions.gen_random_bytes(...)`). `pg_catalog` is still searched implicitly.
2. `REVOKE EXECUTE ON FUNCTION … FROM PUBLIC, anon, authenticated;` then `GRANT EXECUTE … TO authenticated` (client RPCs) or `TO service_role` (server-only RPCs). A client RPC has no `service_role` grant (CONTRACTS.md §15.2, #66).
3. The owner and the community come from `porta_private.require_approved_member()` (or `require_admin()` for administrator RPCs), called as the function's first statement, never from a parameter. `current_member()` does not raise and is not an authorisation check: only `get_my_session()` calls it directly (§4, SB-07). The one exception to this rule is `ai_note_provider_exhausted()` (P-F06.3, CONTRACTS.md section 11.5): it takes no argument, returns nothing, and reads `current_member()` only to decide whether the caller's report counts.
4. Every table in `public` has RLS **enabled**, even where no grant exists. With no policy, RLS denies everything, which is a second line of defence if a grant is ever added by mistake.
5. Default privileges are revoked once in the baseline migration, with **two kinds of statement**, because a schema-scoped revoke cannot remove a global default (PostgreSQL adds the per-schema defaults to the global ones; the QA review reproduced this on PostgreSQL 17):
   - **Global, no `in schema`:** `alter default privileges for role postgres revoke execute on functions from public;`. This is the statement that removes the built-in `EXECUTE` for `PUBLIC`, and it covers `porta_private` as well as `public`.
   - **Per schema, for Supabase's own grants:** `alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;`, `… revoke all on sequences from anon, authenticated;` and `… revoke execute on functions from anon, authenticated;` (Supabase grants these per schema; since #66 `20270111100000` also revokes the default `EXECUTE` of `service_role` on new functions). **The sequence statement matters:** the database review reproduced on the Supabase image that, without it, a new identity or serial sequence in `public` still gives `anon` and `authenticated` `USAGE`, `SELECT` and `UPDATE` (`rwU`), even though tables and functions come out clean.
   - Supabase also sets default privileges for the role `supabase_admin`. The baseline covers `postgres`, the owner of every Porta object (rule 1). On the hosted project, Lior runs the read-only query `select * from pg_default_acl` once **before and once after** the baseline migration, and the setup PR records both results; the statements are repeated `for role supabase_admin` only if that query shows entries that still apply to objects Porta creates.
   - These defaults are a convenience. **The guarantee is rule 2 and the catch-all tests below**: every function revokes `EXECUTE` explicitly, and the catch-alls fail on any function, table or sequence that a client role can reach.
6. `anon` and `authenticated` get **no `USAGE` on `porta_private`**. `has_function_privilege` does not look at schema `USAGE`, so this is asserted separately (`schema_privs_are('porta_private', 'anon', array[]::text[])`, same for `authenticated`).

**pgTAP assertions** (in `supabase/tests/database/`, written with the migration that adds the object):

- `table_privs_are('public', '<table>', 'authenticated', array[]::text[])` and the same for `anon`, for every RPC-only table.
- `function_privs_are('public', '<rpc>', array[<arg types>], 'anon', array[]::text[])`, and `array['EXECUTE']` for the role that should have it.
- `is_definer('public', '<rpc>', array[<arg types>])`.
- **Catch-all tests** that cover functions added later:
  - no `SECURITY DEFINER` function in `public` lacks `search_path=""` in `pg_proc.proconfig`, and **no function at all in `porta_private`** lacks it, `porta_now()` and the token helpers included (`is_empty(…)`). The test must be **null-safe**: a function with no `SET` clause has `proconfig` null, so `not (p.proconfig @> array['search_path=""'])` is null and silently skips it; the required form is `not coalesce(p.proconfig @> array['search_path=""'], false)`. PR #38 ships a first version of this catch-all for `porta_private` at head `ccf7c43` in the non-null-safe form, so until it is fixed it catches only a function whose `SET` clause pins `search_path` to something else, not one with no `SET` clause at all;
  - no function in `public` is executable by `anon` (`is_empty(…)` over `has_function_privilege('anon', oid, 'EXECUTE')`), except an empty allow-list;
  - no function in `porta_private` is executable by `authenticated` or `anon` (`has_function_privilege`), **and** neither role has `USAGE` on the schema (rule 6);
  - every table in `public` has `relrowsecurity = true`;
  - **no table, column or sequence privilege for a client role:** for every relation in `pg_class` whose schema is `public` or `porta_private` and whose `relkind` is `r`, `p`, `v`, `m` or `f` (tables, partitioned tables, views, materialised views, foreign tables), and for each role `anon` and `authenticated`, both `has_table_privilege(role, oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN')` and `has_any_column_privilege(role, oid, 'SELECT, INSERT, UPDATE, REFERENCES')` are false (each function is true if the role holds **any** privilege in the list; `MAINTAIN` exists from PostgreSQL 17, the hosted major version Lior confirmed in D-67), with an **empty** allow-list: Lior chose SB-18 option A (D-67), so no client role has any table privilege, and the `select` rows for `users` and `gates` in the table above do not apply (K-08); **and** no sequence (`relkind = 'S'`) in those schemas is usable by either role (`has_sequence_privilege(role, oid, 'USAGE, SELECT, UPDATE')` is false). These functions see what the role can really do, so they also catch a `grant … to public` and a column-level grant. `information_schema.role_table_grants` misses both (the database review, LIO-149, showed `has_table_privilege('anon', …)` true for a table granted to `PUBLIC`, and `has_any_column_privilege('authenticated', …)` true for a column grant, with no row in that view). Without this catch-all, a table is protected only by the `table_privs_are` written with its own migration.
- **Membership regression tests: mandatory, an acceptance criterion of the baseline** (finding A; Lior's requirement in LIO-145). **The shared migration that adds the membership helpers (§10 step 2; `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §5.2 step 4) does not merge unless these rows exist and pass in `supabase test db`**, and every later feature migration that adds a client RPC does not merge unless it adds its rows (the OID catch-all below fails otherwise). **One row per caller state per protected RPC family**:

  | Caller state | `require_approved_member()` and its family: `get_community_context()`, `list_active_gates()`, every feature RPC | `require_admin()` and its family: `list_pending_members()`, `decide_member()` |
  |---|---|---|
  | **No membership** (signed in, no row) | raises `permission-not-allowed`, writes nothing | raises `permission-not-allowed`, writes nothing |
  | **`PENDING`** | raises `permission-not-allowed`, writes nothing | raises `permission-not-allowed`, writes nothing |
  | **`REJECTED`** | raises `permission-not-allowed`, writes nothing | raises `permission-not-allowed`, writes nothing |
  | **`REMOVED`** | raises `permission-not-allowed`, writes nothing | raises `permission-not-allowed`, writes nothing |
  | **Approved `RESIDENT`** | passes (positive control) | raises `permission-not-allowed`, writes nothing |
  | **Approved member of another community** (the caller is `APPROVED` in A; the target object, member or gate belongs to B) | refused, writes nothing: an object ID of B gives the family's not-found code (for example `permission-not-found`), never B's data; a list returns only A's rows | `list_pending_members()` returns only A's requests; `decide_member()` on a user of B raises `community-not-pending` and writes nothing |
  | **Approved `ADMIN` of the same community** | passes | passes (positive control) |

  **Caller role for the admin column.** For the `require_admin()` family, the `PENDING`, `REJECTED` and `REMOVED` callers have **`role = 'ADMIN'`** on their row, so the test fails a `require_admin()` that checks the role and ignores the status (with `RESIDENT` rows the role check would refuse first and every cell would pass); the refusal of a `RESIDENT` stays covered by its own row, the approved `RESIDENT` above. For the `require_approved_member()` family the role does not change the expected result.

  The helpers themselves get the same rows, called directly with the caller's claims, and `current_member()` gets its own rows: zero rows for no membership, and the row with its status for each of the four statuses, with no exception. Each feature owner adds the rows of this table for each of their RPCs (D-57); the shared rows are written with the baseline. **Where `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §10 already lists a case (tests 3 and 4), that list is extended, not duplicated.**
- **Gate catch-all** (since #66 this is the role matrix, `97_role_matrix_contract_test.sql`, CONTRACTS.md §15). The test file names each RPC it covers by **signature**, as a `regprocedure` (for example `'public.decide_member(uuid, text)'::regprocedure`), not by name. A catch-all compares those function OIDs with the OID of every function in `public` for which `has_function_privilege('authenticated', oid, 'EXECUTE')` is true, so a new RPC without its rows fails the suite, and so does a new **overload** of a covered name with another argument list. The only exceptions are the RPCs a user without an approved membership must be able to call, `get_my_session()`, `join_community()` and `cancel_join()` (`SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §2.6), also listed by signature, which have their own tests there. The server-only RPCs (`request_gate_open`, `get_invitation_status`) are outside this catch-all **by design**: they are executable by `service_role` only (the `function_privs_are` rows above), have no `auth.uid()`, and their owner and permission checks are the feature owners' tests (D-57).
- **Behaviour tests** run as `authenticated` with a resident's claims (`set local role authenticated; set local request.jwt.claims = '{"sub": "<uuid>", "role": "authenticated"}'`): `update public.permissions set used_openings = 0` and `insert into public.invitations …` both raise `42501` (insufficient privilege); calling `porta_private.create_invitation(…)` raises `42501`; another resident's permission ID gives `permission-not-found`.

---

## 6. The owner's invitation link at rest (B2, C5)

**The problem.** E-07 stores `linkForOwner`, so the owner can share again from any device (FR-15). That link contains the token. Anyone who can read the table, a backup, the SQL editor or a careless `select *` in a log can open the gate for every guest. The review rated it severity 3. P-F03's AC-05.6 also says "only the SHA-256 digest is stored", which is not true while the link is stored.

**SB-09, options.** All three keep the token out of every lookup (lookup by digest only), and all three use RPC-only access from §5, so no client, administrator included, can read the column directly.

| | A. Owner-only access, plaintext | B. Owner-only access + **Vault** (recommended) | C. Derived token: `HMAC(server_key, invitation_id)` |
|---|---|---|---|
| How | `link_for_owner text` in `invitations`. `link_for(permission_id)` checks the owner and returns it | `create_invitation` makes the token with `extensions.gen_random_bytes(32)`, stores its digest, and stores the token with `vault.create_secret(token, 'invitation:' \|\| id)` (the token only, not the full link: Lior, 23 Dec 2026, Q-F032-1). `invitations` keeps the Vault secret's ID. `link_for` checks the owner and reads `vault.decrypted_secrets` | No link stored. The token is `base64url(hmac(invitation_id, key, 'sha256'))`, 32 bytes. The key is one Vault secret. `create_invitation` stores only the digest; `link_for` recomputes the token |
| Protects against | Clients and administrators in the app | The above, plus disks, backups and dumps: Vault's key is kept outside the database. Limit found in the review of #267: `vault.create_secret` writes the value before it encrypts it, so a physical copy, a backup included, may hold a plain token for as long as that copy is kept; a logical dump does not | As B, but no token is written at all; the same limit then applies to the one key, if `vault.create_secret` stores it |
| Does not protect against | Anyone with database access | Someone who can run SQL as `postgres`, **and the holder of the secret key** (`service_role`, i.e. the Edge Functions), who can normally read Vault as well, so a leaked secret key exposes every link | The same as B; **and** a leaked key reveals every link at once (its key is read from Vault the same way) |
| Key change | — | Links keep working (Supabase manages the root key) | Every shared link stops working, unless a key version is stored |
| PRD changes | AC-05.6 wording | AC-05.6 wording; E-07 note "encrypted at rest" | AC-05.6 and PD-F03-1: the token becomes keyed-derived, not "32 random bytes" |
| Work | Least | One extra call on create and on read | A key to provision and a version column |
| To verify first | — | O-8: Vault from a definer function on Free | O-8 for the key; `pgcrypto`'s `hmac` in `extensions` |

**Decided: B (D-65), subject to check O-8;** if Vault is unavailable, option C comes back to Lior with a key-rotation plan. The original reasoning: It removes plaintext tokens from storage at the cost of two function calls, and keeps the token random as PD-F03-1 says. If O-8 fails on the Free plan, fall back to C. A on its own leaves the severity-3 finding open and is not recommended.

**Wording to reconcile (for Avishag's next P-F03 revision, issue #23 row 3; this PR does not edit the PRD):**

- **AC-05.6** today: "…only the SHA-256 digest is stored…". Proposed: "…each is 32 random bytes from a CSPRNG, the lookup uses only the SHA-256 hex digest, the token exists at rest only inside the owner's link, which is encrypted at rest and returned only by `link_for` to the owner, and no token appears in any log." Its status in P-F03 §15 becomes **"partial: generator verified; server not run"** until the server tests pass (issue #23 row 3).
- **NFR-05** (Master) needs no change: it already says lookup by digest and link readable only by the owner. It does not say "only the digest is stored".
- **FR-15** stays as it is. B and C both satisfy "only its owner can read it, from any device".
- **E-07** `linkForOwner`: add "encrypted at rest (Vault), owner-only through `link_for`".
- `invitation.dart` DartDoc (B1 of PR #21) says the same.

---

## 7. Request keys and replays (A4, A5, C7)

**The format.** `newClientRequestId()` (`lib/core/ids/request_id.dart`) returns **32 lowercase hex characters**, not a hyphenated UUID. Draft IDs come from the same function, and a draft ID is the request key of a conversion (PD-F02-12).

**SB-10, the column. Decided with D-66 and D-67:** stored as 32 lowercase hex `text`; the server also accepts a hyphenated UUID and normalises it (SB-20 B′, D-67).

- *Option A (recommended):* `create_request_id text not null check (create_request_id ~ '^[0-9a-f]{32}$')` and `unique (resident_id, create_request_id)`.
- *Option B:* a `uuid` column. Postgres accepts 32 hex digits without hyphens as input, but it **returns** them hyphenated. `_findConverted()` (`create_permission_controller.dart:444-452`) compares `createRequestId == draftId` as strings, so the converted-draft check would never match and a second permission would be created. Not recommended.

The name follows E-04 (`createRequestId`). The review called it `client_request_id`; it is the same column.

**SB-10, how reuse is detected. Decided: option A (D-66),** conditional on Daniel confirming which fields are mutable; otherwise the hash fallback of D-66. FD-02.16 (PD-F02-16, Proposed) stores a server-only `create_payload_hash`. The review asks that the server never compares Dart's `canonicalPayload` string.

- *Option A (recommended): compare the stored columns.* A permission's fields never change after it is saved (FD-02.13), so the stored row **is** the first payload. On a key that already exists, the function normalises the new input the same way it normalised the first one (trimmed name, gate ID, instants as `timestamptz`, dates, sorted ISO weekdays, minutes of day, limit, `notifyOnEntry`, `createdVia`) and compares field by field. Equal → the first result. Different → `permission-request-reused`. No hash column, so the E-04 amendment of PD-F02-16 is not needed.
- *Option B: a hash computed in SQL* from the normalised fields, for example `sha256` of a `jsonb` object built by the function. It works, but it adds a column and a second normalisation path that must stay identical to the comparison.

**Drafts.** FD-02.16 says a draft key returns the existing permission **whatever the payload**. The server cannot tell a draft key from a form key by its shape, and a `MANUAL` draft is stored with `createdVia = FORM`. So the create RPCs get an explicit `p_from_draft boolean` parameter: when it is true and the key exists, the existing view is returned without comparing.

**The owner sees the key (A5).** `PermissionView.permission.createRequestId` already exists in the Dart contract. The list and get RPCs return `create_request_id` to the owner, so `_findConverted()` works unchanged. An additive `findByRequestId` is not needed. The key is not a secret (`request_id.dart` says so).

**The replay never creates a second invitation (C7).**

```sql
insert into public.permissions (…, resident_id, create_request_id)
values (…, v_member.user_id, p_create_request_id)
on conflict (resident_id, create_request_id) do nothing
returning id into v_permission_id;

if v_permission_id is null then
  -- Replay: the row exists. Compare (or skip the comparison for a draft),
  -- then return the first permission's view. create_invitation is NOT called.
  …
else
  perform porta_private.create_invitation(v_permission_id);  -- same transaction (FD-02.18)
end if;
```

`create_invitation` is also unique on `permission_id` (`on conflict (permission_id) do nothing`), as a second guard. Under READ COMMITTED, a concurrent duplicate waits on the unique index until the first transaction commits, then takes the replay branch.

**pgTAP:** two calls with one key and one payload → one permission, **one** invitation, the same token digest both times. One key with another payload → `permission-request-reused`, nothing written. One key from a draft with another payload → the first permission. Two concurrent calls (the P-F04 §13.1 concurrency runner) → one permission, one invitation.

---

## 8. One SQL helper for the token and its digest (B5)

Q-25 fixes the format: 32 random bytes, base64url without padding (43 characters), SHA-256 of the token's UTF-8 bytes as 64 lowercase hex characters. The Dart side is `lib/features/invitations/domain/invitation_token.dart`.

**SB-11, decided by Lior (LIO-145, comment `cdb2a432`, 17 Dec 2026; recorded as part of D-71 in PR #35): option 2, the shared baseline.** The helpers are written **once**, owned by the **Database & Supabase Engineer**, and both features call that one implementation: P-F03's `create_invitation` (Avishag) and P-F04's status and gate lookups (Daniel). Both are checked by the same contract tests, the shared D-64 vectors (PR #36). The "first P-F03 migration" option is no longer open. The reason, from the database review (finding D): migrations run in file-name order across owners, and a `language sql` function that calls a helper that does not exist yet fails when it is created, so a feature migration that sorted before the helper would break `supabase db reset`.

**Implemented by PR #38 (open)** as its own, **earliest** migration, `supabase/migrations/20260101000000_porta_private_invitation_token_helpers.sql`, with three helpers: `invitation_token_encode(bytea)`, `invitation_token_generate()` (32 bytes from `extensions.gen_random_bytes`, encoded) and `invitation_token_digest(text)`. It creates `porta_private` with `create schema if not exists` and revokes all client access to the schema and the functions. Its pgTAP file keeps it earliest (`min(version)` of the applied migrations is `20260101000000`) and checks `search_path=''` on the `porta_private` functions (not yet in the null-safe form, so a function with no `SET` clause escapes it; §5). **PR #38's migration is authoritative;** the sketch below shows the encoding and digest only.

```sql
create function porta_private.invitation_token_encode(raw bytea) returns text
language sql immutable strict set search_path = '' as $$
  -- encode(…,'base64') wraps lines every 76 characters; 32 bytes give 44,
  -- but strip newlines anyway so the helper is safe for any length.
  select rtrim(translate(replace(encode(raw, 'base64'), E'\n', ''), '+/', '-_'), '=')
$$;

create function porta_private.invitation_token_digest(token text) returns text
language sql immutable strict set search_path = '' as $$
  select encode(sha256(convert_to(token, 'UTF8')), 'hex')
$$;
```

`sha256(bytea)` is built into Postgres (11 and later), so no extension is needed for the digest. The token's random bytes come from `extensions.gen_random_bytes(32)` (pgcrypto, a CSPRNG).

**pgTAP, with the PR #21 vector** (the same values as `test/features/invitations/domain/invitation_token_test.dart`, checked again with Python on 16 Dec 2026):

```sql
select is(
  porta_private.invitation_token_encode(
    decode('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f', 'hex')),
  'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8',
  'Q-25 vector: bytes 0..31 encode to the Dart token');
select is(
  porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8'),
  'ea866a757e4c38babfa8127cbe9a409d3e1f93a00ff1488ff735fcf917afffd0',
  'Q-25 vector: digest matches the Dart digest');
```

Add three more cases, with values computed by the Dart functions: **31 bytes** (padding case; 42 characters from the helper), **57 bytes** (PostgreSQL's `encode(…, 'base64')` ends its first 76-character line with a newline here, with nothing after it; 76 characters) and **58 bytes** (the first length with content on a second base64 line; 78 characters). The database review corrected the earlier "57 bytes = more than one line": 57 tests the trailing newline, 58 the continuation. This way both sides are tested on the edge cases too. A shared fixture file (`test/fixtures/invitation_token_vectors.json`) loaded by the Dart test and the SQL runner is the tidy way to keep them equal, like P-F02's rule vectors.

---

## 9. Keeping app-made tokens local-only (B3)

`generateInvitationToken` and `LocalInvitationRepository` make tokens **inside the app**. That is acceptable only in the local demo (D-53): with a backend, tokens are made only by `create_invitation` on the server (NFR-04, `BACKEND_ARCHITECTURE.md` §7).

**Specification for the shared-infrastructure task (SB-12, Open, D-71; implementation is not part of this PR):**

1. **Split the composition root.** Move the `BackendKind.local` branch of `lib/app/dependencies.dart` into `lib/app/dependencies_local.dart` (one function that returns `AppDependencies`). `dependencies.dart` keeps the switch and the guard, and imports nothing from `data/local/`. This is a shared-interface change in Lior's code: additive for callers, so it stays under the normal rules.
2. **Move `generateInvitationToken`** from `invitations/domain/invitation_token.dart` to `invitations/data/local/`. `encodeInvitationToken`, `invitationTokenDigest` and `invitationLink` stay in `domain/`, because the vectors test them.
3. **Add an import-boundary test**, `test/architecture/local_only_boundary_test.dart`. It reads every `.dart` file under `lib/` with `dart:io` and fails when:
   - a file outside `lib/features/*/data/local/` and `lib/app/dependencies_local.dart` imports a path containing `/data/local/`; or
   - the identifiers `generateInvitationToken` or `LocalInvitationRepository` appear outside those same files.
   Tests (`test/`) are not scanned. The failure message names the file and line.
4. **It runs in the existing `flutter test` step** of `.github/workflows/flutter-ci.yml`. No workflow file changes, so it is not a reserved CI change under `AGENTS.md` §4.3A.
5. **Known violation, fixed 26 Dec 2026 (#63):** `activity_controller.dart` imported `data/local/` for the `DemoAccessEventRecorder` interface (PR #21 follow-up B7). The interface is now in `activity/domain/`, so the test needs no allow-list for that file. Other files that import `data/local/` are still to be handled with the test itself.

---

## 10. The first backend PR and the secrets Lior provisions

**The first backend PR is shared infrastructure (Lior, D-57), and it contains no feature logic.** Every feature migration builds on it.

1. `supabase init`: `supabase/config.toml`, with `verify_jwt = false` only for the two guest functions (O-6); `supabase/.env*` and `supabase/.temp/` added to the root `.gitignore`.
2. **Baseline migration:** the `porta_private` schema (`create schema if not exists porta_private`, or not created here at all, because the token-helper migration of PR #38 runs first and already creates it); the default-privilege revokes of §5; `porta_private.porta_now()` as plain `clock_timestamp()` with no branch and no setting lookup (P-F04 §13.1, review N-m14); the four shared tables `profiles` (with its sign-up trigger), `communities`, `community_members` and `gates`, as Lior decided for SB-16 (D-67; `SUPABASE_SHARED_SCHEMA_PROPOSAL.md` §2); the membership helpers `current_member()`, `require_approved_member()` and `require_admin()` (§4, SB-07) and `get_community_context()`; RLS enabled on every table. **The token helpers are not redefined here:** they are in their own earlier migration (PR #38, `20260101000000_…`, SB-11). **Acceptance criterion:** this migration does not merge unless the membership regression rows of §5 (every caller state for `require_approved_member()`, `require_admin()` and the shared RPCs) and the catch-alls of §5 exist and pass in `supabase test db`.
3. **The test clock**, only in `supabase/tests/database/`: each test file runs in a transaction that replaces `porta_private.porta_now()` with a version that returns `current_setting('porta.test_now')::timestamptz`, and rolls back at the end. Production never contains it.
4. **Harness tests:** the production body of `porta_now()` contains no `current_setting` (`pg_get_functiondef`), and the same for the fault hooks once P-F04 adds them; the catch-all privilege tests of §5; the time-zone canary (O-7).
5. **Seed for the local stack** (`supabase/seed.sql`): one community in `Asia/Jerusalem`, one active gate. No real people, no real addresses.
6. **Pinned CLI version.** One exact Supabase CLI version is written in `supabase/README.md` and used by the future CI job and by every contributor. Container names change between CLI versions (newer ones call the mail container `mailpit`, not `inbucket`), so every `supabase start -x …` exclusion name is checked against the pinned version.
7. **Future CI job.** `supabase db start` (database only) is enough for `supabase test db`; the job starts nothing else. Adding the job is a High CI change, reserved to Lior under `AGENTS.md` §4.3A; D-70 does not change that.
8. **Documentation:** a "Run the backend tests" section in `README.md`, the results of checks O-1 to O-8, and a `TEST_REPORTS.md` entry.

**Secrets and credentials.** Lior creates each one himself, in the provider's console or with `supabase secrets set`. None is ever written to the repository, a PR, an issue, a Paperclip comment or a chat. The first backend PR adds `supabase/.env*` and `supabase/.temp/` to the root `.gitignore` (`main` has no `supabase/` entry yet, step 1 below), and `config/.gitignore` covers `config/local.json` (already on `main`, see `docs/team/INTEGRATION_GUIDE.md` §4.1a).

| Secret | Where it lives | Who needs it | Notes |
|---|---|---|---|
| Database password | Lior's password manager; inside the connection strings `SUPABASE_DB_URL` of the GitHub environments `supabase-plan` (read-only role `porta_plan`) and `supabase-production` (write role), set by Lior (D-77) | The `Supabase deploy` workflow only (D-77); no agent holds it | Set when the project is created. Rotating it needs Lior (D-70) |
| Supabase secret key (`sb_secret_…`) | Created by Supabase; available to Edge Functions as `SUPABASE_SECRET_KEYS` | The Edge Functions only | Never copied anywhere. Bypasses RLS |
| Guest-IP HMAC key (`PORTA_IP_HMAC_KEY`) | Edge Function secret | `gate-open`, `invitation-status` | 32 random bytes, for example from `openssl rand -base64 32` run by Lior. Changing it only resets the per-IP buckets |
| FCM service-account key (`FCM_SERVICE_ACCOUNT_JSON`) | Edge Function secret | `gate-open` (push after commit) | From the D-55 Firebase project (Spark), O-2. The Firebase project ID is not a secret |
| Gemini API key (`GEMINI_API_KEY`, D-75) | Edge Function secret | `ai-draft` only (P-F06; quota through the RPC `ai_draft_authorize()`, which calls `porta_private.consume_ai_quota()`) | Created by Lior in Google AI Studio on a project with no billing account, after the free-tier and region checks of #111; set only by Lior (credentials are reserved). Never in the repository, the app, a log or a chat. D-75 replaces D-55's Firebase AI Logic path for Gemini |
| Invitation-link protection | Vault root key: managed by Supabase (SB-09 B). Option C only: one Vault secret Lior creates in the SQL editor | `create_invitation`, `link_for` | Never in a migration file |
| Personal access token for the CLI | Each person's own machine (`supabase login`); for deploys, the secret `SUPABASE_ACCESS_TOKEN` of the GitHub environment `supabase-production`, set by Lior (D-77) | The `Supabase deploy` workflow; no agent holds it | Not shared |
| Backup passphrase (`BACKUP_PASSPHRASE`, D-77) | Secret of the GitHub environment `supabase-production`, set by Lior | The deploy job (encrypted pre-deploy backup) | Never in the repository or a log; the full list of deployment names is in `config/SERVER_SECRETS.md` |
| Publishable key and project URL (`SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_URL`, D-60) | `config/local.json` (git-ignored) | The app and the guest page | Not secret (§4), but not committed |

**Backups on the Free plan (for Lior's milestone routine).** The Free plan has no point-in-time recovery and no downloadable backups. Before each milestone demo, Lior runs `supabase db dump --data-only` from his own machine and keeps the file **outside Git**, because it holds user rows (if SB-09 picks Vault, O-8 also records whether a data-only dump contains the Vault secrets, which decides how carefully the file is kept). The schema is never backed up this way: it is rebuilt from `supabase/migrations/`.

**SB-03: dashboard access (decided as recommended, D-71).** Anyone in the Supabase organisation can see the project's settings, and an owner or administrator can read and change secrets and billing. Recommendation: Lior is the only owner. Daniel and Avishag are invited with the lowest role that still lets them read Edge Function logs and run read-only SQL, if the Free plan offers such a role (to verify on the organisation's Team page at setup). If it does not, they are not invited: they develop on the local stack and Lior shares log extracts (with no token and no IP) when needed. Being an organisation member also lets the built-in mailer send to that address (O-5); that is not a reason to invite anyone.

**SB-13: deploys, replaced by D-70** (Lior's text, `Proposed` until he merges PR #35). The **Database & Supabase Engineer** deploys migrations and Edge Functions to the hosted project, production included, from the latest merged `main`, after the reviews, tests and CI that apply. The engineer verifies success, records the deployed commit and reports failures. A recovery strategy is prepared and verified before schema changes are deployed. Lior's explicit approval is still needed for destructive database operations, irreversible data loss, billing changes, paid services, credential rotation and changes to administrative access. Automating deploys in CI is still a High CI change (secrets in CI, a reserved category under `AGENTS.md` §4.3A).

**Note (20 Dec 2026):** D-76 and D-77 amend this (effective when Lior merges #120; the deploy path once #122 is merged). Deploys run only through the `Supabase deploy` workflow of #122 (reserved CI content, merged by Lior), dispatched by the desktop Supabase Engineer for release tags on `main`. The credentials live only in the GitHub environments `supabase-plan` and `supabase-production`; no agent or machine holds them, and D-70's agent-held credentials and remote diagnostics end.

**Migration order on the hosted project.** `supabase db push` refuses a local migration that is older than the newest migration already applied on the hosted project, unless `--include-all` is passed. So the token-helper migration `20260101000000_…` (PR #38) must reach the hosted project **in the first push**, together with everything after it. It is never renamed, re-timestamped or squashed.

---

## 11. Traceability: review finding → section

| Ref | Finding | Addressed in |
|---|---|---|
| C1 / PM-01 | Free-tier figures "from memory" | §2 (URLs, checked 16 Dec 2026); `BACKEND_OPTIONS_Q09.md` updated; §12 for the PRD wording |
| C2 | Open checks: client-IP header, FCM credential, Docker, Edge Function limits and cold starts, Auth email limits | §3, O-1 to O-5 (and O-6 to O-8 found while checking) |
| C3 | "Only `dependencies.dart` changes" | §4: `BackendKind`, the reworked AC-14.17 guard, URL and key configuration with the AC-13.15(b) re-scope (SB-06), `supabase_flutter` under AC-13.15(c), the `AppUser` ↔ `auth.uid()` mapping and the server `CommunityContext` (SB-07) |
| C4 | RLS cannot protect columns | §5: grants per table, definer RPCs with `search_path = ''`, owner from `auth.uid()`, revokes from `PUBLIC` and `anon`, private helpers, pgTAP assertions |
| B2 / C5 / P21-1 | Plaintext token at rest | §6: options A, B, C with recommendation B; AC-05.6, NFR-05, FR-15 and E-07 wording |
| A4 / A5 / C7 | Request-key format and replay | §7: `text` + check + unique; normalised comparison; owner reads `create_request_id`; replay never calls `create_invitation` |
| B5 / PM-04 | One token helper and a shared vector | §8: helper pair and pgTAP with the PR #21 vector |
| B3 | App-made tokens local-only | §9: composition-root split and the boundary test inside `flutter test` |
| — | Test harness and secrets | §10: the first backend PR and the secrets table |

**Database & Supabase Engineer's advisory review (LIO-138, 17 Dec 2026, on `d624514`), fixed in the LIO-146 revision:**

| Ref | Rating (sev × lik) | Finding | Addressed in |
|---|---|---|---|
| A (= PR #31 F1) | 3×2 = 6, High | `current_member()` had two contracts: "returns or raises" here, "returns the status" in PR #31 | §4 SB-07: non-raising `current_member()`, raising `require_approved_member()` / `require_admin()`; §5 rule 3 and the RPC row; the membership-gate tests in §5; §10 step 2. Same text in PR #31 §2.4 |
| B (= PR #31 F2) | 2×2 = 4, Medium | Sequences not covered by the default-privilege revoke; no catch-all for table grants | §5 rule 5 (sequence statement, `pg_default_acl` before and after); §5 catch-all over `role_table_grants` (replaced by `has_table_privilege` in LIO-165, DB-1 below) and sequence privileges |
| C | 1×1 = 1, Low | "57 bytes" tests the trailing newline, not a second line | §8: cases 31, 57 and 58 bytes |
| D | 2×2 = 4, Medium | Cross-owner migration order for the token helper | First both options side by side; then **decided by Lior** (option 2, LIO-145), and implemented by PR #38 as the earliest migration (§8, second LIO-146 revision below) |
| — | (task LIO-146) | SB-06 used `PORTA_SUPABASE_*` names, and SB-05 and §10 named none | SB-05, SB-06, §4 and §10 use D-60's `PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`; the §4 guard table follows D-60 (demo is local only) |

**Follow-up review (Database & Supabase Engineer, LIO-149, and QA Lead, LIO-148, 17 Dec 2026, both on `d881b0c`), fixed in the LIO-165 revision:**

| Ref | Rating (sev × lik) | Finding | Addressed in |
|---|---|---|---|
| DB-1 | 2×2 = 4, Medium | The table catch-all read `information_schema.role_table_grants`, which misses `grant … to public` and column grants | §5 catch-all: `has_table_privilege` and `has_any_column_privilege` over `pg_class` (`relkind` `r`, `p`, `v`, `m`, `f`; `public`, `porta_private`) for `anon` and `authenticated`; `has_sequence_privilege` kept; note under "Supabase defaults" |
| DB-2 | Low | The membership-gate catch-all compared RPC names, so an overload would pass | §5: RPCs listed as `regprocedure`, compared by OID; the exceptions too |
| DB-3 | Low | Server-only RPCs and the gate catch-all | §5: one sentence, outside it by design; feature owners' tests (D-57) |
| DB-4 | Low | The `users` row of the §5 table | No change (PR #31 K-08, K-09); §10 step 2 now says the table names follow SB-16 |
| QA N-1 | 1×2 = 2, Low | `users` vs PR #31's `profiles` + `community_members` | §10 step 2: wait for Lior's SB-16 answer before writing the tables (PR #31 K-09) |
| QA N-2 | 1×1 = 1, Low | "Implemented by PR #30 and PR #33" while both are open | §4 item 2: "being implemented", "still open" |

---

**Second LIO-146 revision (Lior's answers, LIO-145; CTO note from the PR #38 review, LIO-163; QA N-1 of LIO-171):**

| Source | Change | Where |
|---|---|---|
| Lior (LIO-145, comment `cdb2a432`): regression tests are mandatory | The membership regression tests cover the no-membership, pending, rejected, removed, approved-resident and other-community callers, plus the positive controls. There is one row per caller state for each protected RPC family. They are an acceptance criterion of the baseline migration and of every feature migration that adds a client RPC | §5, §10 step 2 |
| Lior: SB-11 decided (option 2, baseline, owned by the Database & Supabase Engineer) | Option 1 removed; one implementation shared by P-F03 and P-F04, with the D-64 contract tests (PR #36) | §1, §8 |
| Lior's LIO-86 answers (PR #35, D-62 to D-71) | Decided items are marked decided; SB-13 is replaced by D-70; only SB-02, SB-07, SB-08, SB-12 and SB-14 stay Open | §1 and the SB subsections, §10 |
| D-67 (SB-16, SB-18 option A; Postgres 17) | The four shared tables get **no** client privileges (the old `select` rows are removed). The table catch-all's allow-list is empty and its list includes `MAINTAIN` (closes QA N-1, LIO-171). §10 step 2 names the shared tables | §5, §10 |
| PR #38 (CTO note, LIO-163) | The token helpers are in their own earliest migration `20260101000000_porta_private_invitation_token_helpers.sql`. The baseline does not redefine them and uses `create schema if not exists`. Every `porta_private` function pins `search_path`. The first `db push` must include that migration, and it is never renamed or re-timestamped | §5, §8, §10 |

**Third LIO-146 revision (database re-check, LIO-174; LIO-175):**

| Source | Change | Where |
|---|---|---|
| Database engineer, PR #28 comment of 17 Dec 09:19Z (2×2 = 4, Medium) | In the regression table, the `PENDING`, `REJECTED` and `REMOVED` callers of the `require_admin()` family have `role = 'ADMIN'`, so a status-blind `require_admin()` fails; the approved `RESIDENT` row keeps the role refusal | §5 |
| Database engineer, PR #38 re-check | The `search_path` catch-all must be null-safe (`not coalesce(…, false)`); PR #38's current version misses a function with no `SET` clause, and §5 and §8 no longer claim more than it enforces | §5, §8 |

## 12. Follow-ups this PR does not make

This PR changes only `docs/architecture/` (and Lior's work log). The feature PRDs belong to their owners (D-57), so these edits are listed for them instead of being made here. Each is small.

| Follow-up | Owner | When |
|---|---|---|
| P-F02 §11.4 and P-F04 §11.4: cite §2 of this document (URL and 16 Dec 2026) instead of "checked Dec 2026"; add "2 active projects" and "over quota: grace period then 402, never a charge". The figures already in them are correct | Daniel | Next P-F02/P-F04 revision |
| P-F02 FD-02.11 and §11.3: "row-level rules" → "no client write privileges; writes only through definer RPCs" (§5); "the swap changes only `dependencies.dart`" → a pointer to §4 | Daniel | Next P-F02 revision |
| P-F02 FD-02.16 / PD-F02-16: the payload-hash column is unnecessary if SB-10 option A is chosen; add `p_from_draft` | Daniel | After Lior answers SB-10 |
| P-F03 AC-05.6, E-07 and the AC-05.6 status (§6) | Avishag | After Lior answers SB-09 |
| P-F06 AC-13.15(a), (b), (c) re-scope (§4); approved by Lior in D-60, wording applied by the PM's separate PR | PM (P-F06 owner: Lior) | Before the Supabase app adapter |
| `config/` name lists and `config/local.example.json` use `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (D-60), not `PORTA_SUPABASE_*` or `SUPABASE_ANON_KEY` | DevOps Engineer (PR #26, LIO-122) | After this PR merges |
| Record Lior's answers to SB-01 … SB-15 in `DECISION_LOG.md` | PM (LIO-86) | Done in PR #35 (D-62 to D-71), not merged yet; SB-02, SB-07, SB-08, SB-12 and SB-14 stay Open |
