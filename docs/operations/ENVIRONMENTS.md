# Production and development environments: plan

**Status: Proposed.** Nothing here has been created or changed. Lior's strategy is recorded in [D-89](../decisions/DECISION_LOG.md); every other choice in this file is a proposal until Lior answers [section 9](#9-decisions-for-lior). [`AGENTS.md`](../../AGENTS.md) and the [operating model](../team/ORCA_OPERATING_MODEL.md) stay in force and win over this file.

Written 29 Dec 2026 from the repository (`main` at `5f1618a`, `v0.4.1`; `develop` at `90ee67d`), the GitHub settings that a collaborator can read, and public documentation. No Supabase or Firebase account was opened.

**PROD** is the hosted Supabase project that exists today. **DEV** is the planned second one.

## 1. Summary

- **PROD stays as it is.** Only release tags on `main` are deployed to it, with Lior's approval. That part already works.
- **The real gap is configuration, not deployment.** Developers who follow the current guide connect `develop` code to the PROD database (section 2.2, path 1). DEV closes this gap.
- **DEV can cost $0** if one free project slot is available. Lior has to check this (question 1).
- **Khaled cannot use `v0.4.1` alone yet.** There is no published app, and a new account cannot join a community. Self-service joining is planned for `v0.6.0`.
- **Recommended download: an APK on the GitHub Release**, signed with Lior's release key. The web app is not ready.
- **Nothing starts before the W2 submission** (Wed 30 Dec 2026).

## 2. Current state

### 2.1 What builds and deploys from where

| Part | Source | How | Evidence |
|---|---|---|---|
| Checks | every PR; pushes to `develop` and `main` | GitHub Actions, no deployment and no secrets | `flutter-ci.yml` |
| Android app | `main` | CI keeps a **debug** APK for 90 days. It has no hosted configuration, so it uses local demo data. The GitHub Release has **no APK attached** | `flutter-ci.yml`, release `v0.4.1` |
| Android release build | any checkout | By hand. It is signed with the **debug key** of the computer that builds it, and every build is version `1.0.0+1` | `android/app/build.gradle.kts`, `pubspec.yaml` |
| PROD database and Edge Functions | release tag on `main` | `Supabase deploy`: plan, Lior's approval, encrypted backup, apply, verify | D-77, `supabase-deploy.yml` |
| PROD communities, gates, administrators | run file on `main` | `Supabase setup run`: routine runs need no approval, privileged ones need Lior | `supabase/setup/README.md` |
| PROD settings (sign-in, redirects, function secrets) | none | By hand in the dashboard, by Lior. `supabase/config.toml` configures the local stack only | D-77 |
| Guest page | `develop` only | Not online yet. By hand when it is | #277, `tool/prepare_guest_page.dart` |
| Web app | none | Not hosted, and not built by CI | section 5.3 |

**Configuration values.** The repository variables `PORTA_SUPABASE_URL` and `PORTA_SUPABASE_PUBLISHABLE_KEY` point to PROD. The GitHub environments `supabase-plan`, `supabase-production` and `supabase-setup` accept only the branch `main`; `supabase-production` also needs Lior as reviewer and does not allow self-review (read on 29 Dec 2026).

### 2.2 How `develop` work can reach production today

| # | Path | Open? | What closes it |
|---|---|---|---|
| 1 | **A developer runs or builds `develop` with the PROD URL and key.** The README and the integration guide (§4.1a) gave exactly these instructions. The code then writes real rows as the signed-in user, and nothing in the app shows which project it uses | **Yes** | DEV, new variable names, a visible DEV label (steps 6 to 8) |
| 2 | An APK built from `develop` with PROD values is given to a user. It looks the same as a release | **Yes** | Release builds only from a tag, with the release key and a real version number |
| 3 | The guest page or web app is put online from any checkout by a person with Firebase access | Yes, once hosting is used | Deploy only from a release tag, and record the tag |
| 4 | Dashboard and SQL editor | Lior only | Stays; each use is recorded |
| 5 | Release PR into `main` | Intended | `Release guard`, review, Lior or the Project Director |
| 6 | Deploy or setup workflow | Closed for `develop` | Environments accept `main` only |

One limit remains: the desktop bots act through Lior's GitHub account, so some of these controls are policy and not technical (operating model §2.3, #104).

## 3. Target architecture

