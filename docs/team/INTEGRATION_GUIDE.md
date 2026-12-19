# Porta — Integration guide for contributors

| | |
|---|---|
| For | Daniel Benfusi, Avishag Yonatan, Lior Karayev and the AI agents working for them. Ownership is by feature (D-39), not by layer: this guide says "the feature owner", never A/B/C |
| Status | **Confirmed** (architecture decisions D-51 to D-53 confirmed by Lior on 16 Dec 2026, with Sprint 02 environment configuration in D-60; D-54 is a superseded note; product decisions D-44 to D-50 are on `main`, merged with PR #5). Binding rules stay in `AGENTS.md`, `CONTRIBUTORS.md` and `WORKFLOW.md`. |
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
  start already signed in: `flutter run --dart-define=PORTA_DEBUG_SIGNED_IN=true`. That bypass works
  in **debug builds only** (`kDebugMode`, D-53). Profile and release builds ignore it.
- **Demo release build** (local backend, with the visible "Demo Mode" label):
  `flutter build apk --release --dart-define=PORTA_DEMO=true`. A release build **without**
  `PORTA_DEMO` refuses to start until a real backend exists. This is intentional (AC-14.17,
  architecture §5).
- Nothing in the project costs money (D-38). Never add a key, a billing account or a paid
  package. If something seems to need one, stop and ask (AGENTS.md §6).

---

## 2. Who owns which folder

Folders follow features, so ownership follows the feature owner in `CONTRIBUTORS.md`.
Ownership is **by feature** (D-39, on `main` since PR #3).

| Path | Owner |
|---|---|
| `lib/main.dart`, `lib/app/`, `lib/core/`, `lib/shared/widgets/` | Lior: shared infrastructure, Home and navigation |
| `lib/features/home/` | Lior |
| `lib/features/auth/` (P-F01) | Lior. Sprint 01: sign-up, sign-in, session restore, sign-out on the local backend (LIO-8) |
| `lib/features/community/` (gates, read-only) | Lior: shared infrastructure and seed data |
| `lib/features/ai_draft/` (P-F06) | Lior. Sprint 01: local engine, draft store and screens (LIO-9); remote-engine port, sanitiser and `FallbackDraftService` (LIO-19). No remote engine is wired yet (D-50) |
| `lib/features/permissions/` (P-F02) | Daniel (P-F02 and P-F04 to Daniel, P-F03 and P-F05 to Avishag; D-57, Q-18 resolved 15 Dec 2026). Contract in architecture §3.5; local backend in PR #20. Lior builds no P-F02 code |
| `lib/features/gate_access/` (P-F04, not created yet) and the folders of P-F03 and P-F05 | P-F04: Daniel; P-F03 and P-F05: Avishag (D-57). Lior's agents do not implement these on their behalf |
| `lib/features/<feature>/data/supabase/` | The feature's owner (Lior for P-F01/P-F06; Daniel for P-F02/P-F04; Avishag for P-F03/P-F05; D-39, D-57) |
| `supabase/` at the repo root (D-34 is Confirmed, 15 Dec 2026; the folder is created at shared project setup) | **Lior** creates the folder and its README (how to apply migrations) as part of the shared Supabase project setup, which is also Lior's: creating the Free-tier project, its settings, and handing out the URL and publishable key (`SUPABASE_PUBLISHABLE_KEY`, D-60). **Each feature owner** adds and owns the migrations, RLS policies and database functions for their feature's tables (authorship per D-57; the write rules themselves are open in #23), coordinated with Lior on shared infrastructure and the shared schema (Lior's). Invitation-token storage, database write permissions and the shared interfaces are still open in GitHub issue #23 |
| `config/.gitignore` | Lior. It keeps `config/local.json` (your local `--dart-define-from-file` values) out of Git (§4.1a) |
| `docs/architecture/`, `.github/workflows/` | Lior: shared infrastructure, cross-feature contracts, CI |
| `test/` | Same owner as the `lib/` file it tests |

Changing a file you do not own is fine **when it is coordinated**. Say so in the PR, tag the
owner, and keep the change small (AGENTS.md §2). Never rewrite or merge someone else's PR.

---

## 3. How the feature owner adds a screen and a route

Example: the Activity screen (S-06) replaces its placeholder. It assumes P-F02 has provided a
`PermissionRepository` (architecture §3.5) and wired it into the app as in §4.1, so that
`context.read<PermissionRepository>()` finds it.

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
ask for the interface change first (§4.3). If it needs a repository that is not wired yet, wire it
first (§4.1).

---

## 4. How the feature owner wires in a repository and plugs in a backend

Under D-39, each feature owner writes their feature's repositories and backend implementations:
Lior for P-F01 and P-F06, Daniel for P-F02 and P-F04, and Avishag for P-F03 and P-F05 (D-57). Each owner is responsible for their feature's database migrations, coordinated with Lior on shared infrastructure and schema.
The steps are the same for everyone.

### 4.1 Wire a new repository into the app

Use this when your feature adds a new interface, for example `PermissionRepository` for P-F02 in
Sprint 01, backed by a local implementation. Steps 3–5 edit `lib/app/`, which is Lior's shared
infrastructure: **coordinate them with Lior.** Keep the edits small, put them in the same PR as
your repository, say so in the PR description, and tag Lior (AGENTS.md §2).

1. **Interface and local implementation.** Put the interface in
   `lib/features/<feature>/domain/<name>_repository.dart` (pure Dart, `abstract interface class`).
   Put the Sprint 01 implementation in `lib/features/<feature>/data/local/local_<name>_repository.dart`.
   It is demo-only, in memory (or `shared_preferences`), takes an injected `Clock`, and uses
   `LocalSeed.demo` for the demo community and gates (architecture §6).
2. **Fake for tests.** Add `test/helpers/fake_<name>_repository.dart` (next to
   `fake_auth_repository.dart`), a small class that `implements` the interface.
3. **Field in `AppDependencies`** (`lib/app/dependencies.dart`). Type it with the **interface**, and
   make it **optional and nullable** for P-F02–P-F05:

   ```text
   AppDependencies({required this.config, required this.authRepository, …, this.permissionRepository});
   /// Guest permissions (P-F02). Null in compositions without P-F02 (AC-13.23).
   final PermissionRepository? permissionRepository;
   ```

   It is nullable so that the P-F06 composition **without** P-F02 (AC-13.23, architecture §5) and
   every existing test that builds `AppDependencies(...)` keep compiling unchanged.
4. **One line per backend `case`** in `AppDependencies.create(...)`. Add your repository to the
   `AppDependencies(...)` call in **every** `case`:

   ```text
   case BackendKind.local:
     …
     return AppDependencies(
       …                                                   // auth, gates, AI draft, drafts, session: unchanged
       permissionRepository: LocalPermissionRepository(seed: LocalSeed.demo, clock: clock),
     );
   ```

   Each `case` builds the **whole** app for one backend: auth, gates, AI draft, drafts, the
   session, and every feature's repository, not only yours. When `case BackendKind.supabase:` is
   added later (§4.1a), it must construct all of them too. Drafts stay local in every backend
   (architecture §8). Every other local repository is demo-only, so it must not appear in a
   non-demo `case`; agree any gap with Lior.
5. **Provider in `PortaApp`** (`lib/app/app.dart`). Register the field in the `MultiProvider`,
   with the **interface** as the type parameter, and only when it is set:

   ```text
   providers: [
     …,
     if (widget.dependencies.permissionRepository case final permissions?)
       Provider<PermissionRepository>.value(value: permissions),
   ],
   ```

   Screens and controllers then use `context.read<PermissionRepository>()` (§3). If the
   repository holds resources (streams, timers), close them in `AppDependencies.dispose()`.
6. **Tests.** Widget tests pass the fake: `AppDependencies(…, permissionRepository:
   FakePermissionRepository())`. Keep the AC-13.23 test green: it builds `AppDependencies`
   **without** `permissionRepository`, and the P-F06 screens must still work. Add a test that
   `AppDependencies.create(flavor: BuildFlavor.development)` sets your field.
7. Run the checks (§6), then open the PR (§5).

### 4.1a Plug in a `data/supabase/` implementation (after D-34)

D-34 (Supabase Free, no payment method, no paid fallback) is Confirmed (15 Dec 2026, Q-09
resolved). Until the shared project setup and the Sprint 2 decisions in GitHub issue #23
(invitation-token storage, database write permissions, shared interfaces) are settled, the `local`
backend is the only one, and nothing provider-specific is added.

1. **Dependency**: add `supabase_flutter` (free; approved in D-60) to `pubspec.yaml` in its own PR, with
   the version checked on pub.dev. Run `flutter pub deps` and check the transitive tree before you
   change `guardrails_test.dart` in the same PR (P-F06 AC-13.15(c): `http` is allowed only as
   `dependency: transitive`; a direct `http` or `dio` stays forbidden). Free tier only, no billing
   account (D-38).
2. **Config**: add `supabase` to `BackendKind` in `lib/core/config/app_config.dart`, and read
   `PORTA_BACKEND`, `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` from `--dart-define` in
   `AppConfig.fromEnvironment(flavor)` (D-60; the publishable key replaces the legacy
   `SUPABASE_ANON_KEY`). **Never commit the values.** Keep them in
   `config/local.json` and run with `--dart-define-from-file=config/local.json`. That file is
   ignored by `config/.gitignore`; check with `git check-ignore config/local.json`, which must
   print the path. **No privileged key (service-role or secret key) ever goes into the app.** Lior
   hands out the URL and publishable key of the shared project (§2). Rules per build (D-60,
   P-F01 AC-14.17): **production** uses Supabase only and refuses `PORTA_BACKEND=local` and a
   missing or malformed configuration (no silent fallback); **demo** uses the local backend only;
   **development** uses the local backend unless `PORTA_BACKEND=supabase` is given. The debug
   sign-in bypass is for debug builds with the local backend only.
3. **Implementation**: `lib/features/<feature>/data/supabase/supabase_<name>_repository.dart`
   `implements` the interface from `domain/` exactly. Follow the mapping table in architecture §8.
   Catch every SDK exception at the boundary and throw the feature's `AppFailure` subclass
   (architecture §4). Keep the Postgres row ↔ entity mapping in one `…_mapper.dart`.
4. **Server side**: SQL migrations, RLS policies and database functions go in `supabase/` at the
   repo root. Lior creates that folder and its README (how to apply migrations) with the shared
   project setup (§2). Each feature owner adds the files for their own tables. Every rule in
   architecture §7 is enforced there.
5. **Wire it**: add `case BackendKind.supabase:` to `lib/app/dependencies.dart`, coordinated with
   Lior. It constructs **every** dependency (§4.1 step 4), with `isDemoMode: false`. No screen and
   no controller changes. If you find you need one, the contract is wrong: see §4.3.
6. **Tests**: unit-test the mapper and the exception mapping with a fake or mocked client. CI must
   never call a real Supabase project. Test RLS and functions separately (e.g. SQL tests run
   against a local `supabase start` instance, which is free).

### 4.2 F06 → F02 hand-off (for Daniel and Avishag)

**What is deferred.** P-F06 lets a resident create, edit, save, list and delete permission **drafts**
on the device. It never creates a permission, and it works with **no P-F02 code or providers at
all** (D-48, AC-13.23). **Turning a draft into a real permission is deferred to P-F02 integration,
owned by the P-F02 owner, Daniel (D-57).** The screen after saving (S-05) belongs to P-F03,
which is Avishag's, and which screen follows Save is a separate open question (GitHub issue #23, screen after Save). That work covers:

- the S-03 save path: the form pre-filled from a draft, the resident's confirmation, server
  validation, and idempotent create;
- setting `createdVia` to `AI_DRAFT` on the created permission (E-04) when the draft's `source` is
  GEMINI or LOCAL_ENGINE. For a MANUAL-source draft, create the permission as a form-created one
  (`form` in §3.5; the PRDs disagree on the stored name, `MANUAL` vs `FORM`, so the P-F02 owners
  settle it);
- S-05 after saving;
- AC-13.7 in P-F06 §9.2.

**Stable types you will consume** (architecture §3.4, contracts revision 3). They will not change
without a PR that tags you (§4.3):

| Type | Where | What you use it for |
|---|---|---|
| `PermissionDraft` | `lib/features/ai_draft/domain/permission_draft.dart` | The saved draft: `id`, `ownerUserId`, `source` (GEMINI / LOCAL_ENGINE / MANUAL), `draft`, `createdAt`, `updatedAt`, `schemaVersion` |
| `Draft`, `DraftFlag`, `DraftField`, `DraftPermissionType` | `lib/features/ai_draft/domain/draft.dart` | The fields to pre-fill. Every `null` field is "please choose"; every `DraftFlag` tells you why |
| `DraftRepository` | `lib/features/ai_draft/domain/draft_repository.dart` | `get(id:, ownerUserId:)` to load a draft; `delete(...)` after the permission is created |
| `PermissionLimits` | `lib/core/rules/permission_limits.dart` | The same FR-06/FR-07 numbers the sanitiser uses |
| `Gate`, `GateRepository` | `lib/features/community/domain/` | Map `Draft.gateName` to a gate id |

**Implemented in PR #20 (P-F02 §8.3).** The hook is `DraftConversionLauncher`
(`lib/app/draft_conversion.dart`), an optional field of `AppDependencies`. P-F06's draft editor
shows "Create permission" only when it is set and the draft is complete. S-03 opens at
`/permissions/new?draftId=…`, the draft ID is the request key, `createdVia` is `aiDraft` for
GEMINI / LOCAL_ENGINE and `form` for MANUAL, and the draft is deleted after the create. The
original suggestion is kept below for reference.

Suggested flow (your design, not binding):

1. Open S-03 with the route parameter `draftId`.
2. Read the draft with `DraftRepository.get(id: draftId, ownerUserId: …)`.
3. Pre-fill the form from `draft.draft`, and show each `DraftFlag` as an empty "please choose"
   field. Date-times in a draft are wall-clock values in the community time zone.
4. On Save, build your create input (§3.5 proposes `NewOneTimePermission(createdVia:
   PermissionCreatedVia.aiDraft, …)`) and create the permission through **your** repository. The
   server re-validates every field.
5. Delete the draft when the create has succeeded.

**Direction of dependencies:** `permissions/` may import `ai_draft/domain/`, but `ai_draft/` must
never import `permissions/`. F06 tests run in a composition without P-F02 (AC-13.23), so this is
checked.

### 4.2a Remote AI engine (later; Lior)

There is **no Gemini key, AI `dart-define`, Gemini endpoint or AI package** in the app, in any
build (D-50, AC-13.15). The demo uses the local rule-based engine only. Later, Lior connects Gemini
through a Firebase-backed path, with the key kept on the server side (Q-21). That path plugs in as a
`RemoteDraftEngine` passed to `FallbackDraftService` in the composition root, with no screen
changes (AC-13.26). Never add an AI key or endpoint yourself, and never attach billing (D-38).

### 4.3 Changing a contract

The interfaces in `domain/` are shared by screens, local implementations and backend
implementations, which may have different owners. To change one:

1. Open a PR that changes `docs/architecture/BACKEND_ARCHITECTURE.md` §3 **and** the `domain/` file
   together, and every implementation and fake in the same PR, so `main` keeps compiling.
2. Prefer **additive** changes: a new method, or a new optional named parameter.
3. Tag the owner of every feature that uses the interface (§2) for review. Lior coordinates
   cross-feature contracts.

---

## 5. Branches, commits and PRs

The full rules are in [`WORKFLOW.md`](WORKFLOW.md) §3 and `AGENTS.md` §4. In short:

- One branch per task from the latest `develop`: `feature|fix|integration|docs/<issue>-<desc>`, e.g.
  `feature/21-activity-screen` (hotfixes only: `hotfix/<issue>-<desc>` from `main`).
- Push with `git push -u origin <branch>`. Never push to `main` or `develop`, never force-push a shared branch.
- Commits: `feat:`, `fix:`, `docs:`, `test:`, `chore:`; small and focused; no secrets.
- Open the PR with `gh pr create --base develop`, copy the PR checklist from `WORKFLOW.md` §3, link
  the Issue, and write "Depends on #N" when the PR builds on another open PR.
- An agent-written PR starts with `Agent: <role> (…)`.
- Merging follows `AGENTS.md` §4 (D-72, D-73); agents never enable auto-merge, and nobody merges or approves another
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
flutter run --dart-define=PORTA_DEBUG_SIGNED_IN=true  # skip sign-in (debug builds only, kDebugMode)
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
- [ ] No key or token in the diff. No AI-related `dart-define`, Gemini endpoint or AI package in `lib/` or `pubspec.yaml` (AC-13.15).
- [ ] Work log and Code Concepts Index updated where relevant (AGENTS.md §8).
