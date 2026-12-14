# Porta — Integration guide for contributors

| | |
|---|---|
| For | Daniel Benfusi (A), Avishag Yonatan (B), Lior Karayev (C) and the AI agents working for them |
| Status | **Proposed** with the architecture (D-44 to D-48). Binding rules stay in `AGENTS.md`, `CONTRIBUTORS.md` and `WORKFLOW.md`. |
| Read first | [`docs/architecture/BACKEND_ARCHITECTURE.md`](../architecture/BACKEND_ARCHITECTURE.md) |

This guide is the practical "how do I plug my work in" page. It does not change who owns what.
Ownership is in [`CONTRIBUTORS.md`](CONTRIBUTORS.md). If this page disagrees with `AGENTS.md`,
`AGENTS.md` wins.

---

## 1. One-time setup

```bash
git clone https://github.com/Lior-Karayev/porta.git && cd porta
flutter --version          # stable channel; the repo targets Dart ^3.14
flutter pub get
flutter run                # runs on the local in-memory backend: no keys, no network
```

- Debug builds show the seeded demo accounts on the sign-in screen (architecture §6). You can also
  start already signed in: `flutter run --dart-define=PORTA_DEBUG_SIGNED_IN=true`.
- Nothing in the project costs money (D-38). Never add a key, a billing account or a paid
  package. If something seems to need one, stop and ask (AGENTS.md §6).

---

## 2. Who owns which folder

Folders follow features, so ownership follows the feature owner in `CONTRIBUTORS.md`.