| | PROD | DEV |
|---|---|---|
| Used by | Khaled and other end users | Daniel, Avishag, Lior, engineering agents |
| Code | release tags on `main` | `develop` |
| Supabase | existing project | new free project in a **separate organisation** |
| Migrations and functions | `Supabase deploy`, Lior approves | new `Supabase deploy DEV`, automatic after a merge into `develop` |
| GitHub environments | the three existing ones, unchanged | `supabase-dev`, branch `develop` only, no reviewer |
| Accounts and data | real users | test users only; the database may be rebuilt at any time |
| App on the phone | `Porta` | `Porta DEV`, installed next to it (application id with `.dev`) |
| Guest page | `porta-3277b.web.app` | local server; a separate free Firebase project only when a feature needs it |

**Why a separate organisation.** On the Free plan a Supabase role covers every project of its organisation; roles for a single project need the Team plan ([access control][acc]). With DEV in the PROD organisation, everyone who can open DEV could also open PROD.

**Local Supabase stays** for pgTAP, building all migrations from zero, and concurrency tests. Unmerged migrations are tested there and in CI, never on DEV.

### 3.1 Configuration per build

The four names stay the same (`PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `PORTA_INVITE_BASE_URL`). Only the file changes.

| Build | File (ignored by Git) | Values from |
|---|---|---|
| daily development | `config/dev.local.json` | new variables `PORTA_DEV_SUPABASE_URL`, `PORTA_DEV_SUPABASE_PUBLISHABLE_KEY` |
| release | `config/prod.local.json`, release builder only | the PROD variables, renamed to `PORTA_PROD_…` so that nobody copies them by habit |

A small app change adds the name `Porta DEV`, the `.dev` id and the project name in Settings. The password-reset link uses one fixed address in both apps, so that change must handle it too.

### 3.2 Who holds which credential

| Credential | Holder | Agents |
|---|---|---|
| PROD database URLs, access token, backup passphrase | GitHub environments, set by Lior (unchanged) | never |
| Android release key | Lior only | never |
| Firebase access | Lior only (unchanged) | never |
| DEV database URL and access token | `supabase-dev`, set by the owner of DEV. The token is limited to the DEV project ([scoped tokens][pat]) | never |
| DEV secret (`service_role`) key | stays inside Supabase | never |
| DEV URL and publishable key | repository variables | yes |
| DEV test accounts | password manager or protected local store, never the repository | yes, their own accounts |

An agent therefore uses DEV exactly as the app does: publishable key and a test account, limited by row-level security. It needs no privileged key. To change the DEV schema, it merges a migration into `develop`.

### 3.3 How DEV gets its content

1. **Migrations and functions.** After a merge that changes `supabase/**`, the workflow applies what is missing and deploys the functions. It stops if its target is PROD.
2. **Order.** DEV may receive a migration that is older than one it already has. P-F02.3 is an example: its planned timestamp `20270112…` is earlier than the merged `20270118…` and `20270125…` files. PROD refuses this and must keep refusing. DEV must allow it.
3. **Rebuild.** Because of point 2, DEV can end up different from a database built in order. DEV is rebuilt from zero after such a merge, and before each release branch is tested. The rebuild needs the extra step of #225.
4. **Communities and gates.** The same `porta_setup` procedures as PROD, with DEV run files.
5. **Test accounts.** Created by sign-up and approved in the app. `supabase/seed.sql` is **never** used on DEV: its password is published in this repository.

## 4. Release selection and compatibility

### 4.1 Choosing what goes into a release

A finished feature on `develop` is a candidate, not a commitment. This adds to operating model §5.2 and D-86; it does not replace them. For each release the Project Director proposes the list and Lior approves it.

1. **Start from what is due** in the delivery plan. An extra feature needs Lior's yes.
2. **Add its feature dependencies**, for example P-F04.3 needs P-F04.2, P-F02.3 and P-F05.2.
3. **Find the newest migration it needs.** Every older unreleased migration comes too, because migrations are applied in order.
4. **For each extra migration, decide:** safe without its feature (carry it and name it in the notes), or not safe (the later feature waits).
5. **Check that nothing needs something that was left out:** app code, functions, tests and settings.
6. **Test the release branch itself**, not `develop`: CI builds its migrations from zero, and the demo script runs on a phone.

**What this means now.** Unreleased migrations on `develop`:

| Migration | Feature | Due |
|---|---|---|
| `20270104090000` | P-F05.2 activity log | W3, `v0.5.0` |
| `20270105090000` | P-F04.2 guest page | W3, `v0.5.0` |
| `20270111090000` | P-F01.3 community membership | W4, `v0.6.0` |
| `20270111100000` | P-F01.4 roles and gates | reserve |
| *`20270112…`, planned* | P-F02.3 suspend, resume, cancel | W4, `v0.6.0` |
| `20270118090000` | P-F06.3 AI pause | reserve |
| `20270125090000` | P-F05.4 notification switch | reserve |
| `20270125100000` | P-F05.3 push devices | W5 |
| `20270125110000` | P-F05.4 switch per permission | reserve |

- `v0.6.0` must carry P-F01.4 as well, because it sits between two W4 migrations.
- P-F02.3 must keep a timestamp before `20270118090000`. With a timestamp after the last file, `v0.6.0` would also carry the four later migrations.
- P-F01.3 could move into `v0.5.0` without extra migrations: it comes directly after the two W3 files. This matters for Khaled (section 6).

### 4.2 Old app, new database

Khaled may keep an old APK for weeks while the database moves on. So every PROD database change must work with **every app version that users may still have**.

- **Expand first.** Add tables, columns with defaults, and new functions. Do not rename, remove or change what a released app calls. If a function needs other parameters or another result, add a new one next to it.
- **A new status or role value is a breaking change.** Released apps stop with an error on a value they do not know (`session_row_mapper.dart`). Release the app that understands the value first.
- **Contract later.** Remove the old part only when no supported app uses it. Removal is destructive, so Lior merges it.
- **Order of a release:** merge, tag, deploy the database, check PROD, and only then publish the APK.
- **Missing today:** the app cannot tell a user that it is too old. Until it can, treat every published version as still in use.

## 5. Distribution to Khaled

### 5.1 Android: two options

| | **GitHub Release APK (recommended)** | Firebase App Distribution |
|---|---|---|
| What Khaled does | Opens one link, downloads the APK, allows the browser to install apps once, installs | Opens an e-mail invitation, signs in with a Google account, accepts, optionally installs Firebase App Tester, allows it to install apps, installs ([tester guide][ad]) |
| Expiry | None | Invitation: 30 days. Each release: 150 days, then it can no longer be downloaded; an installed app keeps working ([FAQ][adq]) |
| Updates | Downloads the new APK from the same page | E-mail for each new release |
| Who can download | Anyone, because the repository is public | Invited people only |
| Work for Lior | Attach one file to the release | Firebase project, tester list, upload for each release |
| Cost | $0; no bandwidth limit ([GitHub][gh]) | $0 ([pricing][fbp]) |

**Recommendation: GitHub Release.** It is one step for a reviewer, does not expire and needs no account. The cost is that anyone can read the PROD address in the APK. The guest page of `v0.5.0` makes that address public anyway, and the key in the app is designed to be public. The remaining risk is unwanted sign-ups that use up the free quota.

**A change in 2027 affects both options.** Google will extend developer verification to all apps on certified Android devices in 2027 ([Android][av]). Unregistered apps then need a setup on the phone that includes a one-day wait. We found no date for Israel. A free "limited distribution" account covers up to 50 devices, but asks for a Google payments profile with a legal name and address ([Android][avl]). D-38 forbids payment methods, so check what the profile requires before using it (question 9).

### 5.2 Release key

Lior decided that one release key signs the app and only he keeps it (#252). No agent creates, holds or reads it.

1. Lior creates the key and a backup. Better not on the desktop computer, because the bots run there under his account.
2. An engineer changes the build so that a release without the key **stops**. Today it silently uses the debug key.
3. For each release, a build from the tag is prepared with PROD values and an increasing version number. **Lior signs it** with one command, and publishes the file and its SHA-256.

- **Moving from a debug-signed app:** Android refuses an update signed with another key. The app must be uninstalled once. This deletes the local drafts, the saved copy of the list and the sign-in on that phone; data on the server stays. It affects the team's phones that have the hosted `v0.4.1` build.
- **Khaled's first APK should already carry the release key**, so that he never has to do this.
- **If the key is lost**, no installed app can be updated again. The backup matters.

### 5.3 Web

Firebase Hosting is a good place for it: free, and one project can hold up to 36 sites ([multiple sites][fbm]), so the app and the guest page can have separate addresses. **The app itself is not ready for web:**

- Demo Mode was built and used in a browser on 15 Dec 2026 (`TEST_REPORTS.md`). A web **release** connected to Supabase has never been verified.
- The server check uses `dart:io`, which does not work in a browser. The app therefore shows "offline" while it is online. The Feature Engineer saw this in a test.
- The password-reset link opens only the Android app.
- CI does not build for web.

**Recommendation:** Android first. Publish the web app after these points are fixed and a full test passes, not before `v0.6.0`.

## 6. Onboarding Khaled

**In `v0.4.1`** a new user can create an account, and then sees "Joining a community comes later". Only Lior can approve a resident, with SQL. A setup run cannot do it either.

**From P-F01.3 on** (planned for `v0.6.0`, Fri 15 Jan 2027) no database work is needed for each user:

1. Khaled installs the app and creates an account.
2. He enters the community code. Lior sends it privately. It is never put in the README.
3. The administrator of the demo community approves him in the app.

Lior reads the code from the database once, since no screen shows it. The administrator must be someone who answers within a day.

**Until then**, Lior can approve one account by SQL, once. Do not use a setup-run file with Khaled's e-mail: those files are public.

**E-mail confirmation is off on PROD.** This means:

- Anyone can register with any address, including one that is not theirs. The administrator must not trust the address alone: approve only a request that the person confirmed in another way.
- A typing mistake in the address is not noticed.
- Joining still needs the code and an approval, so an unknown account sees nothing.

| Option | Effect | Cost |
|---|---|---|
| **A. Keep it off (recommended now)** | Simple sign-up. The code and the approval protect the community | $0 |
| B. Own mail service (custom SMTP) | Confirmation and password reset work for everyone. Works on the Free plan ([Supabase][smtp]) | $0 only with a provider whose free tier cannot charge; it may need a domain, which D-38 excludes |
| C. Built-in mail | Not usable: it delivers only to members of the Supabase organisation, 2 e-mails an hour | $0 |

With A and C, **Khaled cannot reset a forgotten password by e-mail**. Look at B before `v1.0.0`.

## 7. Cost

All pages were read on 29 Dec 2026.

| Item | Fact | Meaning for Porta |
|---|---|---|
| Free Supabase projects | 2 active projects **per person**, counted over every organisation where that person is Owner or Administrator. Paused projects do not count ([billing][bil], [FAQ][bfaq]) | PROD uses one of Lior's two. **Another project of his would leave no slot.** Not verified |
| Inactivity | A free project with low activity over 7 days is paused. The owner gets an e-mail about a week before. It can be resumed for up to 1 year ([pausing][pau]) | **If PROD is paused, Khaled's app stops working** |
| Backups | None on the Free plan ([pricing][spr]) | PROD has only the backup taken at each deploy, kept for 30 days |
| Supabase branching | Billed by the hour, from $0.01344 ([usage][bru]) | Not allowed under D-38 |
| Free limits per project | 500 MB database, 5 GB egress ([pricing][spr]) | Enough |
| Firebase Hosting | 10 GB storage. 360 MB transfer a day on the pricing page, 10 GB a month on the quota page. Above the limit the site is switched off, not billed ([pricing][fbp], [quotas][fbh]) | Enough; plan with the smaller number |
| App Distribution | Free ([pricing][fbp]) | — |

| Option | Monthly cost | Assessment |
|---|---|---|
| **1. DEV as a second free project of Lior**, in its own organisation | $0 | **Recommended if Lior has a free slot** |
| **2. DEV owned by Daniel or Avishag**, with Lior as Developer | $0 | **Recommended otherwise.** It uses their slot, and no Lior credential touches DEV |
| 3. Pause another project of Lior | $0 | Only if that project is not needed |
| 4. PROD on the Pro plan | from $25 | No pausing, daily backups. Needs a new budget decision (D-38) |
| 5. Both on the Pro plan | about $35 | Not needed |
| 6. No DEV, local stack only | $0 | Needs Docker; does not meet Lior's requirement |

**Keeping PROD awake.** Lior opens the PROD project in the dashboard once a week and on the day before a submission (this check already exists, D-62). DEV may be paused; resuming it is one click. A scheduled request from GitHub is possible later, as a reserved CI change.

## 8. Migration steps

| # | Step | Who | Lior's approval | Undo |
|---|---|---|---|---|
| 0 | **W2 submission.** Nothing below starts before it | team | — | — |
| 1 | Answer section 9; merge this plan | Lior | **Yes** | revert the PR |
| 2 | Create the release key and its backup; change the build so that it requires the key | Lior; engineer | **Yes** (key) | revert the code; keep the key |
| 3 | Create the DEV organisation and project, with the PROD sign-in settings. No payment method | owner of DEV | **Yes** | delete the DEV project |
| 4 | Create the environment `supabase-dev` and its secrets | Lior | **Yes** | delete the environment |
| 5 | Add `Supabase deploy DEV` with the check that refuses PROD | engineer | **Yes** (reserved, D-77) | revert; DEV is not updated |
| 6 | First deploy, communities, test accounts; add the DEV variables | engineer; Lior sets variables | **Yes** (variables) | rebuild DEV |
| 7 | App change: `Porta DEV`, `.dev` id, project name in Settings | engineer | No, ordinary PR | revert |
| 8 | **Daniel and Avishag switch to DEV.** Update the README, integration guide and contributor setup; rename the PROD variables | team; Lior | **Yes** (reserved documents, variables) | restore the names |
| 9 | Clean up PROD accounts (below) | Lior | **Yes** | reinstate the member |
| 10 | First signed APK on a GitHub Release; update the user part of the README | Lior signs | **Yes** | remove the file; publish a fixed, higher version |

Steps 3 to 8 fit into the week after the W2 submission. Step 10 should come with `v0.5.0`. If DEV is late, developers use the local backend or the local stack, and no release waits for DEV.

**If a PROD deploy fails:** the workflow stops and keeps the backup. The usual repair is a new corrective migration. Restoring the backup loses everything written since, so only Lior decides that. An old APK stays usable if section 4.2 was followed.

**Existing PROD data.** Keep the community "Porta Demo" for Khaled; residents see only their own permissions. After step 8, remove the team's demo accounts from the community with a setup run, which deletes nothing. Deleting accounts or permissions is destructive and stays Lior's decision. No PROD data is copied to DEV.

## 9. Decisions for Lior

| # | Question | Recommendation |
|---|---|---|
| 1 | How many **active** free Supabase projects do you own or administer in total? Are Daniel or Avishag members of the organisation that holds PROD? | We could not check either one. If you have only PROD, create DEV yourself. If they are members, remove them from it once DEV works |
| 2 | If you have no free slot, may Daniel or Avishag own the DEV project? | Yes, with you as Developer |
| 3 | Should Khaled download the app from the public GitHub Release page? | Yes. Keep Firebase App Distribution as the alternative if you want invited people only |
| 4 | Does Khaled need to use the app before 15 Jan? | If not, wait for `v0.6.0`. If yes, approve his one account yourself; moving P-F01.3 into `v0.5.0` is possible but adds work to W3 |
| 5 | May e-mail confirmation stay off for now, with no password reset for Khaled? | Yes, and look at a free mail service before `v1.0.0` |
| 6 | Who approves join requests in the demo community? | You, with the existing demo administrator account |
| 7 | May the web app wait until its known problems are fixed? | Yes, not before `v0.6.0` |
| 8 | Where will you keep the release key, and will you sign each release yourself? | On your laptop with an offline backup; yes |
| 9 | Will you open a free Android "limited distribution" account? | Decide in January, after checking that no payment method is needed |

By merging the PR that adds this file, Lior confirms the strategy in D-89. The answers above are recorded separately.

[acc]: https://supabase.com/docs/guides/platform/access-control
[pat]: https://supabase.com/docs/guides/platform/personal-access-tokens
[bil]: https://supabase.com/docs/guides/platform/billing-on-supabase
[bfaq]: https://supabase.com/docs/guides/platform/billing-faq
[pau]: https://supabase.com/docs/guides/platform/free-project-pausing
[spr]: https://supabase.com/pricing
[bru]: https://supabase.com/docs/guides/platform/manage-your-usage/branching
[smtp]: https://supabase.com/docs/guides/auth/auth-smtp
[ad]: https://firebase.google.com/docs/app-distribution/get-set-up-as-a-tester?platform=android
[adq]: https://firebase.google.com/docs/app-distribution/troubleshooting
[fbp]: https://firebase.google.com/pricing
[fbh]: https://firebase.google.com/docs/hosting/usage-quotas-pricing
[fbm]: https://firebase.google.com/docs/hosting/multisites
[gh]: https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases
[av]: https://developer.android.com/developer-verification
[avl]: https://developer.android.com/developer-verification/guides/limited-distribution
