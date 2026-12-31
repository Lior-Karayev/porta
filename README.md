# Porta

Scheduled, controlled guest access to (simulated) community gates. A Flutter/Dart course project, Kinneret College, 2026–27.

**Current checkpoint: CP1 — application development** (D-40, from 14 Dec 2026). CP0 (PRD and planning documentation) is closed. Flutter development has started within Lior's scope (shared infrastructure, Home and navigation, P-F01, P-F06). Flutter work on P-F02–P-F05 starts when their owners pick them up: Daniel owns P-F02 and P-F04, Avishag owns P-F03 and P-F05 (D-39, D-57).

**AI agents:** read [`AGENTS.md`](AGENTS.md) before doing anything. Claude Code loads it through [`CLAUDE.md`](CLAUDE.md).

## Scope (PRD v2.2)

Six major feature groups. Details are in PRD §7.

| ID | Feature group |
|---|---|
| P-F01 | Authentication and user management |
| P-F02 | Permission management |
| P-F03 | Guest invitations and sharing |
| P-F04 | Guest access and simulated gate |
| P-F05 | Activity history and notifications |
| P-F06 | AI-assisted permission creation |

Milestones: **M0** PRD submission 28 Nov 2026 · **M1** first MVP 12 Dec 2026 · **M2** Porta v1.0 30 Jan 2027 (proposed). Work runs in 14-day sprints.

## Run the app and tests

Flutter **3.50.3** stable (Dart **3.14.3**) is required. Check with `flutter --version`; if older, run `flutter upgrade`, and point your IDE's Flutter SDK path to the same installation. Then:

```bash
flutter pub get                      # install packages (also regenerates translations)
flutter run -d chrome                # run in the browser (or: -d <android/ios device>)
flutter run -d chrome --dart-define=PORTA_DEBUG_SIGNED_IN=true   # start signed in as the demo resident (debug only)
flutter build apk --release --dart-define=PORTA_DEMO=true         # a demo release build (shows "Demo Mode")

dart format --set-exit-if-changed .  # formatting check
flutter analyze                      # static analysis (must report 0 issues)
flutter test                         # unit and widget tests
flutter build web --no-web-resources-cdn   # web build smoke check (self-contained, see below)
```

**Offline web demo (no CDN).** The web demo needs no network (PRD §12). The default `flutter build web` loads CanvasKit from `www.gstatic.com` and fonts from `fonts.gstatic.com`, so the page stays blank when those hosts are blocked. Build with the flag below instead; every font (Roboto, Noto Sans Hebrew, and the ✦ marker) is bundled in `assets/fonts/` (see its `README.md`), so nothing is fetched from the internet:

```bash
flutter build web --no-web-resources-cdn --dart-define=PORTA_DEMO=true   # output: build/web
cd build/web && python3 -m http.server 8080 --bind 127.0.0.1             # any static server works
# open http://127.0.0.1:8080/
```

`--dart-define=PORTA_DEMO=true` is required: a release web build without it is a production build, which uses the Supabase backend only and refuses to start without a valid Supabase configuration (AC-14.17, D-60). A demo build uses the local backend only; `PORTA_BACKEND=supabase` is rejected there. Verified with every `*.gstatic.com` and `*.googleapis.com` host blocked: the app renders (English and Hebrew) and completes describe → draft → save (details in the PR). If you add a font or a script, bundle it too.

**Demo accounts and Demo Mode.** With the local backend (the default in development, and the only one in Demo Mode) users live on the device (`LocalAuthRepository`, demo-only, not security). Seeded fake accounts: `resident@porta.local` (resident) and `admin@porta.local` (administrator), password `porta-demo`; anyone can also sign up, and every new user becomes an approved resident of the demo community (D-49). The app shows a visible **Demo Mode** label on the sign-in and home screens. A **release** build without `--dart-define=PORTA_DEMO=true` is a *production* build: it never runs the demo-only backend (AC-14.17) and has no silent fallback to it (D-60). Only `lib/main.dart` reads `PORTA_DEMO`.

**Choosing the backend (D-60, D-69).** `--dart-define=PORTA_BACKEND=local|supabase` selects it; a wrong value stops the app at start-up.

| Build | `PORTA_BACKEND` not given | `local` | `supabase` |
|---|---|---|---|
| development (debug) | local | local | Supabase |
| demo (profile, or release with `PORTA_DEMO=true`) | local | local | **rejected** |
| production (release) | Supabase | **rejected** | Supabase |