| Path | Owner today (D-24, on `main`) | Owner if D-39 is merged (PR #3) |
|---|---|---|
| `lib/main.dart`, `lib/app/`, `lib/core/`, `lib/shared/widgets/` | Shared. Changes are coordinated by C (integration, cross-component contracts) | C (shared infrastructure, Home and navigation) |
| `lib/features/home/` | A (screens), coordinated by C | C |
| `lib/features/auth/` (P-F01) | `presentation/`: A · `data/`: B · `domain/` contract: C. Sprint 01 slice (sign-up, sign-in, session restore, sign-out) built by C under the pending collaboration (D-47) | C |
| `lib/features/community/` (gates, read-only) | B (data) · `domain/` contract: C. Sprint 01 local version (seed) built by C | C (shared infrastructure, seed) |
| `lib/features/permissions/` (P-F02) | `presentation/`: A · `data/` and validation: B. The `domain/` contract in architecture §3.5 is only a proposal; C builds no P-F02 code in Sprint 01 | A and B together (split open, Q-18) |
| `lib/features/ai_draft/` (P-F06) | `presentation/`: A · `data/gemini/` and the later proxy: B · `domain/` contract: C. Sprint 01 built by C's agents under the pending collaboration (D-47): local parser, drafts, Gemini client (LIO-19) | C |
| `lib/features/<feature>/data/supabase/` | B (backend and data) | The feature's owner |
| `docs/architecture/` | C (cross-component contracts) | C (shared infrastructure) |
| `.github/workflows/` | C (CI) | C (shared infrastructure) |
| `test/` | Same owner as the `lib/` file it tests | Same |

Changing a file you do not own is fine **when it is coordinated**. Say so in the PR, tag the
owner, and keep the change small (AGENTS.md §2). Never rewrite or merge someone else's PR.

---

## 3. How A adds a screen and a route

Example: the Activity screen (S-06) replaces its placeholder. It assumes P-F02 has provided a
`PermissionRepository` (architecture §3.5).

1. **Controller** (if the screen has state): `lib/features/activity/presentation/activity_controller.dart`,
   a `ChangeNotifier` that receives the interfaces it needs in its constructor:

   ```text
   class ActivityController extends ChangeNotifier {
     ActivityController({required PermissionRepository permissions}) : _permissions = permissions;
     final PermissionRepository _permissions;   // interface, never Local… or Supabase…
     bool isBusy = false; AppFailure? lastFailure; List<Permission> items = const [];
     Future<void> load() async { … try / on PermissionFailure catch … notifyListeners(); }
   }
   ```

2. **Screen**: `lib/features/activity/presentation/activity_screen.dart`. Create the controller
   with `ChangeNotifierProvider(create: (context) => ActivityController(permissions: context.read<PermissionRepository>())..load())`,
   and read it with `context.watch<ActivityController>()`. Show `lastFailure` through a localised
   message (architecture §4). Never show `detail`.
3. **Strings**: add keys to `lib/core/l10n/arb/app_he.arb` (Hebrew is Must, NFR-17) and
   `app_en.arb`, then run `flutter gen-l10n` (or just `flutter run`). Use `context.l10n.<key>`.
4. **Route**: in `lib/app/router.dart`, add the name and path constants to `AppRoutes` (with the
   PRD screen ID in the DartDoc), then add a `GoRoute`. Put it under the `ShellRoute` if it is a tab,
   and at the top level if it opens full screen. Navigate with `context.goNamed(AppRoutes.x)` or
   `pushNamed`. Never hard-code a path string in a screen.
5. **Guard**: nothing to do. `redirectForSession` already sends signed-out users to `/sign-in`
   for every route except sign-in. If a screen is admin-only, check `AppUser.role` in the
   screen *and* rely on the backend (FR-03). The client check is for display only.
6. **Tests**: `test/features/activity/presentation/activity_screen_test.dart`. Pump with the
   helper in `test/helpers/pump_app.dart` and a **fake** repository (a small class that
   `implements PermissionRepository`). Add a route test in `test/app/router_test.dart`.
7. Run the checks (§6), then open the PR (§5).

A screen must not import anything from `data/`. If it needs data that no interface offers yet,
ask for the interface change first (§4.3).

---

## 4. How B plugs in a `data/supabase/` implementation

Only after D-34 (Supabase Free) is confirmed (Q-09). Until then, the `local` backend is the only
one, and nothing provider-specific is added.

1. **Dependency**: add `supabase_flutter` (free) to `pubspec.yaml` in its own PR, with the version
   checked on pub.dev. Free tier only, no billing account (D-38).
2. **Config**: add `supabase` to `BackendKind` in `lib/core/config/app_config.dart`, and read
   `PORTA_BACKEND`, `SUPABASE_URL` and `SUPABASE_ANON_KEY` from `--dart-define` in
   `AppConfig.fromEnvironment()`. **Never commit the values.** Keep them in an untracked
   `--dart-define-from-file=config/local.json` (listed in `.gitignore`). The service-role key never
   goes into the app.
3. **Implementation**: `lib/features/<feature>/data/supabase/supabase_<name>_repository.dart`
   `implements` the interface from `domain/` exactly. Follow the mapping table in architecture §8.
   Catch every SDK exception at the boundary and throw the feature's `AppFailure` subclass
   (architecture §4). Keep the Postgres row ↔ entity mapping in one `…_mapper.dart`.
4. **Server side**: SQL migrations, RLS policies and database functions go in `supabase/` at the
   repo root (to be created by B), with a README describing how to apply them. Every rule in
   architecture §7 is enforced there.
5. **Wire it**: add one `case BackendKind.supabase:` to `lib/app/dependencies.dart`. No screen and
   no controller changes. If you find you need one, the contract is wrong: see §4.3.
6. **Tests**: unit-test the mapper and the exception mapping with a fake or mocked client. CI must
   never call a real Supabase project. Test RLS and functions separately (e.g. SQL tests run
   against a local `supabase start` instance, which is free).

### 4.2 How P-F02 consumes a P-F06 draft (later)

P-F06 saves `PermissionDraft`s and never creates permissions. When the P-F02 owners build S-03:

1. Read a draft with `DraftRepository.get(id)` (route parameter `draftId`).
2. Pre-fill the form from `draft.fields`. Show every `draft.flags` entry as an empty "please
   choose" field. Map `gateName` to a `Gate` through `GateRepository`.
3. On Save, build a `NewOneTimePermission(createdVia: PermissionCreatedVia.aiDraft, …)` and call
   `PermissionRepository.createOneTimePermission`. When that succeeds, `DraftRepository.delete(id)`.

`ai_draft/` must keep compiling without `permissions/`. Only `permissions/` imports `ai_draft/domain`.

### 4.2a Gemini key (LIO-19 and anyone running the app with AI)

- Create a key on the Gemini API **free tier**, in a Google project with **no billing account**
  (D-38). Never attach a payment method.
- Put it in `config/local.json` (`{"GEMINI_API_KEY": "…"}`). LIO-19 adds `config/local.json` to
  `.gitignore` before any key exists (check with `git check-ignore config/local.json`). Then run
  `flutter run --dart-define-from-file=config/local.json`. Never commit it, paste it into an Issue or PR,
  or log it.
- Without a key, the app works: the local parser is used (`notConfigured`).
- **A key in `--dart-define` is compiled into the app and can be extracted from the APK.** Use it
  only for local runs and demos, and never in a build shared outside the team. Rotate it if a
  build leaks. The target design is the backend proxy (NFR-21, D-48).

### 4.3 Changing a contract

The interfaces in `domain/` are shared by A's screens, B's implementations and C's local
implementations. To change one:

1. Open a PR that changes `docs/architecture/BACKEND_ARCHITECTURE.md` §3 **and** the `domain/` file
   together, and every implementation and fake in the same PR, so `main` keeps compiling.
2. Prefer **additive** changes: a new method, or a new optional named parameter.
3. Tag the owners of the other layers (A, B, C) for review. C coordinates cross-component
   contracts.

---

## 5. Branches, commits and PRs

The full rules are in [`WORKFLOW.md`](WORKFLOW.md) §3 and `AGENTS.md` §4. In short:

- One branch per task from the latest `main`: `<type>/<issue>-<short-name>`, e.g.
  `feat/21-activity-screen`. Sprint 01 agent tasks use `s01/<name>`.
- Push with `git push -u origin <branch>`. Never push to `main`, never force-push a shared branch.
- Commits: `feat:`, `fix:`, `docs:`, `test:`, `chore:`; small and focused; no secrets.
- Open the PR with `gh pr create --base main`, copy the PR checklist from `WORKFLOW.md` §3, link
  the Issue, and write "Depends on #N" when the PR builds on another open PR.
- An agent-written PR starts with `Agent: <role> (…)`.
- **Only Lior merges** (D-26). Agents never merge or enable auto-merge, and nobody merges or approves another
  contributor's PR on their behalf.

---

## 6. Running the checks

Run these before every push. CI (`.github/workflows/flutter-ci.yml`, PR #6) runs the same ones:

```bash
dart format --output=none --set-exit-if-changed .   # formatting (fix with: dart format .)
flutter analyze                                       # lints (flutter_lints) and type errors
flutter test                                          # unit + widget tests
```

Useful extras:

```bash
flutter test test/features/auth                       # one folder
flutter test --coverage                               # writes coverage/lcov.info
flutter run --dart-define=PORTA_DEBUG_SIGNED_IN=true  # skip sign-in (debug builds only)
```

Layering check (quick manual test until a lint exists). Both commands must print nothing:

```bash
grep -rlE "package:(flutter|supabase_flutter|firebase_)" lib/features/*/domain
grep -rlE "/data/" lib/features/*/presentation
```

---

## 7. Definition of done for an integration PR

- [ ] Screens and controllers import only `domain/` interfaces (§6 layering check passes).
- [ ] New public classes and methods have DartDoc (AGENTS.md §7).
- [ ] Format, analyze and tests pass locally and in CI.
- [ ] Hebrew strings exist for every new UI text.
- [ ] Contract changes are in the architecture doc and the code in the same PR (§4.3).
- [ ] No key, token or `config/local.json` in the diff.
- [ ] Work log and Code Concepts Index updated where relevant (AGENTS.md §8).
