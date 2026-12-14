# Porta

Scheduled, controlled guest access to (simulated) community gates. A Flutter/Dart course project, Kinneret College, 2026–27.

**Current checkpoint: CP0 — PRD and planning documentation only.** No application code exists yet. Flutter development starts only after Lior authorises the next checkpoint.

**AI agents:** read [`AGENTS.md`](AGENTS.md) before doing anything. Claude Code loads it through [`CLAUDE.md`](CLAUDE.md).

## Scope (PRD v2.0)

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

Flutter is installed in a project toolchain folder (see `docs/team/`); put it on your `PATH` first, then:

```bash
flutter pub get                      # install packages (also regenerates translations)
flutter run -d chrome                # run in the browser (or: -d <android/ios device>)
flutter run -d chrome --dart-define=PORTA_DEBUG_SIGNED_IN=true   # start signed in as the demo resident (debug only)
flutter build apk --release --dart-define=PORTA_DEMO=true         # a demo release build (shows "Demo Mode")

dart format --set-exit-if-changed .  # formatting check
flutter analyze                      # static analysis (must report 0 issues)
flutter test                         # unit and widget tests
flutter build web                    # web build smoke check
```

**Demo accounts and Demo Mode.** Sprint 01 has no network backend: users live on the device (`LocalAuthRepository`, demo-only, not security). Seeded fake accounts: `resident@porta.local` (resident) and `admin@porta.local` (administrator), password `porta-demo`; anyone can also sign up, and every new user becomes an approved resident of the demo community (D-49). The app shows a visible **Demo Mode** label on the sign-in and home screens. A **release** build without `--dart-define=PORTA_DEMO=true` is a *production* build: it refuses to start, because the demo-only backend must never run there (AC-14.17). Only `lib/main.dart` reads `PORTA_DEMO`.

Code layout: `lib/app/` (app widget, router, `dependencies.dart` composition root), `lib/core/` (config, theme, l10n, errors), `lib/features/<feature>/{domain,data,presentation}/`, `lib/shared/widgets/`. `test/` mirrors `lib/`. To add a feature, create its folder under `lib/features/`, register its objects in `dependencies.dart` and its routes in `router.dart`. Hebrew is the default language (right to left); strings live in `lib/core/l10n/arb/`.

## Repository map

| Path | Contents |
|---|---|
| `AGENTS.md` | Mandatory rules for every AI agent (single source) |
| `CLAUDE.md` | Claude Code entry point; imports `AGENTS.md` |
| `docs/prd/Porta-PRD.pdf` | Submission-ready Master PRD (single PDF) |
| `docs/prd/src/*.html` | PRD source, in parts (diagrams in Mermaid, wireframes in HTML/CSS) |
| `docs/prd/build.sh` | Rebuilds the PDF (needs Google Chrome; loads Mermaid from jsDelivr) |
| `docs/CP0_CHECKLIST.md` | Assignment requirements → PRD coverage |
| `docs/team/` | Contributor registry, workflow, GitHub protection guide |
| `docs/decisions/DECISION_LOG.md` | Confirmed / proposed / open decisions |
| `docs/features/` | Feature PRDs (template now; one per feature before it is built) |
| `docs/sprints/` | Sprint plan, sprint report template, carryover log |
| `docs/worklogs/` | One work log per contributor |
| `docs/reviews/` | Review log and detailed review findings |
| `docs/testing/` | Test reports |
| `docs/learning/` | Code Concepts Index |

## How work is merged

Every change goes through a Pull Request to `main`. Agents open PRs and stop at `READY_FOR_HUMAN_REVIEW`. **Only Lior authorises a merge**, one PR at a time (`AGENTS.md` §4).
