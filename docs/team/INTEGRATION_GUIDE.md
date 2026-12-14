# Porta — Integration guide for contributors

| | |
|---|---|
| For | Daniel Benfusi (A), Avishag Yonatan (B), Lior Karayev (C) and the AI agents working for them |
| Status | **Proposed** with the architecture (D-51 to D-54; product decisions D-44 to D-50 are on `main`, merged with PR #5). Binding rules stay in `AGENTS.md`, `CONTRIBUTORS.md` and `WORKFLOW.md`. |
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
  in debug and profile builds only.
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
| `lib/main.dart`, `lib/app/`, `lib/core/`, `lib/shared/widgets/` | Lior (C): shared infrastructure, Home and navigation |
| `lib/features/home/` | Lior (C) |
| `lib/features/auth/` (P-F01) | Lior (C). Sprint 01: sign-up, sign-in, session restore, sign-out on the local backend (LIO-8) |
| `lib/features/community/` (gates, read-only) | Lior (C): shared infrastructure and seed data |
| `lib/features/ai_draft/` (P-F06) | Lior (C). Sprint 01: local engine, draft store and screens (LIO-9); remote-engine port, sanitiser and `FallbackDraftService` (LIO-19). No remote engine is wired yet (D-50) |
| `lib/features/permissions/` (P-F02) and the folders of P-F03–P-F05 | Daniel (A) and Avishag (B) together; who takes which is open (Q-18). The P-F02 `domain/` contract in architecture §3.5 is only a proposal; Lior builds no P-F02 code |
| `lib/features/<feature>/data/supabase/` | The feature's owner. The shared Supabase project setup (once D-34 is confirmed) is shared infrastructure (Lior) |
| `docs/architecture/`, `.github/workflows/` | Lior (C): shared infrastructure, cross-feature contracts, CI |
| `test/` | Same owner as the `lib/` file it tests |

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

## 4. How B (or any feature owner) plugs in a `data/supabase/` implementation

Under D-39, each feature owner writes their feature's backend implementation. For P-F02–P-F05 that
is Daniel and Avishag. The steps are the same for everyone.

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

### 4.2 F06 → F02 hand-off (for Daniel and Avishag)

**What is deferred.** P-F06 lets a resident create, edit, save, list and delete permission **drafts**
on the device. It never creates a permission, and it works with **no P-F02 code or providers at
all** (D-48, AC-13.23). **Turning a draft into a real permission is deferred to P-F02 integration,
owned by Daniel and Avishag together.** Who does which part is still open (Q-18), and it is not
assigned to either of them alone. That work covers:

- the S-03 save path: the form pre-filled from a draft, the resident's confirmation, server
  validation, and idempotent create;
- setting `createdVia` to `AI_DRAFT` on the created permission (E-04);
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
- [ ] No key or token in the diff. No AI-related `dart-define`, Gemini endpoint or AI package in `lib/` or `pubspec.yaml` (AC-13.15).
- [ ] Work log and Code Concepts Index updated where relevant (AGENTS.md §8).
