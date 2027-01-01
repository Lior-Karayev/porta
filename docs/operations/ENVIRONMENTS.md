# Environments: one shared hosted project

**Status: Proposed** until Lior merges the PR that adds this file. Lior's decision is recorded in [D-89](../decisions/DECISION_LOG.md). [`AGENTS.md`](../../AGENTS.md) and the [operating model](../team/ORCA_OPERATING_MODEL.md) win over this file.

Written 31 Dec 2026 from the repository (`main` at `5f1618a`, `v0.4.1`; `develop` at `514318d`), the GitHub settings a collaborator can read, and public documentation (provider pages read on 29 Dec 2026). No Supabase or Firebase account was opened.

## 1. Summary

- Porta has **one hosted Supabase project**. It is the shared integration and demonstration environment, and both `main` and `develop` builds may connect to it.
- **The data in it is kept:** users, communities and demo data.
- **Its database changes only through a release.** A feature on `develop` that needs an unreleased migration is tried on local Supabase.
- **Destructive and automated database tests run only on local, isolated instances.** Some written plans still say otherwise ([section 4](#4-testing-rule)).
- **Every migration must keep released app versions working** ([section 5](#5-backward-compatible-migrations)).
- **Separate development and production projects are reconsidered before real users are onboarded.**

Nothing is provisioned or changed by this file.

## 2. Who connects to what

| | Local demo data | Local Supabase | Hosted project |
|---|---|---|---|
| Used for | screens and app logic | migrations, database tests, unreleased server features | integration, demonstrations, released app |
| Who | developers | developers, agents, CI | developers with `develop` builds; the released app; the course TA later ([section 8](#8-onboarding-the-course-ta)) |
| Database version | none | the migrations of your checkout | the last deployed release, now `v0.4.1` |
| Data | on the device | seed data, may be reset at any time | **shared and kept** |

The course TA is an end user, not a developer or tester. `main` is the stable version; `develop` is the integration branch.

**What a `develop` build shares with the demo.** It uses the same accounts, communities, gates and permissions as the released app. A permission created from a `develop` build is a real row, and the released app shows it to the same user. Nothing in the app shows which project it uses. So:

- Sign in with your own account, never with another person's. A new hosted account cannot join a community until joining is released (P-F01.3): until then only Lior can approve it. Ask Lior in the team's usual channel, not in a public issue or Pull Request, and give the name on your account.
- Create only what you need, with invented guest names.
- Do not run load tests, and do not change or remove data that you did not create.

Row-level security and the server functions apply to every build in the same way. A build holds only the project URL and the publishable key, never a privileged key. How to get the values: [integration guide §4.1a](../team/INTEGRATION_GUIDE.md).

## 3. How the hosted project changes

| What | How | Approval |
|---|---|---|
| Migrations and Edge Functions | [`Supabase deploy`](../../.github/workflows/supabase-deploy.yml), for a release tag on `main` only | Lior, for each deploy (D-77) |
| Communities, gates, administrators | [setup run](../../supabase/setup/README.md): a reviewed file on `main` | routine: none; privileged: Lior |
| Sign-in settings, function secrets | dashboard | Lior only |

Merging into `develop` changes nothing on the hosted project. **`develop` code that needs an unreleased migration or function therefore cannot work there.** Today this applies to:

- joining a community and approving members
- activity history
- the entry-notification switches
- AI drafts through the server and the guest page's status check (no Edge Function was deployed with `v0.4.0` or `v0.4.1`)

Try these on local Supabase ([`supabase/README.md`](../../supabase/README.md)). Never run `supabase link`, `supabase db push` or the SQL editor to get them onto the hosted project.

## 4. Testing rule

**Destructive tests and automated database tests run only on local, isolated Supabase instances:** the local stack, or the temporary database of a CI job. Trying a feature by hand in the app against the hosted project is allowed.

We checked the repository for exceptions on 31 Dec 2026:

| Where | Finding |
|---|---|
| CI (`flutter-ci.yml`) and the test step of `Supabase deploy` | **Follows the rule.** They use a temporary local database |
| `Supabase deploy` and `Supabase setup run` | **Not tests.** They read or change the hosted project under the approvals of section 3. A setup run checks its own result there and undoes everything if the check fails |
| Scripts in `supabase/tests/` | **Follow the rule.** They refuse any host that is not local |
| Integration tests in `test/integration/` | **Gap.** All nine are meant for the local stack and are skipped by default. Four refuse a hosted address. Five do not: `supabase_auth_test`, `supabase_connectivity_test`, `supabase_gates_test`, `supabase_membership_test`, `supabase_recovery_test`. `supabase_auth_test` and `supabase_recovery_test` create new accounts |
| [NFR plan](../testing/NFR_VERIFICATION_PLAN.md) §4.5, drill B | **Conflict.** Resets the hosted demo environment and removes test data, planned for 15, 20 and 22 Jan |
| NFR plan §4.4 | **Conflict.** Tests the purge of old events and account deletion once on the hosted project, planned for 19 Jan |
| [INF.1 PRD](../features/INF.1-backend-integration.md), AC-INF1.10 | **Conflict.** Rebuilds the hosted project from zero |
| [Usability plan](../testing/USABILITY_TEST_PLAN.md) | **Conflict if run on the hosted project.** Restores the seed data before each session |
| [P-F06.3 PRD](../features/P-F06.3-ai-usage-protection.md), hosted demonstration (Q-F063-4) | **An allowed change to the hosted project, not a database test.** Lior turns the AI kill switch off and on in the SQL editor to show the app's fallback. Conditions of this file: the switch is restored at once, and this is not done during another demonstration |
| NFR-01 and [P-F02.3 PRD](../features/P-F02.3-server-permission-lifecycle.md), AC-04.1 | **Not destructive,** but 50 timed trials each leave real rows in the shared data |

This file changes none of these. Until the plans are updated, do not run the conflicting steps on the hosted project (question 7).

## 5. Backward-compatible migrations

A phone may keep an old app for weeks while the shared database moves on. So **every migration must keep working with every released app version that someone may still have**. Today that means `v0.3.0`, `v0.4.0` and `v0.4.1`; each new release joins the list. The app cannot tell a user that it is too old, so no version drops off by itself: Lior decides when one is no longer supported.

`v0.4.1` calls these functions, and the two older versions call only some of them: `get_my_session`, `get_community_context`, `list_active_gates`, `create_one_time_permission`, `list_my_permissions`, `get_permission`, `link_for`.

| Allowed | Breaking |
|---|---|
| A new table or index | Removing or renaming anything a released app or function uses |
| A new column that is nullable or has a default | A new required parameter, or a changed or removed result field |
| A new function under a **new name** | A new value in a field that a released app already reads |
| A fix inside a function with the same inputs and results | A stricter rule or a removed right that refuses what a released app does today (one exception, below) |
| | A second version of a released function (same name) with extra optional parameters: the old call can no longer choose between the two |

**The exception: a protective limit.** It is allowed although it is stricter, when all of these hold: Lior approved it, normal use stays below it, and released apps handle the refusal without failing. The case so far is 50 new permissions per resident per day ([P-F02.3 PRD](../features/P-F02.3-server-permission-lifecycle.md), Q-F023-1, decided on 29 Dec 2026; no migration on `develop` has it yet). By reading its code, `v0.4.1` would keep the form and store nothing, but say "No connection. Your permission was not saved.", which is not the real reason.

**New values are easy to miss.** `v0.4.1` accepts only one-time permissions. If `list_my_permissions` returned one recurring permission, the whole list would fail in that app. P-F02.4 therefore has to send recurring permissions in another way, for example through a new function. Its draft PRD (open PR #319, Q-F024-4) recommends accepting this risk instead; that does not fit Lior's rule of 31 Dec and has to be settled before the PRD is approved.

**A breaking change takes three steps, in separate releases where needed:**

1. **Add** the new part next to the old one, and deploy it.
2. **Move:** release an app that uses the new part. The old part stays.
3. **Remove** the old part only when no supported version uses it. Removal is destructive, so Lior merges it ([operating model §5.1B](../team/ORCA_OPERATING_MODEL.md)).

**Order of a release:** merge, tag, deploy the database, check it, then give out the app.

### How this is checked

| Check | By | What it covers |
|---|---|---|
| PR into `develop` | **a person:** the author states which released functions change and why old apps still work; the reviewer confirms it | compatibility |
| Release review | **a person:** the whole migration list against each supported version | compatibility |
| `Supabase pgTAP` | CI | all migrations build from zero, and the current tests pass |
| Destructive scan | `Supabase deploy`, before a deploy | `DROP`, `TRUNCATE`, `DELETE`, type changes and similar |

**No automatic check runs an old app against a new database.** The scan looks for data loss, not compatibility: it does not report a rename, a new value or a changed result. Compatibility depends on the two reviews.

**Unreleased migrations now on `develop`:** by reading them, we found nothing that removes or changes the seven functions above. `20270111100000` changes a shared membership check that they use: it now also refuses a member without a role. The release review must confirm this. It was not tested with an old app.

## 6. Access, approvals and backups

These procedures stay exactly as they are.

- **Access:** Lior is the only owner of the Supabase organisation (D-71). Database credentials exist only in the GitHub environments, which accept only `main`; no agent or developer holds them ([`SERVER_SECRETS.md`](../../config/SERVER_SECRETS.md)).
- **Migration approval:** [`AGENTS.md`](../../AGENTS.md) §4.3 and §4.4, [operating model](../team/ORCA_OPERATING_MODEL.md) §5.1B, §5.2 and §7, D-77. Destructive migrations stay with Lior.

| Backup | Written requirement | State |
|---|---|---|
| Before each deploy | `Supabase deploy` makes an encrypted copy of schema, roles and data, kept for 30 days (D-77) | **Met.** The copy from `v0.4.1` expires on 28 Jan 2027 |
| Before each milestone demo | Lior makes a data dump by hand and keeps it outside Git ([setup decisions](../architecture/SUPABASE_SETUP_DECISIONS.md), "Backups on the Free plan") | **No record found** that this has been done |
| Restore | One backup is restored into a scratch **local** database (NFR plan §4.5) | **Not done yet.** Planned with the drill |
| Daily | None required | The Free plan has none ([pricing][spr]) |

**Unknown:** whether a database dump includes the Vault secrets that hold the invitation link tokens (D-65; check O-8 of the [setup decisions](../architecture/SUPABASE_SETUP_DECISIONS.md)). If they are missing or cannot be decrypted after a restore, owners cannot read their links again. The restore drill must check this.

Changes made between two deploys are in no automatic backup, and a setup run makes none. This matters more now that `develop` builds write to the same data.

**If a deploy fails,** the workflow stops and keeps the backup. The usual repair is a new migration. Restoring a backup loses everything written since, so only Lior decides that.

**Pausing.** A free project with low activity for 7 days is paused; the owner gets an e-mail about a week before ([pausing][pau]). Then the released app stops working too. Lior checks that the project is active before every demo or submission (D-62).

## 7. Choosing what goes into a release

A finished feature on `develop` is a candidate, not a commitment. This follows operating model §5.2 and D-86 and adds no approval: Lior decides which release carries a reserve feature, merges a release that is matrix-High or has a destructive migration, and approves each deploy (D-77).

1. **Start from what is due** in the [delivery plan](../sprints/DELIVERY_PLAN_2027.md). A reserve feature goes into the release that Lior chooses.
2. **Add the features it depends on.** For example, P-F04.3 needs P-F04.2, P-F02.3 and P-F05.2.
3. **Find the newest migration it needs.** Every older unreleased migration comes too, because they are applied in order.
4. **For each extra migration, decide:** safe without its feature (carry it and name it in the notes), or not safe (the later feature waits).
5. **Check old app versions** (section 5), and that nothing needs something that was left out.
6. **Check that `main` will have the workflow and script changes the migrations need.** `Supabase deploy` runs its scripts from `main`, not from the release tag. For example, `v0.5.0` must carry the scan fix of PR #280: without it, the deploy plan stops at `20270104090000`.
7. **Test the release branch itself**, not `develop`: CI builds its migrations from zero, and the demo script runs on a phone.

The table is a snapshot of 31 Dec 2026. The authority is [`supabase/migrations/`](../../supabase/migrations/) on `develop`, together with the open Pull Requests that add to it.

| Unreleased migration | Feature | Due |
|---|---|---|
| `20270104090000` | P-F05.2 activity log | W3, `v0.5.0` |
| `20270105090000` | P-F04.2 guest page | W3, `v0.5.0` |
| `20270111090000` | P-F01.3 community membership | W4, `v0.6.0` |
| `20270111100000` | P-F01.4 roles and gates | reserve |
| *`20270112090000`, open PR #318* | P-F02.3 suspend, resume, cancel | W4, `v0.6.0` |
| `20270118090000` | P-F06.3 AI pause | reserve |
| `20270125090000` | P-F05.4 notification switch | reserve |
| `20270125100000` | P-F05.3 push devices | W5 |
| `20270125110000` | P-F05.4 switch per permission | reserve |
| `20270125120000` | P-F05.3 no push to a phone that was left (RC2) | with every release that enables push |

- `v0.6.0` must carry P-F01.4 as well, because it sits between two W4 migrations.
- P-F01.3 could move into `v0.5.0` without extra migrations, because it comes directly after the two W3 files.

## 8. Onboarding the course TA

**In `v0.4.1`** a new user can create an account, but cannot join a community. Only Lior can approve a resident, with SQL.

**From P-F01.3 on** (planned for `v0.6.0`, Fri 15 Jan 2027): the course TA installs the app, creates an account and enters the community code, which Lior sends privately. The administrator of the demo community then approves the request in the app. Lior reads the code from the database once, since no screen shows it.

**E-mail confirmation is off.** Anyone can register with any address, so the administrator approves only a request that the person confirmed in another way. An unknown account sees nothing without the code and the approval. The built-in mail service delivers only to members of the Supabase organisation, so the course TA cannot reset a forgotten password by e-mail. An own mail service could solve this before `v1.0.0`, if a free one fits D-38 ([custom SMTP][smtp]).

Do not put the course TA's e-mail address into a setup-run file: those files are public.

## 9. Distribution

| Android | **GitHub Release APK (recommended)** | Firebase App Distribution |
|---|---|---|
| The TA's steps | Opens a link, downloads the APK, allows the install | Opens an invitation, signs in with Google, accepts, installs ([guide][ad]) |
| Expiry | None | Invitation 30 days, each release 150 days ([FAQ][adq]) |
| Who can download | Anyone, because the repository is public | Invited people only |
| Cost | $0 ([GitHub][gh]) | $0 ([pricing][fbp]) |

A public APK shows the address of the shared project. The key in the app is designed to be public. The remaining risk is unwanted sign-ups that use up the free quota.

**Android rules change in 2027.** Google will extend developer verification to all apps on certified devices ([Android][av]). Apps that are not registered then need an extra setup on the phone. A free "limited distribution" account covers up to 50 devices but asks for a Google payments profile ([Android][avl]); D-38 forbids payment methods, so this needs a check first.

**Release key.** Lior decided that one key signs the app and only he keeps it (#252). Today every release build is signed with the debug key and has version `1.0.0+1`, so do not give one to users. Before the first published APK:

1. Lior creates the key and an offline backup. If the key is lost, installed apps can never be updated.
2. An engineer changes the build so that it stops without the key, and raises the version number for each release.
3. Lior signs each release, built from its tag.

Android refuses an update signed with another key. A phone with a debug-signed build must uninstall it once, which deletes its local drafts. The course TA's first APK should therefore already carry the release key.

**Web.** Firebase Hosting is free and suitable, but the app is not ready: in a browser with Supabase it shows "offline" while it is online, the password-reset link opens only the Android app, and CI does not build for web.

## 10. When to separate development and production

**Before onboarding real users, the team reconsiders separate DEV and PROD environments** (Lior, 31 Dec 2026). Porta has no real users now. Until then, no second project is prepared.

## 11. Open questions for Lior

| # | Question | Recommendation |
|---|---|---|
| 1 | Should the course TA download the app from the public GitHub Release page? | Yes |
| 2 | Does the course TA need an account before 15 Jan? | Only if needed; then you approve that one account yourself. Otherwise at `v0.6.0` |
| 3 | May e-mail confirmation stay off, with no password reset for the course TA? | Yes |
| 4 | Who approves join requests in the demo community? | You, with the existing demo administrator account |
| 5 | May the web app wait until its known problems are fixed? | Yes, until `v0.6.0` or later |
| 6 | Where will you keep the release key, and will you sign each release? Will you open a free Android limited distribution account? | On your laptop with an offline backup; yes. Decide about the account in January, after checking that it needs no payment method |
| 7 | May the drills and tests that reset or delete hosted data (section 4) move to local Supabase? | Yes. The result then proves the procedure, not the hosted project, and the reports must say so |
| 8 | Does giving the course TA an account count as "onboarding real users"? | No: the course TA reviews the project. You called the TA an end user on 29 Dec and wrote on 31 Dec that Porta has no real users, so please confirm |

[pau]: https://supabase.com/docs/guides/platform/free-project-pausing
[spr]: https://supabase.com/pricing
[smtp]: https://supabase.com/docs/guides/auth/auth-smtp
[ad]: https://firebase.google.com/docs/app-distribution/get-set-up-as-a-tester?platform=android
[adq]: https://firebase.google.com/docs/app-distribution/troubleshooting
[fbp]: https://firebase.google.com/pricing
[gh]: https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases
[av]: https://developer.android.com/developer-verification
[avl]: https://developer.android.com/developer-verification/guides/limited-distribution
