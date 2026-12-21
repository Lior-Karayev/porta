# Porta — Provider-independent backend architecture (Sprint 01)

| | |
|---|---|
| Status | **Confirmed** (architecture decisions D-51 to D-53 confirmed by Lior on 16 Dec 2026, with Sprint 02 environment configuration in D-60; D-54 is a superseded traceability note; product decisions D-44 to D-50 are Lior's, on `main` since PR #5). Contracts: revision 3.1 (14 Dec 2026; see §3) |
| Owner of this document | Lior Karayev, cross-component contracts (`CONTRIBUTORS.md`) |
| Written by | CTO agent (Paperclip, Lior Co.), task LIO-6 |
| Applies to | The Flutter app (`package:porta`) from Sprint 01 onward |
| Related | Master PRD §11 (E-01…E-13), `docs/features/P-F01-authentication.md` §11.2 and `docs/features/P-F06-ai-permission-creation.md` §11.2 (on `main`, PR #5), `AGENTS.md` §4, §6–§7, PR #7 (app skeleton), tasks LIO-8, LIO-9, LIO-19 |

**Why this exists.** Sprint 01 must run with **no network backend and no cost** (D-38): the
backend is **Supabase Free (D-34, Confirmed by Lior on 15 Dec 2026, Q-09 resolved; no payment
method and no paid fallback)**, but no Supabase project, key or package exists yet. The app
therefore talks to **interfaces**. Sprint 01 provides in-memory (`local`) implementations. Later, each feature's
owner (D-39) adds `data/supabase/` implementations of the same interfaces, and the only
file that changes is the composition root, `lib/app/dependencies.dart`. No screen changes.

> **For LIO-8 (auth), LIO-9 (AI draft and drafts) and LIO-19 (remote-engine port):** copy the code in [§3 Contracts](#3-contracts-copy-verbatim)
> verbatim into the file paths shown above each block. Names, parameters and return types are the
> contract. DartDoc may be extended, but not contradicted. If a contract must change, change this
> document in the same PR and say so in the PR description.

Contents:

1. [Layers and rules](#1-layers-and-rules)
2. [Folder layout](#2-folder-layout)
3. [Contracts (copy verbatim)](#3-contracts-copy-verbatim)
4. [Error-handling convention](#4-error-handling-convention)
5. [Composition root and `BackendKind`](#5-composition-root-and-backendkind)
6. [The `local` backend and seeded demo data](#6-the-local-backend-and-seeded-demo-data)
7. [What must move to the trusted backend](#7-what-must-move-to-the-trusted-backend)
8. [Mapping to Supabase (for feature owners)](#8-mapping-to-supabase-for-feature-owners)
9. [Deviations from the CEO baseline and from the feature PRDs](#9-deviations-from-the-ceo-baseline-and-from-the-feature-prds)

---

## 1. Layers and rules

Every feature folder (`lib/features/<feature>/`) has three layers:

| Layer | Contains | May import | Must never import |
|---|---|---|---|
| `domain/` | Entities, enums, value rules (pure functions), **abstract** repository and service interfaces, typed failures, pure composites such as `FallbackDraftService` | `dart:core`, `dart:async`, `dart:math`, `lib/core/errors/`, `lib/core/rules/`, `lib/core/ids/`, other features' `domain/` (but `ai_draft` never imports `permissions`) | `package:flutter`, any backend SDK (`supabase_flutter`, `firebase_*`, `http`…), `data/`, `presentation/` |
| `data/local/` | Sprint 01 in-memory implementations (`Local…`) | `domain/`, `lib/core/` (including the demo seed in `lib/core/local_seed/`), `dart:*`, small free packages (`shared_preferences`, `flutter_secure_storage`, `crypto`; §6) | `presentation/`, backend SDKs |
| `data/supabase/` | **Later, written by the feature's owner** (D-39, D-57: Lior for P-F01/P-F06; Daniel for P-F02/P-F04; Avishag for P-F03/P-F05). Supabase implementations (`Supabase…`) | `domain/`, `lib/core/`, `supabase_flutter` | `presentation/` |
| `presentation/` | Screens, widgets, `ChangeNotifier` controllers | `domain/`, `lib/core/`, `lib/shared/`, Flutter, `provider`, `go_router` | `data/` (any implementation) |

Rules, in one sentence each:

1. **Screens depend only on interfaces.** A screen or controller never names `Local…` or `Supabase…`.
2. **`domain/` is pure Dart.** It compiles without Flutter. No provider-specific or paid types appear in it.
3. **One composition root.** Only `lib/app/dependencies.dart` creates implementations, chosen by `AppConfig.backendKind`.
4. **Controllers own UI state.** A `ChangeNotifier` controller calls the interface, catches `AppFailure`, and exposes plain fields the screen renders.
5. **The client is never trusted.** Client-side checks exist for fast feedback only. The backend repeats every check (§7).

```mermaid
flowchart TB
  subgraph presentation["presentation/ (Flutter)"]
    S[Screens and widgets] --> C[ChangeNotifier controllers]
  end
  subgraph domain["domain/ (pure Dart)"]
    I[[AuthRepository · GateRepository · AiDraftService · RemoteDraftEngine · DraftRepository · PermissionRepository]]
    E[Entities · enums · validation rules · typed failures]
  end
  subgraph data["data/"]
    L["local/ (Sprint 01, in-memory)"]
    SB["supabase/ (later, by the feature owner)"]
  end
  ROOT["lib/app/dependencies.dart<br/>composition root, switch on BackendKind"]

  C --> I
  C --> E
  L -. implements .-> I
  SB -. implements .-> I
  L --> E
  SB --> E
  ROOT --> L
  ROOT --> SB
  RP[["RemoteDraftEngine port (wired to nothing in the demo; later the Edge Function ai-draft, D-50, D-75)"]] -. later .-> I
  ROOT -->|provides interfaces via provider| C
  SB -->|HTTPS| SUPA[(Supabase: Auth · Postgres + RLS · Edge Functions)]
```

Arrows point from the code that imports to the code it depends on. Nothing points into
`presentation/`, and `domain/` points at nothing outside itself and the pure parts of `lib/core/`
(`errors/`, `rules/`, `ids/`, `time/`, `config/build_flavor.dart`).

---

## 2. Folder layout

The layout follows the CEO baseline and the app skeleton (PR #7, branch `s01/app-skeleton`).
Files marked **new** are created by the task named in brackets. `community/` is an addition to
the baseline's feature list (see §9).

```text
lib/
  main.dart                                   # resolves BuildFlavor, restores the session, runApp(...)
  app/
    app.dart                                  # PortaApp: MultiProvider + MaterialApp.router; Demo Mode banner
    router.dart                               # go_router routes + redirectForSession
    main_shell.dart                           # bottom navigation shell
    dependencies.dart                         # composition root (§5)
  core/
    config/app_config.dart                    # AppConfig, BackendKind (PR #7); reads PORTA_DEMO
    config/build_flavor.dart                  # new · BuildFlavor (development / demo / production)   (LIO-8)
    errors/app_failure.dart                   # AppFailure (PR #7)
    time/clock.dart                           # new · Clock, SystemClock                             (LIO-8)
    ids/request_id.dart                       # new · newClientRequestId()                           (LIO-8)
    rules/permission_limits.dart              # new · FR-06/FR-07 limits, shared by F06 and F02      (LIO-9)
    local_seed/local_seed.dart                # new · demo community, gate and users (§6)            (LIO-8)
    l10n/ · theme/
  features/
    auth/                                     # P-F01 (LIO-8)
      domain/app_user.dart · auth_rules.dart · auth_failure.dart · auth_repository.dart
      data/local/local_auth_repository.dart   # demo-only: users with salted hashes, session restore, Demo Mode
      data/local/local_user_store.dart · local_session_store.dart
      presentation/session_controller.dart    # exists (PR #7); LIO-8 connects it to AuthRepository
      presentation/sign_in_screen.dart        # exists (PR #7) · sign_up_screen.dart · demo_mode_banner.dart (new)
    community/                                # shared read model (gates), LIO-8 with the seed
      domain/gate.dart · gate_repository.dart
      data/local/local_gate_repository.dart
    home/presentation/home_screen.dart        # exists (PR #7)
    ai_draft/                                 # P-F06 — never imports permissions/ (AC-13.23)
      domain/draft.dart · permission_draft.dart · draft_result.dart · ai_draft_service.dart
      domain/remote_draft_engine.dart · fallback_draft_service.dart · draft_sanitizer.dart    (LIO-19)
      domain/draft.dart … draft_repository.dart (copied verbatim by whichever of LIO-9/LIO-19 lands first)
      data/local/local_rule_based_draft_service.dart · local_draft_repository.dart            (LIO-9)
      presentation/                           # S-13 describe, S-13a drafts list, S-13b draft editor (LIO-9)
    permissions/                              # P-F02 — Daniel (contracts in §3.5; local backend in PR #20)
  shared/widgets/
test/                                         # mirrors lib/ (test/features/auth/domain/…, etc.)
```

---

## 3. Contracts (copy verbatim)

> **Revision 3 (14 Dec 2026): aligned with PR #5 (merged to `main` at `3129015`), P-F01 §11.2 and P-F06 §11.2,
> and Lior's decisions D-46 to D-50 there.** Names follow the Feature PRDs: `signUp` / `signIn` /
> `currentSession` / `sessionChanges`, `AuthSession`, `DraftResult` with a separate
> `notUnderstood`, `FallbackDraftService`, the `RemoteDraftEngine` port, and `DraftRepository.save`.
> **There is no Gemini key, AI `dart-define` or Gemini endpoint anywhere in `lib/`** (D-50,
> AC-13.15). The PRDs on `main` are the source. If they change, this section is updated in the
> same PR (integration guide §4.3). Revisions 1 and 2 are replaced.
>
> **Revision 3.1 (14 Dec 2026, PR #8 review):** one change only. `BuildFlavor.resolve` also takes
> `isDebugBuild`, so the debug sign-in bypass is limited to debug builds (`kDebugMode`), as in
> PR #7. Profile builds resolve to `demo` (§3.1, §5). The `DraftSanitizer` typedef (§3.4) is
> re-indented as `dart format` prints it, with no change in meaning. Every other block is
> unchanged from revision 3.

All code below is pure Dart and compiles with Dart 3.14. It was checked with `dart analyze`
together with the skeleton's real `AppFailure`; see the LIO-6 result comment. Only
`lib/core/errors/app_failure.dart` comes from the skeleton (PR #7):

```dart
// lib/core/errors/app_failure.dart (already in PR #7, shown for reference, do not change)
class AppFailure implements Exception {
  const AppFailure(this.code, {this.detail});
  final String code;
  final String? detail;
}
```

Who implements what. The **risk tier** is the minimum under D-42 (PR #4): shared contracts,
authentication and privacy boundaries are High.

| Contract | Sprint 01 implementation | Later | Task · tier |
|---|---|---|---|
| `BuildFlavor`, `Clock` | as written below | — | LIO-8 · High |
| `AuthRepository` | `LocalAuthRepository` (demo-only, `auth/data/local/`) | backend adapter (Supabase, D-34) | LIO-8 · High |
| `GateRepository` | `LocalGateRepository` (reads the demo seed) | backend adapter | LIO-8 · High (part of the auth/seed PR) |
| `AiDraftService` | `FallbackDraftService` (screens depend on it; LIO-19) over `LocalRuleBasedDraftService` (LIO-9) | + a `RemoteDraftEngine` | LIO-19 (composite, sanitiser) · LIO-9 (local engine) · High |
| `RemoteDraftEngine` | **port only, wired to nothing** in the demo; tested with a fake | Supabase Edge Function `ai-draft` calling Gemini (D-50, D-75, amending D-55; #113, #114) | LIO-19 (port, request builder, redaction) · High |
| `DraftRepository` | `LocalDraftRepository` (app-private storage, versioned) | stays local | LIO-9 · High |
| `PermissionRepository` | — (P-F02, Daniel, D-57; local backend in §3.5) | backend adapter | P-F02 owner |

### 3.1 Shared core

```dart
// lib/core/config/build_flavor.dart

/// What kind of build is running. It decides whether demo-only code may run.
///
/// It is resolved once at start-up from three facts: whether this is a debug
/// build (Flutter's `kDebugMode`), whether it is a release build
/// (`kReleaseMode`), and whether the explicit demo flag
/// `--dart-define=PORTA_DEMO=true` was given. A profile build is neither
/// debug nor release.
enum BuildFlavor {
  /// Debug build (`kDebugMode`) on a developer's machine. The only flavor
  /// in which the debug sign-in bypass may be used.
  development(allowsLocalBackend: true, allowsDebugSignInBypass: true),

  /// Profile build, or a release build made on purpose for a demo
  /// (`PORTA_DEMO=true`). Demo Mode is visible; the debug sign-in bypass is
  /// not available.
  demo(allowsLocalBackend: true, allowsDebugSignInBypass: false),

  /// Release build for real users. No demo-only code may run (AC-14.17).
  production(allowsLocalBackend: false, allowsDebugSignInBypass: false);

  const BuildFlavor({
    required this.allowsLocalBackend,
    required this.allowsDebugSignInBypass,
  });

  /// Whether the local (demo-only) repositories and Demo Mode may be used.
  final bool allowsLocalBackend;

  /// Whether the skeleton's debug-only sign-in bypass (PR #7) may be used.
  /// True in debug builds only; profile and release builds never allow it.
  final bool allowsDebugSignInBypass;

  /// Picks the flavor for this run. `main.dart` passes `kDebugMode`,
  /// `kReleaseMode` and `bool.fromEnvironment('PORTA_DEMO')`.
  static BuildFlavor resolve({
    required bool isDebugBuild,
    required bool isReleaseBuild,
    required bool demoFlag,
  }) {
    if (isDebugBuild) return BuildFlavor.development;
    if (!isReleaseBuild || demoFlag) return BuildFlavor.demo;
    return BuildFlavor.production;
  }
}
```

```dart
// lib/core/time/clock.dart

/// Tells the current time. Code that depends on time takes a [Clock], so
/// tests can control time (for example the 30-day session expiry).
abstract interface class Clock {
  /// The current instant.
  DateTime now();
}

/// The real clock, used by the app.
class SystemClock implements Clock {
  /// Creates the real clock.
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}
```

```dart
// lib/core/rules/permission_limits.dart

/// The FR-06 and FR-07 limits, in one place.
///
/// The P-F06 draft sanitiser and P-F02 validation both read these, so
/// neither depends on the other. The backend enforces them independently.
abstract final class PermissionLimits {
  /// Longest allowed guest name, in characters, after trimming.
  static const int guestNameMaxLength = 60;

  /// Smallest opening limit (one-time and recurring).
  static const int minOpenings = 1;

  /// Largest opening limit of a one-time permission (FR-06).
  static const int oneTimeMaxOpenings = 20;

  /// Default opening limit of a one-time permission (entry and exit).
  static const int oneTimeDefaultOpenings = 2;

  /// Longest one-time validity window (FR-06).
  static const Duration oneTimeMaxWindow = Duration(days: 7);

  /// Largest opening limit of a recurring permission (FR-07).
  static const int recurringMaxOpenings = 500;

  /// Default opening limit of a recurring permission (FR-07).
  static const int recurringDefaultOpenings = 20;

  /// Longest recurring date range, in days, both ends inclusive (FR-07).
  static const int recurringMaxDays = 365;
}
```

```dart
// lib/core/ids/request_id.dart
import 'dart:math';

final Random _random = Random.secure();

/// Returns a new random ID, such as `3f9c0a1b6d2e4f708192a3b4c5d6e7f8`
/// (32 hex characters, 128 bits). Used for local user and draft IDs and for
/// idempotent create requests. It is not a secret.
String newClientRequestId() {
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i++) {
    buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
```

### 3.2 Auth (P-F01, LIO-8)

```dart
// lib/features/auth/domain/app_user.dart

/// The role of a Porta user (Master PRD §4, E-02 `role`).
enum UserRole {
  /// A resident who creates permissions for guests.
  resident,

  /// A community administrator (minimal administration, D-31).
  admin,
}

/// Where a user is in joining their community (E-02 `membershipStatus`).
enum MembershipStatus {
  /// Signed up but has not entered a community code yet.
  none,

  /// Entered a code and waits for an administrator.
  pending,

  /// Approved: may use the app's resident features.
  approved,

  /// Rejected by an administrator; may try another code.
  rejected,

  /// Removed by the team's setup script.
  removed,
}

/// A Porta user as the app sees them (a subset of E-02).
///
/// Credentials are never part of this object (E-02 notes).
class AppUser {
  /// Creates a user. [communityId] is null until the user joins a community.
  const AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.membershipStatus,
    this.communityId,
  });

  /// Stable user ID issued by the backend (or the local demo store).
  final String id;

  /// The name shown in the app, for example "Noa Levi".
  final String fullName;

  /// The sign-in email address.
  final String email;

  /// Resident or administrator.
  final UserRole role;

  /// Membership state in [communityId].
  final MembershipStatus membershipStatus;

  /// The user's community, or null before they join one.
  final String? communityId;

  /// Whether this user may use resident features (FR-03).
  ///
  /// For showing the right screens only; a backend checks it again.
  bool get isApprovedResident =>
      role == UserRole.resident &&
      membershipStatus == MembershipStatus.approved;

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.id == id &&
      other.fullName == fullName &&
      other.email == email &&
      other.role == role &&
      other.membershipStatus == membershipStatus &&
      other.communityId == communityId;

  @override
  int get hashCode =>
      Object.hash(id, fullName, email, role, membershipStatus, communityId);

  @override
  String toString() => 'AppUser($id, ${role.name}, ${membershipStatus.name})';
}

/// A signed-in session: who is signed in, and when they last used the app
/// while signed in.
///
/// [user]'s role and status are always read from the user store (or the
/// backend), never from the saved session record (AC-14.14).
class AuthSession {
  /// Creates a session.
  const AuthSession({required this.user, required this.lastAuthenticatedAt});

  /// The signed-in user.
  final AppUser user;

  /// The last authenticated use; sessions idle for longer than
  /// `AuthRules.sessionMaxIdle` are expired (NFR-08).
  final DateTime lastAuthenticatedAt;

  /// Shortcut for `user.id`.
  String get userId => user.id;

  /// Shortcut for `user.role`.
  UserRole get role => user.role;

  /// Shortcut for `user.membershipStatus`.
  MembershipStatus get membershipStatus => user.membershipStatus;

  /// Shortcut for `user.communityId`.
  String? get communityId => user.communityId;
}
```

```dart
// lib/features/auth/domain/auth_rules.dart

/// The FR-01 / NFR-08 account rules. The sign-up form checks them for fast
/// feedback; the repository (and later the backend) checks them again.
abstract final class AuthRules {
  /// Shortest allowed password (FR-01).
  static const int minPasswordLength = 8;

  /// Longest allowed full name, in characters, after trimming.
  static const int fullNameMaxLength = 80;

  /// A session unused for longer than this is expired (NFR-08, AC-14.16).
  static const Duration sessionMaxIdle = Duration(days: 30);

  static final RegExp _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Whether [email] looks like an email address (`name@domain.tld`).
  /// A shape check only: it cannot tell whether the address exists.
  static bool isPlausibleEmail(String email) =>
      _emailShape.hasMatch(email.trim());

  /// Whether a session last used at [lastAuthenticatedAt] has expired at
  /// [now]: exactly 30 days still restores, 30 days and one second does not.
  static bool isSessionExpired({
    required DateTime lastAuthenticatedAt,
    required DateTime now,
  }) => now.difference(lastAuthenticatedAt) > sessionMaxIdle;
}
```

```dart
// lib/features/auth/domain/auth_failure.dart
import '../../../core/errors/app_failure.dart';

/// A sign-up field that can be invalid.
enum AuthInputField {
  /// Empty or longer than `AuthRules.fullNameMaxLength`.
  fullName,

  /// Not shaped like an email address.
  email,

  /// Shorter than `AuthRules.minPasswordLength` (a weak password).
  password,
}

/// An expected authentication failure.
///
/// `sealed` means these are the only kinds, so a `switch` over an
/// [AuthFailure] must handle every one of them.
sealed class AuthFailure extends AppFailure {
  /// Creates an authentication failure with a stable [code].
  const AuthFailure(super.code, {super.detail});
}

/// Sign-in: the email or password is wrong, or the account does not exist.
/// It never says which of the two was wrong.
final class InvalidCredentialsFailure extends AuthFailure {
  /// Creates the failure.
  const InvalidCredentialsFailure() : super('auth-invalid-credentials');
}

/// Sign-up: an account with this email already exists.
final class EmailAlreadyUsedFailure extends AuthFailure {
  /// Creates the failure.
  const EmailAlreadyUsedFailure() : super('auth-email-already-used');
}

/// Sign-up: one or more fields are invalid. A too-short password is reported
/// here with [AuthInputField.password] (a weak password).
final class InvalidInputFailure extends AuthFailure {
  /// Creates the failure for the invalid [fields] (never empty).
  const InvalidInputFailure(this.fields) : super('auth-invalid-input');

  /// Which fields are invalid.
  final Set<AuthInputField> fields;
}

/// The authentication service or the device storage cannot be used now.
final class AuthUnavailableFailure extends AuthFailure {
  /// Creates the failure; [detail] is for developers only.
  const AuthUnavailableFailure({super.detail}) : super('auth-unavailable');
}
```

```dart
// lib/features/auth/domain/auth_repository.dart
import 'app_user.dart';
import 'auth_failure.dart';

/// Registers users, signs them in and out, and restores their session.
///
/// Screens and business logic use only this interface, so a backend adapter
/// can replace `LocalAuthRepository` in the composition root without any
/// other change (AC-14.20).
abstract interface class AuthRepository {
  /// Creates an account and signs the new user in (FR-01).
  ///
  /// There is no role parameter: nobody can register as an administrator
  /// (D-49, AC-14.19). The local demo store creates a [UserRole.resident]
  /// with [MembershipStatus.approved] in the demo community (Demo Mode,
  /// D-49); a backend creates [MembershipStatus.none] until the user joins.
  ///
  /// Throws [InvalidInputFailure], [EmailAlreadyUsedFailure] or
  /// [AuthUnavailableFailure].
  Future<AuthSession> signUp({
    required String fullName,
    required String email,
    required String password,
  });

  /// Signs in and saves the session on this device (FR-01).
  ///
  /// Throws [InvalidCredentialsFailure] or [AuthUnavailableFailure].
  Future<AuthSession> signIn({required String email, required String password});

  /// Signs out and removes the saved session on this device (NFR-08).
  /// Never throws: the local session is always cleared.
  Future<void> signOut();

  /// Restores the session saved on this device, or returns `null`.
  ///
  /// This is "persistent sign-in": call it at app start. It returns `null`
  /// (fail closed, never throws) when there is no saved session, it cannot
  /// be read, its user no longer exists, or it has expired
  /// (`AuthRules.isSessionExpired`). Role and status come from the user
  /// store, not from the saved record (AC-14.14). A successful restore
  /// counts as authenticated use and moves `lastAuthenticatedAt` to now.
  Future<AuthSession?> currentSession();

  /// The session over time, `null` meaning signed out. Drives the route
  /// guard through `SessionController`.
  ///
  /// A new listener first receives the current value (after
  /// [currentSession] has run), then one event per change.
  Stream<AuthSession?> sessionChanges();
}
```

### 3.3 Community gates (shared, read-only)

P-F06 needs gate names and P-F02 needs gates, but neither may depend on the other. So gates live in
a small shared read model.

```dart
// lib/features/community/domain/gate.dart

/// A simulated community gate (a subset of E-03). Created by the setup
/// script (FR-04); the app only reads it.
class Gate {
  /// Creates a gate.
  const Gate({
    required this.id,
    required this.communityId,
    required this.name,
    required this.isActive,
  });

  /// Stable gate ID.
  final String id;

  /// The community the gate belongs to.
  final String communityId;

  /// Display name, 2–40 characters, unique in the community (FR-04).
  final String name;

  /// Only active gates can be chosen.
  final bool isActive;

  @override
  bool operator ==(Object other) =>
      other is Gate &&
      other.id == id &&
      other.communityId == communityId &&
      other.name == name &&
      other.isActive == isActive;

  @override
  int get hashCode => Object.hash(id, communityId, name, isActive);
}
```

```dart
// lib/features/community/domain/gate_repository.dart
import 'gate.dart';

/// Reads the gates of a community.
abstract interface class GateRepository {
  /// The active gates of [communityId], sorted by name. An unknown community
  /// gives an empty list. Throws an `AppFailure` with code
  /// `gates-unavailable` if the data cannot be read.
  Future<List<Gate>> listActiveGates({required String communityId});
}
```

### 3.4 AI draft and drafts (P-F06: LIO-9, LIO-19)

P-F06 is **independent of P-F02** (D-48, AC-13.23). It creates, edits, saves, lists and deletes
drafts on the device. It never calls `PermissionRepository` and never opens S-03.

```dart
// lib/features/ai_draft/domain/draft.dart

/// One-time or recurring, as far as the draft knows. P-F06's own enum, so it
/// does not depend on P-F02.
enum DraftPermissionType {
  /// Valid between two date-times (FR-06).
  oneTime,

  /// Valid on chosen weekdays and hours in a date range (FR-07).
  recurring,
}

/// A field of a draft that can be flagged "please choose".
enum DraftField {
  /// [Draft.type].
  type,

  /// [Draft.guestName].
  guestName,

  /// [Draft.gateName].
  gate,

  /// [Draft.validFrom].
  validFrom,

  /// [Draft.validUntil].
  validUntil,

  /// [Draft.startDate].
  startDate,

  /// [Draft.endDate].
  endDate,

  /// [Draft.daysOfWeek].
  daysOfWeek,

  /// [Draft.startTime].
  startTime,

  /// [Draft.endTime].
  endTime,

  /// [Draft.maxOpenings].
  maxOpenings,
}

/// Why a draft field is empty.
enum DraftFlagReason {
  /// The text did not say (the UI shows "please choose").
  undetermined,

  /// A value outside the FR-06/FR-07 limits was cleared.
  outOfRange,

  /// The end is not in the future at the reference instant (AC-13.16).
  endNotInFuture,

  /// The gate name matched no active gate, or more than one; it was cleared.
  gateNotMatched,
}

/// One flagged field: which one, and why it is empty.
class DraftFlag {
  /// Creates a flag for [field] with [reason].
  const DraftFlag(this.field, this.reason);

  /// The empty field.
  final DraftField field;

  /// Why it is empty.
  final DraftFlagReason reason;

  @override
  bool operator ==(Object other) =>
      other is DraftFlag && other.field == field && other.reason == reason;

  @override
  int get hashCode => Object.hash(field, reason);

  @override
  String toString() => 'DraftFlag(${field.name}, ${reason.name})';
}

/// A structured permission draft (Master PRD §11.4 output) with its flags.
///
/// Every field is nullable: `null` means "please choose". Date-times are
/// **wall-clock values in the community time zone** (`isUtc == false`).
class Draft {
  /// Creates a draft. Omitted fields are undetermined.
  const Draft({
    this.type,
    this.guestName,
    this.gateName,
    this.validFrom,
    this.validUntil,
    this.startDate,
    this.endDate,
    this.daysOfWeek = const [],
    this.startTime,
    this.endTime,
    this.maxOpenings,
    this.flags = const [],
  });

  /// One-time or recurring.
  final DraftPermissionType? type;

  /// The guest's name.
  final String? guestName;

  /// The gate's name, matching exactly one active gate of the community.
  final String? gateName;

  /// One-time: start (wall-clock, community time zone).
  final DateTime? validFrom;

  /// One-time: end (wall-clock, community time zone).
  final DateTime? validUntil;

  /// Recurring: first day, inclusive (only the date part is used).
  final DateTime? startDate;

  /// Recurring: last day, inclusive (only the date part is used).
  final DateTime? endDate;

  /// Recurring: weekdays, using [DateTime.monday] … [DateTime.sunday].
  final List<int> daysOfWeek;

  /// Recurring: daily start, as time since midnight.
  final Duration? startTime;

  /// Recurring: daily end, as time since midnight (exclusive).
  final Duration? endTime;

  /// Total openings allowed.
  final int? maxOpenings;

  /// Fields that still need the resident's choice.
  final List<DraftFlag> flags;

  /// Whether no field is flagged ("Incomplete: N fields to choose" otherwise,
  /// AC-13.22).
  bool get isComplete => flags.isEmpty;
}
```

```dart
// lib/features/ai_draft/domain/permission_draft.dart
import 'draft.dart';

/// Who produced a saved draft's content (stored as GEMINI / LOCAL_ENGINE /
/// MANUAL).
enum DraftSource {
  /// A remote Gemini engine (later, D-50).
  gemini,

  /// The offline rule-based engine.
  localEngine,

  /// Typed or edited by the resident only.
  manual,
}

/// A draft saved on this device (D-48). This is the type P-F02 consumes
/// later to pre-fill its creation form. A draft is never a permission.
///
/// Not stored, by design: the resident's original text, any raw AI answer,
/// any key.
class PermissionDraft {
  /// Creates a saved draft. New drafts use `newClientRequestId()` for [id]
  /// and [currentSchemaVersion].
  const PermissionDraft({
    required this.id,
    required this.ownerUserId,
    required this.source,
    required this.draft,
    required this.createdAt,
    required this.updatedAt,
    this.schemaVersion = currentSchemaVersion,
  });

  /// The storage format version written by this code. Records with another
  /// version are treated as unreadable (AC-13.24).
  static const int currentSchemaVersion = 1;

  /// Stable local ID.
  final String id;

  /// The user who saved it. Drafts are listed only for their owner (AC-13.21).
  final String ownerUserId;

  /// Who produced the content.
  final DraftSource source;

  /// The content and its flags.
  final Draft draft;

  /// When it was first saved.
  final DateTime createdAt;

  /// When it was last saved.
  final DateTime updatedAt;

  /// Storage format version.
  final int schemaVersion;
}
```

```dart
// lib/features/ai_draft/domain/draft_result.dart
import 'draft.dart';
import 'permission_draft.dart';

/// Which of the four result shapes a [DraftResult] is.
enum DraftResultKind {
  /// A draft was produced (some fields may be flagged).
  draft,

  /// The engine answered but understood nothing (AC-13.2). Not an
  /// availability problem.
  notUnderstood,

  /// The engine cannot help now (FR-42).
  unavailable,

  /// The input text itself is not acceptable.
  invalidInput,
}

/// Why an engine is unavailable. Each maps to a short banner reason.
enum AiUnavailableReason {
  /// No remote engine is configured (always the case in the 15 Dec demo).
  notConfigured,

  /// The resident has not acknowledged the data-use notice (AC-13.29).
  notAcknowledged,

  /// No answer within 8 seconds.
  timeout,

  /// The provider's free quota is used up (for example HTTP 429).
  quotaExhausted,

  /// The local per-resident daily draft count is reached.
  dailyLimitReached,

  /// The provider's free offer or API changed; AI is switched off.
  providerChanged,

  /// No network connection, or the engine could not be reached.
  network,

  /// The engine answered, but not with valid JSON of the expected shape.
  invalidOutput,

  /// Any other error.
  error,
}

/// Why the input text was rejected before any engine was asked.
enum DraftInputProblem {
  /// Empty or only spaces.
  empty,

  /// Longer than `AiDraftService.maxTextLength`.
  tooLong,
}

/// The result of asking for a draft.
class DraftResult {
  /// A draft from [source]. [fallbackReason] is set when the local engine
  /// drafted because the remote engine was not used or failed, so the
  /// banner can explain why (AC-13.2, AC-13.5).
  const DraftResult.draft(
    Draft this.draft, {
    required DraftSource this.source,
    this.fallbackReason,
  }) : kind = DraftResultKind.draft,
       unavailableReason = null,
       inputProblem = null;

  /// The engine understood nothing.
  const DraftResult.notUnderstood()
    : kind = DraftResultKind.notUnderstood,
      draft = null,
      source = null,
      fallbackReason = null,
      unavailableReason = null,
      inputProblem = null;

  /// The engine cannot help now.
  const DraftResult.unavailable(AiUnavailableReason this.unavailableReason)
    : kind = DraftResultKind.unavailable,
      draft = null,
      source = null,
      fallbackReason = null,
      inputProblem = null;

  /// The input is not acceptable.
  const DraftResult.invalidInput(DraftInputProblem this.inputProblem)
    : kind = DraftResultKind.invalidInput,
      draft = null,
      source = null,
      fallbackReason = null,
      unavailableReason = null;

  /// Which shape this is.
  final DraftResultKind kind;

  /// Set when [kind] is [DraftResultKind.draft].
  final Draft? draft;

  /// Set when [kind] is [DraftResultKind.draft].
  final DraftSource? source;

  /// Why the remote engine was not used, on a fallback draft.
  final AiUnavailableReason? fallbackReason;

  /// Set when [kind] is [DraftResultKind.unavailable].
  final AiUnavailableReason? unavailableReason;

  /// Set when [kind] is [DraftResultKind.invalidInput].
  final DraftInputProblem? inputProblem;
}
```

```dart
// lib/features/ai_draft/domain/ai_draft_service.dart
import 'draft_result.dart';

/// Turns a resident's free text into a draft (P-F06). Screens depend only on
/// this interface; the composition root provides `FallbackDraftService`.
abstract interface class AiDraftService {
  /// Longest accepted input, in characters (FR-35).
  static const int maxTextLength = 300;

  /// Overall time limit for one remote attempt, from the tap (FR-42).
  static const Duration remoteTimeout = Duration(seconds: 8);

  /// Reads [text] and returns a [DraftResult]. Never throws.
  ///
  /// - [text]: the resident's words, Hebrew or English (the language is
  ///   detected from the text). Untrusted data.
  /// - [referenceInstant]: "now" for this request. "Today 10–12" is judged
  ///   against this time, not the device clock (AC-13.16).
  /// - [timeZone]: the community's IANA time zone, e.g. `'Asia/Jerusalem'`.
  /// - [activeGateNames]: active gates of the resident's own community.
  Future<DraftResult> createDraft({
    required String text,
    required DateTime referenceInstant,
    required String timeZone,
    required List<String> activeGateNames,
  });
}
```

```dart
// lib/features/ai_draft/domain/remote_draft_engine.dart
import 'draft_result.dart';

/// The only data a remote engine may receive (AC-13.25).
///
/// It holds the redacted text, the reference instant and time zone, and the
/// active gate names of the resident's own community. It has no field for a
/// user ID, name, e-mail, community, join code, drafts or device ID, so
/// those cannot be sent. Build it with [RemoteDraftRequest.fromUserInput].
class RemoteDraftRequest {
  const RemoteDraftRequest._({
    required this.redactedText,
    required this.referenceInstant,
    required this.timeZone,
    required this.activeGateNames,
  });

  /// Builds a request and redacts the text with [redactPersonalData].
  factory RemoteDraftRequest.fromUserInput({
    required String text,
    required DateTime referenceInstant,
    required String timeZone,
    required List<String> activeGateNames,
  }) {
    return RemoteDraftRequest._(
      redactedText: redactPersonalData(text),
      referenceInstant: referenceInstant,
      timeZone: timeZone,
      activeGateNames: List.unmodifiable(activeGateNames),
    );
  }

  /// The resident's text with e-mails and phone-like numbers removed.
  final String redactedText;

  /// "Now" for this request.
  final DateTime referenceInstant;

  /// The community's IANA time zone.
  final String timeZone;

  /// Active gate names of the resident's own community.
  final List<String> activeGateNames;
}

final RegExp _emailLike = RegExp(r'[^\s@]+@[^\s@]+');
final RegExp _numberRun = RegExp(r'\+?\d[\d \-()]*\d');

/// Replaces e-mail addresses and runs of 7 or more digits (phone numbers,
/// IDs; spaces, hyphens and brackets may separate the digits) with
/// `[removed]`. Dates such as `31.03.2027` and times such as `07:00-10:00`
/// are kept.
String redactPersonalData(String text) {
  final withoutEmails = text.replaceAll(_emailLike, '[removed]');
  return withoutEmails.replaceAllMapped(_numberRun, (match) {
    final digitCount = match[0]!.replaceAll(RegExp(r'\D'), '').length;
    return digitCount >= 7 ? '[removed]' : match[0]!;
  });
}

/// The port a remote draft engine implements (D-50). **Wired to nothing in
/// the 15 Dec demo** and tested with a fake. The first real implementation is
/// the Firebase-backed Gemini path that Lior sets up later (Q-21); the key
/// stays on the server side.
abstract interface class RemoteDraftEngine {
  /// Asks the engine once. Returns a draft (with source
  /// `DraftSource.gemini`), not-understood, or unavailable with a reason.
  /// Never throws. The caller enforces the 8-second limit and sanitises the
  /// draft.
  Future<DraftResult> requestDraft(RemoteDraftRequest request);
}

/// Decides whether the remote engine may be asked right now (data-use
/// acknowledgement, AC-13.29; local daily count). Not used in the demo.
abstract interface class RemoteDraftPolicy {
  /// The reason not to call the remote engine, or `null` if it may be called.
  Future<AiUnavailableReason?> reasonToSkipRemote();
}
```

```dart
// lib/features/ai_draft/domain/fallback_draft_service.dart
import 'ai_draft_service.dart';
import 'draft.dart';
import 'draft_result.dart';
import 'remote_draft_engine.dart';

/// The draft sanitiser's shape (LIO-19 writes the function). It clears and
/// flags values outside `PermissionLimits`, ends not in the future at
/// [referenceInstant], and gate names that match no single entry of
/// [activeGateNames] (Master PRD §11.4, AC-13.13, AC-13.27).
typedef DraftSanitizer = Draft Function(
  Draft draft, {
  required List<String> activeGateNames,
  required DateTime referenceInstant,
  required String timeZone,
});

/// The [AiDraftService] that screens use. It applies the fallback chain of
/// P-F06 §8.2: remote engine (if configured and allowed) → local engine.
///
/// - Empty or too-long text → `invalidInput`, no engine is asked.
/// - The remote engine is asked **once**, limited to
///   [AiDraftService.remoteTimeout]; a late answer is ignored.
/// - A remote draft is sanitised and returned. A remote not-understood is
///   returned as is.
/// - Otherwise the local engine drafts, its draft is sanitised, and the
///   result carries the reason in `fallbackReason`.
/// - In the 15 Dec demo there is no remote engine, so the reason is
///   [AiUnavailableReason.notConfigured] and no network call is made
///   (AC-13.28).
class FallbackDraftService implements AiDraftService {
  /// Creates the service. Pass no `remote` engine for the demo build.
  FallbackDraftService({
    required AiDraftService local,
    required DraftSanitizer sanitize,
    RemoteDraftEngine? remote,
    RemoteDraftPolicy? remotePolicy,
  }) : _local = local,
       _sanitize = sanitize,
       _remote = remote,
       _remotePolicy = remotePolicy;

  final AiDraftService _local;
  final DraftSanitizer _sanitize;
  final RemoteDraftEngine? _remote;
  final RemoteDraftPolicy? _remotePolicy;

  @override
  Future<DraftResult> createDraft({
    required String text,
    required DateTime referenceInstant,
    required String timeZone,
    required List<String> activeGateNames,
  }) async {
    if (text.trim().isEmpty) {
      return const DraftResult.invalidInput(DraftInputProblem.empty);
    }
    if (text.length > AiDraftService.maxTextLength) {
      return const DraftResult.invalidInput(DraftInputProblem.tooLong);
    }

    Draft clean(Draft draft) => _sanitize(
      draft,
      activeGateNames: activeGateNames,
      referenceInstant: referenceInstant,
      timeZone: timeZone,
    );

    // 1. Remote engine, if there is one and it may be used.
    var fallbackReason = await _reasonToSkipRemote();
    final remote = _remote;
    if (fallbackReason == null && remote != null) {
      final remoteResult = await _askRemoteOnce(
        remote,
        RemoteDraftRequest.fromUserInput(
          text: text,
          referenceInstant: referenceInstant,
          timeZone: timeZone,
          activeGateNames: activeGateNames,
        ),
      );
      switch (remoteResult.kind) {
        case DraftResultKind.draft:
          return DraftResult.draft(
            clean(remoteResult.draft!),
            source: remoteResult.source!,
          );
        case DraftResultKind.notUnderstood:
          return remoteResult;
        case DraftResultKind.unavailable:
        case DraftResultKind.invalidInput:
          fallbackReason =
              remoteResult.unavailableReason ?? AiUnavailableReason.error;
      }
    }

    // 2. Local engine.
    DraftResult localResult;
    try {
      localResult = await _local.createDraft(
        text: text,
        referenceInstant: referenceInstant,
        timeZone: timeZone,
        activeGateNames: activeGateNames,
      );
    } catch (_) {
      // Engines must not throw; this keeps the manual path open (FR-42).
      localResult = const DraftResult.unavailable(AiUnavailableReason.error);
    }
    if (localResult.kind != DraftResultKind.draft) return localResult;
    return DraftResult.draft(
      clean(localResult.draft!),
      source: localResult.source!,
      fallbackReason: fallbackReason,
    );
  }

  Future<AiUnavailableReason?> _reasonToSkipRemote() async {
    if (_remote == null) return AiUnavailableReason.notConfigured;
    final policy = _remotePolicy;
    if (policy == null) return null;
    try {
      return await policy.reasonToSkipRemote();
    } catch (_) {
      return AiUnavailableReason.error;
    }
  }

  Future<DraftResult> _askRemoteOnce(
    RemoteDraftEngine remote,
    RemoteDraftRequest request,
  ) async {
    try {
      return await remote
          .requestDraft(request)
          .timeout(
            AiDraftService.remoteTimeout,
            onTimeout: () =>
                const DraftResult.unavailable(AiUnavailableReason.timeout),
          );
    } catch (_) {
      return const DraftResult.unavailable(AiUnavailableReason.error);
    }
  }
}
```

```dart
// lib/features/ai_draft/domain/draft_repository.dart
import '../../../core/errors/app_failure.dart';
import 'permission_draft.dart';

/// The drafts of one user, as read from storage.
class DraftList {
  /// Creates a list result.
  const DraftList({required this.drafts, required this.someUnreadable});

  /// The readable drafts, most recently updated first.
  final List<PermissionDraft> drafts;

  /// Whether some stored data could not be read (corrupt or unknown
  /// version). The screen shows "Some drafts couldn't be read" (AC-13.24).
  final bool someUnreadable;
}

/// The device storage could not be written.
final class DraftStorageFailure extends AppFailure {
  /// Creates the failure; [detail] is for developers only.
  const DraftStorageFailure({super.detail}) : super('draft-storage');
}

/// Saves permission drafts on this device (D-48). Sprint 01 implementation:
/// `LocalDraftRepository` (app-private storage, no network). Drafts stay on
/// the device after sign-out and are listed only for their owner.
abstract interface class DraftRepository {
  /// The drafts of [ownerUserId], most recently updated first. Never throws:
  /// unreadable data gives an empty or partial list with
  /// [DraftList.someUnreadable] set (fail closed).
  Future<DraftList> list({required String ownerUserId});

  /// The draft with [id] if it belongs to [ownerUserId]; otherwise, or if
  /// it cannot be read, `null`. Never throws.
  Future<PermissionDraft?> get({
    required String id,
    required String ownerUserId,
  });

  /// Inserts [draft], or updates the stored draft with the same id and
  /// owner (no duplicate, AC-13.18). Returns what was stored: `updatedAt` is
  /// set to now and `createdAt` is kept from the first save.
  ///
  /// Throws [DraftStorageFailure].
  Future<PermissionDraft> save(PermissionDraft draft);

  /// Deletes the draft with [id] of [ownerUserId]. A missing draft is not an
  /// error. Throws [DraftStorageFailure].
  Future<void> delete({required String id, required String ownerUserId});
}
```

**Draft sanitiser (LIO-19).** It is a top-level function matching `DraftSanitizer`, in
`ai_draft/domain/draft_sanitizer.dart`, and it runs on every draft, whichever engine produced
it. It adds `DraftFlag`s (`outOfRange`, `endNotInFuture`, `gateNotMatched`) for every value it
clears. Limits come from `PermissionLimits`, never from the model.

**Remote engine (LIO-19, later Lior).** LIO-19 delivers the port, the request builder, the
sanitiser and `FallbackDraftService`, and their tests with a fake engine: the 429, 5xx, network, invalid JSON, more than 8 s and late-answer cases
(AC-13.25, AC-13.26). No Gemini package, endpoint, key or AI `dart-define` exists in `lib/` or
`pubspec.yaml` (AC-13.15). The real implementation calls the Supabase Edge Function `ai-draft` later
(D-50, D-75; #113, #114). *(The DartDoc of `RemoteDraftEngine` above, copied from `lib/`, still names
the Firebase-backed path of D-55; it is updated in the code by #114.)*

### 3.5 Permissions (P-F02, Daniel)

**Status.** Implemented for the local backend in PR #20 (branch `feat/p-f02-local-slice`), under
Lior's implementation approval on PR #17 (15 Dec 2026). The P-F02 decisions it relies on are
still `Proposed` (D-56; PD-F02-n in `docs/features/P-F02-permission-management.md`). This section
replaces the earlier proposal: every change is **additive** for other features (P-F06 and P-F01
never used the old proposal), but the P-F02 return types were widened from `Permission` to
`PermissionView` (P-F02 §11.2, PD-F02-10, PD-F02-19).

**Files.** The code below is copied from the files named above each block; the entities
(`Permission`, `NewOneTimePermission`, `NewRecurringPermission`, `RecurringSchedule`) and the
validation enums are in `lib/features/permissions/domain/` and are not repeated here. Pure rule
functions: `derivePermissionStatus`, `nextWindow` (`permission_status.dart`),
`validateNewOneTimePermission`, `validateNewRecurringPermission` (`permission_validation.dart`),
`localToInstant`, `wallClockAt`, `displayInstantFor` (`local_time.dart`).

**Rules a backend adapter must keep** (P-F02 §8.1):

- The owner and community come from the session, never from the input (FD-02.01).
- One-time times arrive as instants; recurring dates and times stay local to the community time
  zone and are evaluated on its wall clock (FD-02.06, FD-02.07).
- Idempotent create on (resident, `clientRequestId`): same input → the first result; different
  input → `permission-request-reused` (FD-02.16). A draft's ID is used as the key when a draft is
  converted (§8.3).
- `usedOpenings` and `storedStatus` are written only by trusted server code (FD-02.11).
- Every read and write returns a `PermissionView` computed with the **server's** clock
  (FD-02.17); in the local backend the injected `Clock` stands in for it.

```dart
// lib/features/permissions/domain/permission_repository.dart

import 'permission.dart';
import 'permission_view.dart';

/// Creates, reads and changes the signed-in resident's permissions (P-F02,
/// architecture §3.5 extended additively, PD-F02-10).
///
/// Callers never pass a resident or community ID: the implementation takes
/// them from the session (FD-02.01). Every method throws a
/// `PermissionFailure` subtype when it fails:
///
/// - `PermissionNotAllowedFailure`: the caller is not a signed-in approved
///   resident (every method);
/// - `PermissionNotFoundFailure`: the ID is unknown or belongs to someone
///   else;
/// - `PermissionUnavailableFailure`: storage or network failed; nothing
///   changed.
abstract interface class PermissionRepository {
  /// Creates a one-time permission from [input] (FR-06).
  ///
  /// [clientRequestId] makes the call idempotent (FD-02.16): the same ID
  /// with the same input returns the first result and creates nothing new.
  /// The same ID with different input throws
  /// `PermissionRequestReusedFailure`. Invalid input throws
  /// `PermissionValidationFailure`.
  Future<PermissionView> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  });

  /// Creates a recurring permission from [input] (FR-07). The dates and
  /// times stay local to the community time zone (FD-02.07). Idempotency
  /// and failures are the same as for [createOneTimePermission].
  Future<PermissionView> createRecurringPermission({
    required NewRecurringPermission input,
    required String clientRequestId,
  });

  /// The caller's own permissions, newest first (FD-02.12).
  Future<List<PermissionView>> listMyPermissions();

  /// One of the caller's permissions.
  Future<PermissionView> getPermission(String permissionId);

  /// Suspends an active or scheduled permission (FR-10). Suspending a
  /// suspended permission succeeds and changes nothing. Any other status
  /// throws `PermissionInvalidTransitionFailure`.
  Future<PermissionView> suspendPermission(String permissionId);

  /// Resumes a suspended permission (FR-10); the status is derived again and
  /// the window and counter are unchanged. Resuming a permission whose
  /// stored status is already active succeeds and changes nothing. A
  /// cancelled permission throws `PermissionInvalidTransitionFailure`.
  Future<PermissionView> resumePermission(String permissionId);

  /// Cancels a permission for good, from any status (FR-11). Cancelling a
  /// cancelled permission succeeds and changes nothing.
  Future<PermissionView> cancelPermission(String permissionId);

  /// Turns the entry notification of one permission on or off (FR-29,
  /// PD-F02-18). It is a preference: the window, the limit and the status do
  /// not change (FD-02.13). Setting the value it already has succeeds and
  /// changes nothing. A cancelled permission throws
  /// `PermissionInvalidTransitionFailure`.
  Future<PermissionView> setNotifyOnEntry(String permissionId, bool notify);
}
```

```dart
// lib/features/permissions/domain/permission_view.dart

import 'package:timezone/timezone.dart' as tz;

import 'permission.dart';
import 'permission_status.dart';

/// A permission together with the values a screen shows about it
/// (FD-02.17, PD-F02-19).
///
/// Every read and write of `PermissionRepository` returns this type. The
/// derived values are computed by whoever owns the clock: the local
/// repository now, the server later. Screens never compute a status
/// themselves, so the device clock cannot change what they show (NFR-12).
class PermissionView {
  /// Creates a view.
  const PermissionView({
    required this.permission,
    required this.status,
    required this.remainingOpenings,
    required this.serverTime,
    this.nextWindowStart,
    this.nextWindowEnd,
  });

  /// Builds the view of [permission] at the instant [now]. [location] is
  /// the community time zone; it is required for recurring permissions,
  /// which are evaluated on the community's wall clock (FD-02.07).
  factory PermissionView.at(
    Permission permission,
    DateTime now, {
    tz.Location? location,
  }) {
    final status = derivePermissionStatus(permission, now, location: location);
    final window = nextWindow(permission, status, now: now, location: location);
    return PermissionView(
      permission: permission,
      status: status,
      remainingOpenings: permission.remainingOpenings,
      serverTime: now,
      nextWindowStart: window?.start,
      nextWindowEnd: window?.end,
    );
  }

  /// The stored permission.
  final Permission permission;

  /// The derived status (FR-13).
  final PermissionStatus status;

  /// Openings still available (FR-08).
  final int remainingOpenings;

  /// Start of the next (or current) window, or null if there is none.
  final DateTime? nextWindowStart;

  /// End of the next (or current) window, or null if there is none.
  final DateTime? nextWindowEnd;

  /// The instant at which [status] was computed.
  final DateTime serverTime;

  /// Shortcut for `permission.id`.
  String get id => permission.id;
}
```

```dart
// lib/features/permissions/domain/permission_failure.dart

import '../../../core/errors/app_failure.dart';
import 'permission_validation.dart';

/// An expected failure from `PermissionRepository` (architecture §4).
///
/// The class is `sealed`, so a `switch` over a failure must handle every
/// case. Screens turn [code] into a localised message; tests assert on the
/// type or the code, never on text.
sealed class PermissionFailure extends AppFailure {
  /// Creates a permission failure with a stable [code].
  const PermissionFailure(super.code, {super.detail});
}

/// The input was rejected. [errors] lists each invalid field.
final class PermissionValidationFailure extends PermissionFailure {
  /// Creates the failure with the field [errors] (never empty).
  const PermissionValidationFailure(this.errors) : super('permission-invalid');

  /// What is wrong, field by field.
  final List<PermissionFieldError> errors;
}

/// The caller is not a signed-in approved resident (FD-02.01, PD-F02-8).
final class PermissionNotAllowedFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionNotAllowedFailure() : super('permission-not-allowed');
}

/// No permission with this ID belongs to the caller. Another resident's
/// permission gives exactly this failure too, so its existence is not
/// revealed (FD-02.01).
final class PermissionNotFoundFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionNotFoundFailure() : super('permission-not-found');
}

/// The action is not allowed from the permission's current status, for
/// example resuming a cancelled permission (FD-02.10). Nothing changed.
final class PermissionInvalidTransitionFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionInvalidTransitionFailure()
    : super('permission-invalid-transition');
}

/// The request ID was already used for a create with **different** input
/// (FD-02.16). Nothing changed.
final class PermissionRequestReusedFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionRequestReusedFailure() : super('permission-request-reused');
}

/// The permissions cannot be read or written right now. Nothing was saved
/// (NFR-14).
final class PermissionUnavailableFailure extends PermissionFailure {
  /// Creates the failure; [detail] is for developers only.
  const PermissionUnavailableFailure({super.detail})
    : super('permission-unavailable');
}
```

```dart
// lib/features/community/domain/community_context.dart (shared, additive; PD-F02-20)

/// The signed-in user's community as features need it (PD-F02-20): its ID,
/// its name and its IANA time zone.
class CommunityInfo {
  /// Creates the community information.
  const CommunityInfo({
    required this.id,
    required this.name,
    required this.timeZone,
  });

  /// Stable community ID.
  final String id;

  /// Display name.
  final String name;

  /// IANA time-zone name, for example `Asia/Jerusalem` (E-01 `timeZone`).
  /// Permission times are entered and shown in this zone.
  final String timeZone;
}

/// Tells which community the app works in.
///
/// The session knows the user's community ID but not its time zone, so
/// features that convert local times (P-F02) read it here.
abstract interface class CommunityContext {
  /// The current community. Throws an `AppFailure` with code
  /// `community-unavailable` if it cannot be read.
  Future<CommunityInfo> current();
}
```

**Composition root (additive, optional fields of `AppDependencies`).**
`permissionRepository` (`PermissionRepository?`), `communityContext` (`CommunityContext?`) and
`draftConversionLauncher` (`DraftConversionLauncher?`, `lib/app/draft_conversion.dart`). When they
are null, P-F02 is absent: Home shows the empty state, S-03 is a placeholder, and P-F06's draft
editor shows no "Create permission" button (AC-13.23, AC-01.18).

---

## 4. Error-handling convention

| Situation | What the code does | Why |
|---|---|---|
| Expected failure from a repository (wrong password, invalid draft, backend unreachable, not allowed) | The repository **throws** a subclass of `AppFailure` from its feature's `domain/…_failure.dart`. The classes are `sealed`, so a `switch` must handle every case. | One error type for screens. `try`/`catch` is plain Dart that students already know. |
| Unexpected exception inside an implementation (SDK error, `SocketException`, JSON error) | The implementation **catches it at its boundary** and rethrows the matching `…UnavailableFailure(detail: e.toString())`. A raw SDK exception never leaves `data/`. | Screens never import `supabase_flutter` or `dart:io` types. |
| "No result" that is part of normal use | **Returned, not thrown**: `currentSession()` gives `null`; `DraftRepository.get` gives `null` and `list` sets `someUnreadable`; `AiDraftService` returns `DraftResult.notUnderstood()` / `.unavailable(...)` / `.invalidInput(...)` and **never throws** (FR-42: "Start a blank draft" always stays available). | Normal outcomes are not errors. |
| Controller | Catches `AppFailure` (or the specific sealed type), stores it in a field (e.g. `AppFailure? lastFailure`), sets `isBusy = false`, calls `notifyListeners()`. It does not rethrow to the widget. | The screen only renders state. |
| Screen | Turns `failure.code` (or the sealed subtype / `PermissionFieldErrorCode`) into a **localised** message from the ARB files. It never shows `detail`. | `detail` is developer information (NFR-16 messages say what happened and what to do). |
| Logging | `detail` may be printed with `debugPrint` in debug builds. Never log passwords, tokens or the AI input text (NFR-05, NFR-21). | Privacy. |

Failure codes are stable strings: `auth-invalid-credentials`, `auth-email-already-used`,
`auth-invalid-input`, `auth-unavailable`, `gates-unavailable`, `draft-storage`,
`permission-invalid`, `permission-not-allowed`, `permission-unavailable`. Tests assert on the
type or the code, never on a message.

Controller example (shape only, for LIO-8):

```text
Future<void> signIn(String email, String password) async {
  isBusy = true; lastFailure = null; notifyListeners();
  try {
    await authRepository.signIn(email: email, password: password);
  } on AuthFailure catch (failure) {
    lastFailure = failure;               // screen shows a localised message for failure.code
  } finally {
    isBusy = false; notifyListeners();
  }
}
```

---

## 5. Composition root, `BackendKind` and the demo-only guard

`lib/app/dependencies.dart` (PR #7) is the only file that names implementations. After LIO-8 and
LIO-9 it grows to this shape. It is illustrative: the implementation tasks own the exact
constructor parameters.

```text
// main.dart
final flavor = BuildFlavor.resolve(
  isDebugBuild: kDebugMode,
  isReleaseBuild: kReleaseMode,
  demoFlag: const bool.fromEnvironment('PORTA_DEMO'),
);
final deps = await AppDependencies.create(flavor: flavor);   // throws in production (see below)
await deps.authRepository.currentSession();                  // persistent sign-in before the first route
runApp(PortaApp(dependencies: deps));

// dependencies.dart
static Future<AppDependencies> create({required BuildFlavor flavor, AppConfig? config}) async {
  final appConfig = config ?? AppConfig.fromEnvironment(flavor);
  switch (appConfig.backendKind) {
    case BackendKind.local:
      if (!flavor.allowsLocalBackend) {
        throw UnsupportedError('Production build without a backend: refusing to start (AC-14.17).');
      }
      const clock = SystemClock();
      final auth = LocalAuthRepository(seed: LocalSeed.demo, clock: clock, users: …, session: …);
      return AppDependencies(
        config: appConfig,
        isDemoMode: true,                                 // drives the Demo Mode banner (AC-14.18)
        authRepository: auth,
        gateRepository: LocalGateRepository(seed: LocalSeed.demo),
        aiDraftService: FallbackDraftService(
          local: LocalRuleBasedDraftService(),
          sanitize: sanitizeDraft,                        // no remote engine: zero network calls (AC-13.28)
        ),
        draftRepository: LocalDraftRepository(clock: clock, storage: …),
        session: SessionController(authRepository: auth),
      );
    // case BackendKind.supabase: (Supabase, D-34; adapters are written later) — isDemoMode: false; no screen changes (AC-14.20)
  }
}
```

**Demo-only guard (AC-14.17).** This is the build/flag mechanism:

| Build | `BuildFlavor` | Local repositories, Demo Mode | PR #7 debug sign-in bypass |
|---|---|---|---|
| `flutter run` (debug, `kDebugMode`) | `development` | yes, with the Demo Mode banner | yes (`PORTA_DEBUG_SIGNED_IN=true`) |
| `flutter run --profile` (profile) | `demo` | yes, with the Demo Mode banner | **no** |
| `flutter build apk --release --dart-define=PORTA_DEMO=true` | `demo` | yes, with the Demo Mode banner | **no** |
| `flutter build apk --release` | `production` | **no**: `AppDependencies.create` throws, and the app refuses to start | **no** |

- **The debug sign-in bypass is for debug builds only (`kDebugMode`)**, the same rule as PR #7
  (D-53). `AppConfig.fromEnvironment(flavor)` sets `debugStartSignedIn` (and shows the bypass
  button) only when `flavor.allowsDebugSignInBypass`, which is true only for `development`, and
  `development` is resolved only when `kDebugMode` is true. Profile builds resolve to `demo`.
  P-F01 §12 now limits the bypass to debug builds with the local backend (D-53; D-60 (5);
  CTO-27-5). The PRD follow-up from D-53 is done in the same PR as D-60's amendments to P-F01
  AC-14.17 and P-F06 AC-13.15.
- Tests: a unit test for `BuildFlavor.resolve` (debug → `development`; profile → `demo`; release
  with and without `PORTA_DEMO`), and a test that `AppDependencies.create(flavor:
  BuildFlavor.production)` throws. *To be added (not yet in PR #6's CI):* a CI grep that
  `PORTA_DEMO` is read only in `lib/main.dart` / `app_config.dart`.
- `PORTA_DEMO` is a feature flag, not a secret, and is unrelated to AI. **No AI-related
  `dart-define` exists** (AC-13.15).
- Fields of `AppDependencies` are typed with the **interfaces**. Tests build `AppDependencies(...)`
  directly with fakes, including a composition **without any P-F02 provider** (AC-13.23) and one
  with a fake backend `AuthRepository` (AC-14.20).
- **Every `case` constructs every dependency** (auth, gates, AI draft, drafts, session, and each
  feature added later), not only the one being changed. Fields added for P-F02–P-F05 are
  **optional (nullable)** constructor parameters, and `PortaApp` registers their provider only
  when they are set. That way the AC-13.23 composition without P-F02 keeps compiling and running.
  The step-by-step recipe is in the integration guide §4.1.
- Later, the remote engine is one extra constructor argument here:
  `FallbackDraftService(remote: ProxyAiDraftService(...), remotePolicy: ...)`, which calls the
  Edge Function `ai-draft` (D-75). No screen changes
  (AC-13.26).

---

## 6. The `local` backend and seeded demo data

The `local` backend is **demo-only** (D-46, D-49). It is in-memory plus on-device storage, needs
**no network, no account and no key** (D-38), and is deterministic with an injected `Clock`. It is
not security. Release builds without `PORTA_DEMO` cannot use it (§5).

**One seed object.** `lib/core/local_seed/local_seed.dart` (pure Dart) holds the demo data that all
local implementations share:

| Seed item | Value | Source |
|---|---|---|
| Community | `id: 'community-demo'`, name "Demo community", `timeZone: 'Asia/Jerusalem'` | E-01, one seeded community |
| Gate | `id: 'gate-main'`, name "Main gate", `isActive: true` | E-03 (FR-04 seed) |
| Approved resident | `id: 'user-resident'`, "Dana Demo", `resident@porta.local`, resident, approved | P-F01 §7.2 |
| Administrator | `id: 'user-admin'`, "Avi Admin", `admin@porta.local`, admin, approved | P-F01 §7.2; the only admin. No sign-up path creates one (D-49) |
| Demo password (both seeded users) | `porta-demo` | Local fake only |

Rules:

- **Demo Mode (D-49).** `signUp` creates a **resident, approved, in `community-demo`**, whatever
  else is sent (AC-14.13, AC-14.19). The app shows a visible "Demo Mode" text label, with a
  screen-reader label, on S-01 and S-02 whenever `isDemoMode` is true (AC-14.18).
- **Storage.**
  - *User store* (`LocalUserStore`, `shared_preferences` JSON): id, full name, email, role,
    status, community, and a **salted SHA-256 password hash** (`package:crypto`, free). It never
    stores the password itself (AC-14.15).
  - *Session store* (`LocalSessionStore`, `flutter_secure_storage`, free): **only `userId` and
    `lastAuthenticatedAt`** (AC-14.15).
  - `currentSession()` re-reads role and status from the user store. If the id is unknown, the
    data is corrupt or the session has expired, it returns `null` and clears the session
    (AC-14.12, 14.14, 14.16).
  - Tests use in-memory stores and a fake clock.
- The `.local` addresses and the demo password are **not secrets** and never real accounts.
  Debug builds may show them on S-01.
- **Drafts.** `LocalDraftRepository` stores drafts as JSON in app-private storage
  (`shared_preferences`), with `schemaVersion` on each record:
  - records with another version, or unreadable ones, are skipped and reported through
    `someUnreadable` (AC-13.24);
  - drafts are keyed by owner, so one user never sees another user's drafts (AC-13.21);
  - drafts survive sign-out and restart (AC-13.20);
  - the original text, raw AI answers and keys are never stored.
- `LocalRuleBasedDraftService` is deterministic: the same text, reference instant, time zone and
  gates always give the same result. It is the only engine in the demo and the permanent fallback
  (D-47, D-50). Tests run `FallbackDraftService` with fake remote engines for every failure case
  (AC-13.26).

---

## 7. What must move to the trusted backend

`AGENTS.md` §7 and NFR-04: the client is never the authority. In Sprint 01 the `local` classes
*imitate* the server inside the app, which is acceptable only because there is no server yet.
When a real backend exists, each item below **must** be enforced there. The client copy stays
only for fast feedback.

| Logic | Sprint 01 (local) | With the real backend (required) |
|---|---|---|
| Who the user is, role, membership (FR-03); sign-up rules (FR-01); Demo Mode auto-approval (D-49) | `LocalAuthRepository` (demo-only; auto-approval exists **only** here) | Supabase Auth JWT; RLS policies and functions read `auth.uid()` and the `users` row. The client never sends `residentId`. |
| Permission validation (FR-06/07) | The draft sanitiser in the app (P-F06); P-F02 validation when P-F02 is built | The same rules in the database function / RPC that inserts the permission; the app's copy is advisory. |
| Owner, community, `usedOpenings`, `storedStatus`, timestamps | Set by `LocalPermissionRepository` | Set by the server only. RLS **denies** client writes to counters and status (NFR-04). |
| Idempotency of `createRequestId` | `Map` lookup | Unique constraint `(resident_id, create_request_id)`. The insert returns the existing row on conflict. |
| Opening counters, gate-open decision, rate limits (FR-08, Diagram 3, NFR-06/07) | Not in Sprint 01 | One transactional database function (D-34). Never in the app. |
| Invitation tokens (NFR-05) | Not in Sprint 01 | Generated and digested on the server (≥ 128-bit CSPRNG). The app never creates or sees a token except the owner's link. |
| Derived status (FR-13, NFR-12) | May be computed for display from the device clock | Computed with the **server** clock for every decision. |
| AI draft: key, caps, sanitising, schema check (NFR-21) | No remote engine and no key at all (D-50): the local engine and the sanitiser run in the app | The Supabase Edge Function `ai-draft` (D-75, amending D-55; #113) holds the Gemini key as the secret `GEMINI_API_KEY` (set only by Lior, never in the repository), calls the one `public` `SECURITY DEFINER` RPC `ai_draft_authorize()` (`EXECUTE` for `authenticated` only) with the caller's JWT, which in one transaction runs `porta_private.require_approved_member()`, checks the kill switch (a `porta_private` configuration row that only Lior flips, by SQL or an admin script) and reserves quota atomically with `porta_private.consume_ai_quota()` (≤ 20 per resident and ≤ 200 in total per Asia/Jerusalem day, E-13; #112; a reserved draft is never refunded); `ai-draft` never calls `porta_private` directly (`SUPABASE_SETUP_DECISIONS.md` §5). It then redacts again, times out the Gemini call after 6 s (below the app's 8 s) and checks the schema; failures return `permission-not-allowed`, `AI_QUOTA_USER`, `AI_QUOTA_GLOBAL`, `AI_DISABLED` or `AI_UNAVAILABLE` and the app falls back (P-F06 §11.2, `CONTRACTS.md` K14). The server re-validates when P-F02 converts a draft into a permission. |

---

## 8. Mapping to Supabase (for feature owners)

D-34 (Supabase Free, no payment method, no paid fallback) is **Confirmed** (Lior, 15 Dec 2026;
Q-09 resolved). This section says *how* it plugs in, so the contracts do not change later. It
decides **nothing else**: invitation-token storage, database write permissions and the shared
interfaces stay open in GitHub issue #23 (Sprint 2), and the mappings below remain proposals
until those are settled. No Supabase project, key or package is added by this document. Under
D-39 and D-57, each feature's owner writes the adapter and the migrations for their feature,
coordinated with Lior on shared infrastructure and schema.

| Contract | Supabase implementation (`data/supabase/`) | Notes |
|---|---|---|
| `AuthRepository.signUp` | `supabase.auth.signUp(email:, password:, data: {'full_name': …})`, plus a trigger that inserts the `users` row (role `RESIDENT`, membership `NONE`) | No Demo Mode: real users join with a code (FR-02). "User already registered" → `EmailAlreadyUsedFailure`; weak password → `InvalidInputFailure({password})`. |
| `signIn` | `supabase.auth.signInWithPassword(...)`, then read the `users` row → `AuthSession` | Invalid credentials → `InvalidCredentialsFailure`; network → `AuthUnavailableFailure`. |
| `currentSession()` | `supabase.auth.currentSession` (restored by the SDK) + the `users` row; `null` if either is missing | The SDK handles token expiry. The 30-day idle rule becomes a backend setting (OQ-F01-2). |
| `sessionChanges()` | `supabase.auth.onAuthStateChange` mapped to `AuthSession?` | Emit the current value first. |
| `signOut()` | `supabase.auth.signOut()` in a `try`; always completes | Also deletes the push token (NFR-08) once push exists. |
| `GateRepository.listActiveGates` | `select` from `gates` where `community_id` and `is_active` (RLS) | |
| `PermissionRepository` (P-F02) | `rpc('create_one_time_permission', …)`, `select` own permissions (RLS) | P-F02 owners decide. |
| `RemoteDraftEngine` | `functions.invoke('ai-draft', …)` with the user's session; the function calls the RPC `ai_draft_authorize()` with the caller's JWT (approved-member check, kill switch, atomic quota) and then calls Gemini (D-75). Codes map to `AiUnavailableReason`: `permission-not-allowed` → `error`, `AI_QUOTA_USER` → `dailyLimitReached`, `AI_QUOTA_GLOBAL` → `quotaExhausted`, `AI_DISABLED` → `providerChanged`, `AI_UNAVAILABLE` → `error` | Must stay at $0 (D-38; free-tier checks in #111). |
| `DraftRepository` | Stays local | Drafts are device-only by design. |

Naming: Dart `camelCase` ↔ Postgres `snake_case`. Enums are stored as the PRD's upper-case values.
Each feature keeps one `…_mapper.dart` in `data/supabase/`. The Supabase URL and **anon** key come
from configuration, never from the repository, and the service-role key never goes into the app
(NFR-08).

---

## 9. Deviations from the CEO baseline and from the feature PRDs

| Item | Baseline / PRD #5 said | This document | Reason |
|---|---|---|---|
| Layout, state management, navigation | CEO baseline | **Adopted unchanged**, matching PR #7, plus `lib/features/community/` | P-F06 needs gate names without depending on P-F02 (AC-13.23). |
| `AuthRepository` | P-F01 §11.2 | Same names. `AuthSession` wraps an `AppUser` plus `lastAuthenticatedAt` | The task asked for `AppUser`/role. The wrapper keeps both. |
| Auth errors | `EmailAlreadyUsed`, `InvalidInput`, `InvalidCredentials`, `AuthUnavailable` | Same, as sealed `…Failure` classes. `InvalidInputFailure` lists the fields, so a weak password is `{password}` | One convention for all failures (§4). |
| `DraftResult` | `Draft`, `NotUnderstood`, `Unavailable(reason)` | Same, plus `invalidInput` (empty or more than 300 characters) | The service never throws (FR-42). The original task asked for an "invalid" status. |
| `Unavailable` reasons | notConfigured, notAcknowledged, timeout, quotaExhausted, dailyLimitReached, providerChanged, error | Same, plus `network` and `invalidOutput` | The CEO's scope list. They give clearer banner reasons; nothing is removed. |
| `createDraft` inputs | `referenceInstant`, `timeZone`, `activeGateNames` | Same; no `locale` | The language is detected from the text (S-13). The original task's `locale` is superseded by PR #5. |
| `DraftRepository` | `list(userId)`, `get(id)`, `save`, `delete(id)` | `get` and `delete` also take `ownerUserId`; `list` returns `DraftList` with `someUnreadable` | Per-owner checks in every call (AC-13.21); the AC-13.24 error flag. |
| Gates | — | `community/` feature with `GateRepository` | See the first row. |
| P-F02 contracts | — | Implemented for the local backend (§3.5, PR #20); return types widened to `PermissionView` | P-F02 is Daniel's (D-57, Q-18 resolved). |