Choosing Supabase also needs `--dart-define=SUPABASE_URL=https://<project>.supabase.co` (an `https` URL) and `--dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>`. Copy `config/local.example.json` (the names `PORTA_BACKEND`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` and `PORTA_INVITE_BASE_URL`, empty values) to the untracked `config/local.json`, fill it in and pass it with `--dart-define-from-file=config/local.json`; never commit the values (`git check-ignore config/local.json` must print the path). A development build may also use the local stack's loopback URL (`http://127.0.0.1:54321`, see `supabase/README.md`). Only the **publishable** key may be in the client: a secret or `service_role` key is rejected, and it must never be put in a build. `lib/core/config/app_config.dart` (`AppConfig.fromEnvironment`) reads these names. With Supabase selected, `lib/app/dependencies.dart` creates the one Supabase client (INF.1: `supabase_flutter`, the server status line and the offline banner) and the Supabase authentication adapter (P-F01.2: sign-up, sign-in, session restore, sign-out, password recovery); it never falls back to local data. These server features are wired too: community membership (P-F01.3, #56), the gate list (`list_active_gates()`, #193, an early slice of P-F01.4), one-time permissions (P-F02.2, #87), the invitation link (`link_for()`, #95), the activity history (#63), the account's entry-notification switch (#71) and the AI drafts (`ai-draft`, #114, used only after the data-use notice is accepted). Recurring permissions, and suspending or cancelling one, come later (P-F02.3, P-F02.4). `PORTA_INVITE_BASE_URL` is the public address of the guest page, for example `https://guest.example/i/`; without it the app runs, and only sharing an invitation shows an error. The host must be one **the team controls**: whoever runs the page at that address can read the token of every link opened there. Until Firebase Hosting exists, use a reserved name (`https://guest.example/i/`, development builds only: a production build refuses it) or leave it empty. Valid values: P-F03.2 PRD §11.

**The hosted project (URL and publishable key).** The two values are repository variables of `Lior-Karayev/porta`: `PORTA_SUPABASE_URL` and `PORTA_SUPABASE_PUBLISHABLE_KEY`. The key is public by design (a publishable key, protected by row-level security). Reading a variable needs collaborator access. Copy `config/local.example.json` to `config/local.json`, then read the values with the GitHub CLI and type them in:

```text
gh variable get PORTA_SUPABASE_URL -R Lior-Karayev/porta
gh variable get PORTA_SUPABASE_PUBLISHABLE_KEY -R Lior-Karayev/porta
```

Set `PORTA_BACKEND` to `supabase` and put the two values in `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Set `PORTA_INVITE_BASE_URL` too (see above; until the guest page is hosted, `https://guest.example/i/` works in development builds only): S-05 without a valid value always answers "The link could not be prepared", and Retry cannot help. **A release build needs the same names**; before a release, check that `PORTA_INVITE_BASE_URL` is the real Firebase Hosting address. The file is ignored by Git; never copy the values into a tracked file, a pull request or a comment. **The hosted project has no seed users** (the local seed is never applied there, and its test password must never be used there). The demo community "Porta Demo" will be created by a setup run; until it has run, a hosted sign-in has no community to join. For local work against the stack in `supabase/README.md`, use the loopback URL and the local stack's key instead.

Code layout: `lib/app/` (app widget, router, `dependencies.dart` composition root), `lib/core/` (config, theme, l10n, errors), `lib/features/<feature>/{domain,data,presentation}/`, `lib/shared/widgets/`. `test/` mirrors `lib/`. To add a feature, create its folder under `lib/features/`, register its objects in `dependencies.dart` and its routes in `router.dart`. Hebrew is the default language (right to left); strings live in `lib/core/l10n/arb/`.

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
| `docs/testing/` | Test reports |
| `docs/learning/` | Code Concepts Index (`CODE_CONCEPTS.md` and `concepts/`, one file per new concept) |

## How work is merged

Work branches start from `develop`, the default integration branch, and every change goes through a Pull Request to `develop` that declares its risk class (severity × likelihood, with minimum classes for sensitive changes). Feature PRs are squash-merged into `develop`; `main` is the release branch and changes only through release PRs, which carry only the submission features due that week (D-86), and hotfix PRs. Lior, Daniel, Avishag and the Project Director (`porta-project-director`, a desktop Orca bot invoked on demand) may merge an ordinary PR into `develop` once its required checks are green at the head (integration-first, D-79); the Project Director then runs quality assurance on `develop`, and a comprehensive integration review before each release. Only Lior and the Project Director merge into `main`. PRs with reserved content (for example governance or CI) are merged by Lior or, without a High risk score and after an independent review, by the Project Director (D-86); destructive migrations, credentials, billing and repository settings stay with Lior. Full rules: `AGENTS.md` §4 and [`docs/team/ORCA_OPERATING_MODEL.md`](docs/team/ORCA_OPERATING_MODEL.md) (D-72, D-73, D-79, D-86).
