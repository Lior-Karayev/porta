# Porta

Porta gives guests scheduled, controlled access to community gates. A resident creates a permission, for example "one entry on Tuesday between 10:00 and 12:00", and shares it as a link. All gates are **simulated**; no real gate is connected. Porta is a Flutter course project, Kinneret College, 2026–27.

- **[For Users & Course Reviewer](#for-users--course-reviewer):** install and use the released app.
- **[For Developers](#for-developers):** build, test and contribute.

---

# For Users & Course Reviewer

This part describes the **released version only: [v0.4.1](https://github.com/Lior-Karayev/porta/releases/tag/v0.4.1), 29 Dec 2026** (branch `main`). Features still in development are not listed.

## Get the app

| | Status |
|---|---|
| **Android** | **Not available for download yet.** We plan to add the app file to a later [release](https://github.com/Lior-Karayev/porta/releases); no date is set yet |
| **Web** | Not available yet |
| **iPhone** | Not planned |

**Installing on Android, once the file is published:**

1. On your phone, open the [latest release](https://github.com/Lior-Karayev/porta/releases/latest).
2. Under **Assets**, tap the file that ends in `.apk`.
3. If Android asks, allow your browser to install apps.
4. Open the file and tap **Install**.

You will need no other software and no settings.

## Register and join the demo community

1. Open Porta and create an account with your name, e-mail and a password.
2. Join the demo community. **This step is not in v0.4.1:** a new account sees "Joining a community comes later". It is planned for v0.6.0 (January 2027): you will enter a community code, and the administrator will approve you.

The project team will send you the code privately. Until then, if you need access to the demo community, contact the team through the course's usual channel, or open an [issue](https://github.com/Lior-Karayev/porta/issues) that asks the team to contact you. Issues are public: do not write an e-mail address, phone number or code there.

Please keep your password safe: Porta cannot reset it yet.

## What you can do in v0.4.1

As an approved resident of a community:

- **Sign up, sign in and sign out.** You stay signed in when you reopen the app.
- **Create a one-time permission:** guest name, gate, time window and number of entries.
- **Describe a permission in your own words**, in Hebrew or English, and get a draft to check. The text is analysed on your phone.
- **See your permissions** and their status on any phone where you sign in. Without a connection, you see the last saved list and its time.
- **Share an invitation** as a link or QR code.
- **Use the app in Hebrew or English.** It follows the language of your phone.

**Not in this version:** the page that a guest sees after opening the link, opening a gate, recurring permissions, suspending or cancelling a permission, activity history, notifications, joining a community and password reset.

## Release notes

[v0.4.1](https://github.com/Lior-Karayev/porta/releases/tag/v0.4.1) · [all releases](https://github.com/Lior-Karayev/porta/releases)

---

# For Developers

**Current checkpoint: CP1 — application development** (D-40, from 14 Dec 2026). CP0 (PRD and planning documentation) is closed. Feature owners: Lior P-F01, P-F06 and shared infrastructure; Daniel P-F02 and P-F04; Avishag P-F03 and P-F05 (D-39, D-57).

**AI agents:** read [`AGENTS.md`](AGENTS.md) before doing anything. Claude Code loads it through [`CLAUDE.md`](CLAUDE.md).

## Scope (PRD v2.2)

Six major feature groups. Details are in PRD §7; the weekly plan is in [`DELIVERY_PLAN_2027.md`](docs/sprints/DELIVERY_PLAN_2027.md).

| ID | Feature group |
|---|---|
| P-F01 | Authentication and user management |
| P-F02 | Permission management |
| P-F03 | Guest invitations and sharing |
| P-F04 | Guest access and simulated gate |
| P-F05 | Activity history and notifications |
| P-F06 | AI-assisted permission creation |

## Prerequisites

- **Git**, and the [GitHub CLI](https://cli.github.com/) signed in to your account. Contributor setup: [`CONTRIBUTOR_SETUP.md`](docs/team/CONTRIBUTOR_SETUP.md).
- **Flutter 3.50.3** stable (Dart **3.14.3**). Check with `flutter --version`; if older, run `flutter upgrade`, and point your IDE's Flutter SDK path to the same installation.
- **Android SDK** for the Android app, or Chrome for the browser.
- **Docker and the Supabase CLI** only for local database work.

## Branch workflow

1. Take a task from the [GitHub Project](https://github.com/users/Lior-Karayev/projects/3) ([task workflow](.claude/skills/porta-task-workflow/SKILL.md)).
2. Branch from the latest `develop`: `feature/`, `fix/`, `integration/` or `docs/` + `<issue>-<description>`.
3. Open a Pull Request into `develop`.

`develop` holds work in progress. `main` holds released versions only.

## Choose where the app gets its data

| Backend | Use it for | Needs |
|---|---|---|
| **Local demo data** (default) | screens and app logic | nothing |
| **Local Supabase** | migrations, database tests, server features that are not released yet | Docker |
| **Hosted project** | integration and demonstrations of released server features | a configuration file |

### Connect to the hosted project

Porta has one hosted Supabase project. Builds from `main` and `develop` share it, **with the same accounts, permissions and gates**. Copy `config/local.example.json` to `config/local.json` (ignored by Git) and fill it in:

```json
{
  "PORTA_BACKEND": "supabase",
  "SUPABASE_URL": "<repository variable PORTA_SUPABASE_URL>",
  "SUPABASE_PUBLISHABLE_KEY": "<repository variable PORTA_SUPABASE_PUBLISHABLE_KEY>",
  "PORTA_INVITE_BASE_URL": "https://guest.example/i/"
}
```

```bash
flutter run --dart-define-from-file=config/local.json
```

How to read the two variables: [integration guide §4.1a](docs/team/INTEGRATION_GUIDE.md). Before you connect:

- **A new account has no community yet.** Until joining is released (P-F01.3), only Lior can approve it, so you cannot create permissions before that. Ask Lior in the team's usual channel (not in a public issue or Pull Request) and give the name on your account.
- **The data is shared and kept.** Use your own account and invented guest names, and do not change or remove data that you did not create.
- **The hosted database has the last release, not `develop`.** A feature that needs an unreleased migration does not work there; use local Supabase ([details](docs/operations/ENVIRONMENTS.md#3-how-the-hosted-project-changes)).
- **Never run destructive or automated database tests there** ([testing rule](docs/operations/ENVIRONMENTS.md#4-testing-rule)). The local seed and its test password are never used there.

## Run the app and tests

```bash
flutter pub get                      # install packages (also regenerates translations)
flutter run -d chrome                # run in the browser (or: -d <android/ios device>)
flutter run -d chrome --dart-define=PORTA_DEBUG_SIGNED_IN=true   # start signed in as the demo resident (debug only)

dart format --set-exit-if-changed .  # formatting check
flutter analyze                      # static analysis (must report 0 issues)
flutter test                         # unit and widget tests
flutter build web --no-web-resources-cdn   # web build smoke check (self-contained, see below)
```

With Supabase selected, use Android: in a browser the app shows "offline" although the server answers.

## Build an APK

```bash
flutter build apk --debug                                              # local demo data
flutter build apk --release --dart-define=PORTA_DEMO=true              # demo release build (shows "Demo Mode")
flutter build apk --release --dart-define-from-file=config/local.json  # production build for the hosted project
```

Build a release for users from its tag only. A production build needs all four names of `config/local.example.json`, with the real guest page address in `PORTA_INVITE_BASE_URL`. Release builds are still signed with the debug key, so do not give them to users (#252).

## Local Supabase and database tests

Setup, seed accounts, database tests and Windows notes: [`supabase/README.md`](supabase/README.md). In short, with Docker running and Supabase CLI 3.6.0:

```bash
supabase start      # local stack
supabase db reset   # all migrations, then the seed
supabase test db    # pgTAP database tests
```

In a development build, use `http://127.0.0.1:54321` (browser) or `http://10.0.2.2:54321` (Android emulator) as `SUPABASE_URL`, and the publishable key from `supabase status`. Migration rules: [`supabase/migrations/README.md`](supabase/migrations/README.md); every migration must also [keep released app versions working](docs/operations/ENVIRONMENTS.md#5-backward-compatible-migrations). Test reports: [`docs/testing/`](docs/testing/).

## Demo accounts and Demo Mode

With the local backend (the default in development, and the only one in Demo Mode) users live on the device (`LocalAuthRepository`, demo-only, not security). Two seeded fake accounts, a resident and an administrator, are defined in `lib/core/local_seed/local_seed.dart`; anyone can also sign up, and every new user becomes an approved resident of the demo community (D-49). The app shows a visible **Demo Mode** label on the sign-in and home screens. A **release** build without `--dart-define=PORTA_DEMO=true` is a *production* build: it never runs the demo-only backend (AC-14.17) and has no silent fallback to it (D-60). Only `lib/main.dart` reads `PORTA_DEMO`.

## Offline web demo (no CDN)

The web demo needs no network (PRD §12). The default `flutter build web` loads CanvasKit from `www.gstatic.com` and fonts from `fonts.gstatic.com`, so the page stays blank when those hosts are blocked. Build with the flag below instead; every font (Roboto, Noto Sans Hebrew, and the ✦ marker) is bundled in `assets/fonts/` (see its `README.md`), so nothing is fetched from the internet:

```bash
flutter build web --no-web-resources-cdn --dart-define=PORTA_DEMO=true   # output: build/web
cd build/web && python3 -m http.server 8080 --bind 127.0.0.1             # any static server works
# open http://127.0.0.1:8080/
```

`--dart-define=PORTA_DEMO=true` is required: a release web build without it is a production build, which uses the Supabase backend only and refuses to start without a valid Supabase configuration (AC-14.17, D-60). A demo build uses the local backend only; `PORTA_BACKEND=supabase` is rejected there. Verified with every `*.gstatic.com` and `*.googleapis.com` host blocked: the app renders (English and Hebrew) and completes describe → draft → save (details in the PR). If you add a font or a script, bundle it too.

## Choosing the backend

`--dart-define=PORTA_BACKEND=local|supabase` selects it; a wrong value stops the app at start-up.

| Build | `PORTA_BACKEND` not given | `local` | `supabase` |
|---|---|---|---|
| development (debug) | local | local | Supabase |
| demo (profile, or release with `PORTA_DEMO=true`) | local | local | **rejected** |
| production (release) | Supabase | **rejected** | Supabase |

Choosing Supabase also needs `--dart-define=SUPABASE_URL=https://<project>.supabase.co` (an `https` URL) and `--dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>`. Copy `config/local.example.json` (the names `PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` and `PORTA_INVITE_BASE_URL`, empty values) to the untracked `config/local.json`, fill it in and pass it with `--dart-define-from-file=config/local.json`; never commit the values (`git check-ignore config/local.json` must print the path). A development build may also use the local stack's loopback URL (`http://127.0.0.1:54321`, see `supabase/README.md`). Only the **publishable** key may be in the client: a secret or `service_role` key is rejected, and it must never be put in a build. `lib/core/config/app_config.dart` (`AppConfig.fromEnvironment`) reads these names. With Supabase selected, `lib/app/dependencies.dart` creates the one Supabase client (INF.1: `supabase_flutter`, the server status line and the offline banner) and the Supabase authentication adapter (P-F01.2: sign-up, sign-in, session restore, sign-out, password recovery); it never falls back to local data. These server features are wired too: community membership (P-F01.3, #56), the gate list (`list_active_gates()`, #193, an early slice of P-F01.4), one-time permissions (P-F02.2, #87), the invitation link (`link_for()`, #95), the activity history (#63), the account's entry-notification switch (#71) and the AI drafts (`ai-draft`, #114, used only after the data-use notice is accepted). Recurring permissions, and suspending or cancelling one, come later (P-F02.3, P-F02.4). `PORTA_INVITE_BASE_URL` is the public address of the guest page, for example `https://guest.example/i/`; without it the app runs, and only sharing an invitation shows an error. The host must be one **the team controls**: whoever runs the page at that address can read the token of every link opened there. Until Firebase Hosting exists, use a reserved name (`https://guest.example/i/`, development builds only: a production build refuses it) or leave it empty. Valid values: P-F03.2 PRD §11.

## Code layout

`lib/app/` (app widget, router, `dependencies.dart` composition root), `lib/core/` (config, theme, l10n, errors), `lib/features/<feature>/{domain,data,presentation}/`, `lib/shared/widgets/`. `test/` mirrors `lib/`. To add a feature, create its folder under `lib/features/`, register its objects in `dependencies.dart` and its routes in `router.dart`. Hebrew is the default language (right to left); strings live in `lib/core/l10n/arb/`.

## Repository map

| Path | Contents |
|---|---|
| `AGENTS.md` | Mandatory rules for every AI agent (single source) |
| `CLAUDE.md` | Claude Code entry point; imports `AGENTS.md` |
| `docs/prd/Porta-PRD.pdf` | Submission-ready Master PRD (single PDF) |
| `docs/prd/src/*.html` | PRD source, in parts (diagrams in Mermaid, wireframes in HTML/CSS) |
| `docs/prd/build.sh` | Rebuilds the PDF (needs Google Chrome; loads Mermaid from jsDelivr) |
| `docs/CP0_CHECKLIST.md` | Assignment requirements → PRD coverage (CP0, closed) |
| `docs/team/` | Contributor registry, workflow, GitHub protection guide |
| `docs/decisions/DECISION_LOG.md` | Confirmed / proposed / open decisions |
| `docs/features/` | Feature PRDs (15-section template, D-41; one per feature before it is built) |
| `docs/sprints/` | Sprint plan, sprint report template, carryover log |
| `docs/worklogs/` | Work logs: one folder per contributor, one file per entry (D-82), plus the earlier `contributor-{a,b,c}.md` |
| `docs/reviews/` | Review log and detailed review findings |
| `docs/operations/ENVIRONMENTS.md` | The shared hosted project: use, testing and migration rules, releases, open questions |
| `docs/releases/` | Release notes |
| `docs/testing/` | Test reports |
| `docs/learning/` | Code Concepts Index (`CODE_CONCEPTS.md` and `concepts/`, one file per new concept) |

## Review, merge and deployment policies

Work branches start from `develop`, the default integration branch, and every change goes through a Pull Request to `develop` that declares its risk class (severity × likelihood, with minimum classes for sensitive changes). Feature PRs are squash-merged into `develop`; `main` is the release branch and changes only through release PRs, which carry only the submission features due that week (D-86), and hotfix PRs. Lior, Daniel, Avishag and the Project Director (`porta-project-director`, a desktop Orca bot invoked on demand) may merge an ordinary PR into `develop` once its required checks are green at the head (integration-first, D-79); the Project Director then runs quality assurance on `develop`, and a comprehensive integration review before each release. Only Lior and the Project Director merge into `main`. PRs with reserved content (for example governance or CI) are merged by Lior or, without a High risk score and after an independent review, by the Project Director (D-86); destructive migrations, credentials, billing and repository settings stay with Lior. Full rules: `AGENTS.md` §4 and [`docs/team/ORCA_OPERATING_MODEL.md`](docs/team/ORCA_OPERATING_MODEL.md) (D-72, D-73, D-79, D-86).

**Deployment.** Changes reach the hosted database only through the `Supabase deploy` workflow, for a release tag on `main` and with Lior's approval (D-77). Nobody deploys from their own computer. Hosted secrets: names only, in [`config/SERVER_SECRETS.md`](config/SERVER_SECRETS.md). Environments and release selection: [`ENVIRONMENTS.md`](docs/operations/ENVIRONMENTS.md).

**This README.** The user part describes `main`, although `develop` is the default branch. Change it only for a release.
