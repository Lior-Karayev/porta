# Porta — Provider-independent backend architecture (Sprint 01)

| | |
|---|---|
| Status | **Proposed** (decisions D-44 to D-48, awaiting Lior and the team). Contracts: revision 2 (14 Dec 2026) |
| Owner of this document | Lior Karayev (C), cross-component contracts (`CONTRIBUTORS.md`) |
| Written by | CTO agent (Paperclip, Lior Co.), task LIO-6 |
| Applies to | The Flutter app (`package:porta`) from Sprint 01 onward |
| Related | Master PRD §11 (E-01…E-13), P-F01 §11.2, P-F06 §11.2, `AGENTS.md` §6–§7, PR #7 (app skeleton), tasks LIO-8, LIO-9, LIO-19 |

**Why this exists.** Sprint 01 must run with **no network backend and no cost** (D-38): the
backend (Supabase Free, D-34) is still **Proposed** under Q-09. The app therefore talks to
**interfaces**. Sprint 01 provides in-memory (`local`) implementations. Later, each feature's
owner (D-39) adds `data/supabase/` implementations of the same interfaces, and the only
file that changes is the composition root, `lib/app/dependencies.dart`. No screen changes.

> **For LIO-8 (auth), LIO-9 (AI draft, local) and LIO-19 (Gemini):** copy the code in [§3 Contracts](#3-contracts-copy-verbatim)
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
8. [Mapping to Supabase (for B)](#8-mapping-to-supabase-for-b)
9. [Deviations from the CEO baseline and from the feature PRDs](#9-deviations-from-the-ceo-baseline-and-from-the-feature-prds)

---

## 1. Layers and rules

Every feature folder (`lib/features/<feature>/`) has three layers:

| Layer | Contains | May import | Must never import |
|---|---|---|---|
| `domain/` | Entities, enums, value rules (pure functions), **abstract** repository and service interfaces, typed failures, pure composites such as `FallbackAiDraftService` | `dart:core`, `dart:async`, `dart:math`, `lib/core/errors/`, `lib/core/rules/`, `lib/core/ids/`, other features' `domain/` (but `ai_draft` never imports `permissions`) | `package:flutter`, any backend SDK (`supabase_flutter`, `firebase_*`, `http`…), `data/`, `presentation/` |
| `data/local/` | Sprint 01 in-memory implementations (`Local…`) | `domain/`, `lib/core/`, `dart:*`, small free storage packages (`shared_preferences`) | `presentation/`, backend SDKs |
| `data/supabase/` | **Reserved for B.** Supabase implementations (`Supabase…`) | `domain/`, `lib/core/`, `supabase_flutter` | `presentation/` |
| `data/gemini/` (only `ai_draft`) | `GeminiDraftService` (LIO-19) | `domain/`, `lib/core/`, `http` (free) | `presentation/`; Gemini types never leave this folder |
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
    I[[AuthRepository · GateRepository · AiDraftService · DraftRepository · PermissionRepository]]
    E[Entities · enums · validation rules · typed failures]
  end
  subgraph data["data/"]
    L["local/ (Sprint 01, in-memory)"]
    SB["supabase/ (reserved for B)"]
    GM["gemini/ (ai_draft only, LIO-19)"]
  end
  ROOT["lib/app/dependencies.dart<br/>composition root, switch on BackendKind"]

  C --> I
  C --> E
  L -. implements .-> I
  SB -. implements .-> I
  GM -. implements .-> I
  L --> E
  SB --> E
  ROOT --> L
  ROOT --> SB
  ROOT --> GM
  GM -->|HTTPS, free tier| GEM[(Gemini API)]
  ROOT -->|provides interfaces via provider| C
  SB -->|HTTPS| SUPA[(Supabase: Auth · Postgres + RLS · Edge Functions)]
```

Arrows point from the code that imports to the code it depends on. Nothing points into
`presentation/`, and `domain/` points at nothing outside itself and `lib/core/errors/`.

---

## 2. Folder layout

The layout follows the CEO baseline and the app skeleton (PR #7, branch `s01/app-skeleton`).
Files marked **new** are created by the task named in brackets. `community/` is an addition to
the baseline's feature list (see §9).

```text
lib/
  main.dart                                   # runApp(PortaApp(dependencies: AppDependencies.create()))
  app/
    app.dart                                  # PortaApp: MultiProvider + MaterialApp.router
    router.dart                               # go_router routes + redirectForSession
    main_shell.dart                           # bottom navigation shell
    dependencies.dart                         # composition root (§5)
  core/
    config/app_config.dart                    # AppConfig, BackendKind (PR #7)
    config/ai_provider_config.dart            # new · AiProviderConfig (Gemini key via --dart-define)  (LIO-19)
    errors/app_failure.dart                   # AppFailure (PR #7)
    ids/request_id.dart                       # new · newClientRequestId()                        (LIO-9)
    rules/permission_limits.dart              # new · FR-06/FR-07 limits, shared by F06 and F02   (LIO-9)
    local_seed/local_seed.dart                # new · demo community, gate and users (§6)         (LIO-8)
    l10n/ · theme/
  features/
    auth/                                     # P-F01 (LIO-8)
      domain/app_user.dart · auth_rules.dart · auth_failure.dart · auth_repository.dart
      data/local/local_auth_repository.dart   # seeded users + local sign-up, session restore
      data/local/local_auth_store.dart        # persistence (shared_preferences), see §6
      data/supabase/                          # reserved
      presentation/session_controller.dart    # exists (PR #7); LIO-8 connects it to AuthRepository
      presentation/sign_in_screen.dart        # exists (PR #7) · sign_up_screen.dart (new)
    community/                                # shared read model (gates), LIO-8 with the seed
      domain/gate.dart · gate_repository.dart
      data/local/local_gate_repository.dart
    home/presentation/home_screen.dart        # exists (PR #7)
    ai_draft/                                 # P-F06 — independent of permissions/
      domain/permission_draft.dart            # PermissionDraft, PermissionDraftFields, DraftFlag, DraftSource
      domain/ai_draft_result.dart · ai_draft_service.dart · fallback_ai_draft_service.dart
      domain/draft_failure.dart · draft_repository.dart
      domain/draft_sanitizer.dart             # LIO-9
      data/local/local_rule_based_draft_service.dart   # LIO-9
      data/local/local_draft_repository.dart           # LIO-9 (shared_preferences JSON)
      data/gemini/gemini_draft_service.dart            # LIO-19
      presentation/                           # S-13 describe screen, drafts list and draft editor (LIO-9)
    permissions/                              # P-F02 — Daniel/Avishag (contracts in §3.5 are a proposal)
      domain/permission.dart · permission_validation.dart · permission_failure.dart · permission_repository.dart
      data/ · presentation/                   # owned by the P-F02 owners
  shared/widgets/
test/                                         # mirrors lib/ (test/features/auth/domain/…, etc.)
```

---

## 3. Contracts (copy verbatim)

> **Revision 3 (14 Dec 2026): aligned with PR #5 (head `3129015`), P-F01 §11.2 and P-F06 §11.2,
> and Lior's decisions D-46 to D-50 there.** Names follow the Feature PRDs: `signUp` / `signIn` /
> `currentSession` / `sessionChanges`, `AuthSession`, `DraftResult` with a separate
> `notUnderstood`, `FallbackDraftService`, the `RemoteDraftEngine` port, and `DraftRepository.save`.
> **There is no Gemini key, AI `dart-define` or Gemini endpoint anywhere in `lib/`** (D-50,
> AC-13.15). If PR #5 changes before it is merged, the merged PRD text wins, and this section is
> updated to match. Revisions 1 and 2 are replaced.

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
| `AuthRepository` | `LocalAuthRepository` (demo-only, `auth/data/local/`) | backend adapter (Q-09) | LIO-8 · High |
| `GateRepository` | `LocalGateRepository` (reads the demo seed) | backend adapter | LIO-8 · High (part of the auth/seed PR) |
| `AiDraftService` | `FallbackDraftService` (screens depend on it) over `LocalRuleBasedDraftService` | + a `RemoteDraftEngine` | LIO-9 · High |
| `RemoteDraftEngine` | **port only, wired to nothing** in the demo; tested with a fake | Firebase-backed Gemini path set up by Lior (D-50, Q-21) | LIO-19 (port + request builder) · High |
| `DraftRepository` | `LocalDraftRepository` (app-private storage, versioned) | stays local | LIO-9 · High |
| `PermissionRepository` | — (P-F02, Daniel/Avishag; proposal only) | backend adapter | P-F02 owners |

### 3.1 Shared core

```dart
// lib/core/config/build_flavor.dart

/// What kind of build is running. It decides whether demo-only code may run.
///
/// It is resolved once at start-up from two facts: whether this is a release
/// build (Flutter's `kReleaseMode`) and whether the explicit demo flag
/// `--dart-define=PORTA_DEMO=true` was given.
enum BuildFlavor {
  /// Debug or profile build on a developer's machine.
  development(allowsLocalBackend: true, allowsDebugSignInBypass: true),

  /// Release build made on purpose for a demo (`PORTA_DEMO=true`). Demo Mode
  /// is visible; the debug sign-in bypass is not available.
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
  final bool allowsDebugSignInBypass;

  /// Picks the flavor for this run.
  static BuildFlavor resolve({
    required bool isReleaseBuild,
    required bool demoFlag,
  }) {
    if (!isReleaseBuild) return BuildFlavor.development;
    return demoFlag ? BuildFlavor.demo : BuildFlavor.production;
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

/// The draft sanitiser's shape (LIO-9 writes the function). It clears and
/// flags values outside `PermissionLimits`, ends not in the future at
/// [referenceInstant], and gate names that match no single entry of
/// [activeGateNames] (Master PRD §11.4, AC-13.13, AC-13.27).
typedef DraftSanitizer =
    Draft Function(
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

**Draft sanitiser (LIO-9).** It is a top-level function matching `DraftSanitizer`, in
`ai_draft/domain/draft_sanitizer.dart`, and it runs on every draft, whichever engine produced
it. It adds `DraftFlag`s (`outOfRange`, `endNotInFuture`, `gateNotMatched`) for every value it
clears. Limits come from `PermissionLimits`, never from the model.

**Remote engine (LIO-19, later Lior).** LIO-19 delivers the port, the request builder and their
tests with a fake engine: the 429, 5xx, network, invalid JSON, more than 8 s and late-answer cases
(AC-13.25, AC-13.26). No Gemini package, endpoint, key or AI `dart-define` exists in `lib/` or
`pubspec.yaml` (AC-13.15). Lior sets up the real Firebase-backed implementation later (D-50, Q-21).

### 3.5 Permissions (P-F02: proposal for the P-F02 owners)

P-F02 belongs to Daniel and Avishag (D-39; their split is open, Q-18). **Nothing in P-F06 or
P-F01 depends on these contracts.** They are a proposal for how P-F02 can consume
`PermissionDraft` (integration guide §4.2), and the P-F02 owners may change them.

```dart
// lib/features/permissions/domain/permission.dart

/// One-time or recurring (E-04 `type`).
enum PermissionType {
  /// Valid between two instants (FR-06).
  oneTime,

  /// Valid on chosen weekdays and hours in a date range (FR-07).
  recurring,
}

/// The stored state of a permission (E-04 `storedStatus`). Only the backend
/// changes it.
enum PermissionStoredStatus {
  /// Not suspended or cancelled.
  active,

  /// Temporarily blocked by the resident (FR-10).
  suspended,

  /// Permanently cancelled by the resident (FR-11).
  cancelled,
}

/// How the permission was created (E-04 `createdVia`).
enum PermissionCreatedVia {
  /// Filled in by hand.
  form,

  /// Started from a P-F06 draft and confirmed by the resident.
  aiDraft,
}

/// What a resident submits to create a one-time permission (FR-06).
///
/// Built by P-F02's form, which may be pre-filled from a P-F06
/// `PermissionDraft`. Owner, community, counters and timestamps are set by
/// the backend.
class NewOneTimePermission {
  /// Creates the input. [maxOpenings] defaults to 2 (entry and exit).
  const NewOneTimePermission({
    required this.guestName,
    required this.gateId,
    required this.validFrom,
    required this.validUntil,
    this.maxOpenings = 2,
    this.notifyOnEntry = false,
    this.createdVia = PermissionCreatedVia.form,
  });

  /// The guest's name, 1–60 characters after trimming.
  final String guestName;

  /// The one gate (D-29). Must be active.
  final String gateId;

  /// Start instant.
  final DateTime validFrom;

  /// End instant: after [validFrom], at most 7 days later, in the future.
  final DateTime validUntil;

  /// Total openings allowed, 1–20.
  final int maxOpenings;

  /// Whether the resident wants an entry notification (FR-29, Should).
  final bool notifyOnEntry;

  /// Form or AI draft.
  final PermissionCreatedVia createdVia;
}

/// A guest permission as stored by the backend (E-04).
///
/// The app never changes these fields directly (NFR-04).
class Permission {
  /// Creates a permission. Used by repository implementations and tests.
  const Permission({
    required this.id,
    required this.residentId,
    required this.communityId,
    required this.gateId,
    required this.guestName,
    required this.type,
    required this.validFrom,
    required this.validUntil,
    required this.maxOpenings,
    required this.usedOpenings,
    required this.storedStatus,
    required this.notifyOnEntry,
    required this.createdVia,
    required this.createRequestId,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Stable permission ID issued by the backend.
  final String id;

  /// The resident who created it.
  final String residentId;

  /// The resident's community.
  final String communityId;

  /// The one gate it is valid at.
  final String gateId;

  /// The guest's name.
  final String guestName;

  /// One-time or recurring.
  final PermissionType type;

  /// Start instant. Non-null when [type] is [PermissionType.oneTime].
  final DateTime? validFrom;

  /// End instant. Non-null when [type] is [PermissionType.oneTime].
  final DateTime? validUntil;

  /// Total openings allowed.
  final int maxOpenings;

  /// Openings used so far. Only ever increases (FR-08), only on the backend.
  final int usedOpenings;

  /// Stored state.
  final PermissionStoredStatus storedStatus;

  /// Whether the resident wants entry notifications.
  final bool notifyOnEntry;

  /// Form or AI draft.
  final PermissionCreatedVia createdVia;

  /// The client request ID it was created with (idempotency key).
  final String createRequestId;

  /// When the backend created it.
  final DateTime createdAt;

  /// When the backend last changed it.
  final DateTime updatedAt;

  /// Openings still available (never negative).
  int get remainingOpenings =>
      usedOpenings >= maxOpenings ? 0 : maxOpenings - usedOpenings;
}
```

E-04 `startDate`/`endDate` and E-06 `RecurrenceRule` are left out until P-F02 adds recurring
permissions. Adding them as nullable fields is non-breaking.

```dart
// lib/features/permissions/domain/permission_validation.dart
import '../../../core/rules/permission_limits.dart';
import '../../community/domain/gate.dart';
import 'permission.dart';

/// A field of [NewOneTimePermission] that can be invalid.
enum PermissionField {
  /// [NewOneTimePermission.guestName].
  guestName,

  /// [NewOneTimePermission.gateId].
  gate,

  /// [NewOneTimePermission.validFrom].
  validFrom,

  /// [NewOneTimePermission.validUntil].
  validUntil,

  /// [NewOneTimePermission.maxOpenings].
  maxOpenings,
}

/// Why a field is invalid. Screens turn each value into a localised message.
enum PermissionFieldErrorCode {
  /// The field is empty.
  required,

  /// The text is longer than allowed.
  tooLong,

  /// The gate does not exist in the community or is not active.
  gateInactive,

  /// The end is not after the start.
  endNotAfterStart,

  /// The window is longer than [PermissionLimits.oneTimeMaxWindow].
  windowTooLong,

  /// The end is not in the future.
  endInPast,

  /// The number is outside the allowed range.
  outOfRange,
}

/// One validation problem: which field, and why.
class PermissionFieldError {
  /// Creates an error for [field] with [code].
  const PermissionFieldError(this.field, this.code);

  /// The invalid field.
  final PermissionField field;

  /// The reason.
  final PermissionFieldErrorCode code;

  @override
  bool operator ==(Object other) =>
      other is PermissionFieldError &&
      other.field == field &&
      other.code == code;

  @override
  int get hashCode => Object.hash(field, code);

  @override
  String toString() => 'PermissionFieldError(${field.name}, ${code.name})';
}

/// Checks [input] against the FR-06 rules and returns every problem found.
///
/// An empty list means it is valid. [now] is passed in so tests are
/// deterministic. [activeGates] are the active gates of the community.
///
/// Fast feedback only; the backend runs the same rules again (AGENTS.md §7).
List<PermissionFieldError> validateNewOneTimePermission(
  NewOneTimePermission input, {
  required DateTime now,
  required List<Gate> activeGates,
}) {
  final errors = <PermissionFieldError>[];

  final name = input.guestName.trim();
  if (name.isEmpty) {
    errors.add(
      const PermissionFieldError(
        PermissionField.guestName,
        PermissionFieldErrorCode.required,
      ),
    );
  } else if (name.length > PermissionLimits.guestNameMaxLength) {
    errors.add(
      const PermissionFieldError(
        PermissionField.guestName,
        PermissionFieldErrorCode.tooLong,
      ),
    );
  }

  final gateIsActive = activeGates.any(
    (gate) => gate.id == input.gateId && gate.isActive,
  );
  if (input.gateId.isEmpty) {
    errors.add(
      const PermissionFieldError(
        PermissionField.gate,
        PermissionFieldErrorCode.required,
      ),
    );
  } else if (!gateIsActive) {
    errors.add(
      const PermissionFieldError(
        PermissionField.gate,
        PermissionFieldErrorCode.gateInactive,
      ),
    );
  }

  if (!input.validUntil.isAfter(input.validFrom)) {
    errors.add(
      const PermissionFieldError(
        PermissionField.validUntil,
        PermissionFieldErrorCode.endNotAfterStart,
      ),
    );
  } else if (input.validUntil.difference(input.validFrom) >
      PermissionLimits.oneTimeMaxWindow) {
    errors.add(
      const PermissionFieldError(
        PermissionField.validUntil,
        PermissionFieldErrorCode.windowTooLong,
      ),
    );
  }
  if (!input.validUntil.isAfter(now)) {
    errors.add(
      const PermissionFieldError(
        PermissionField.validUntil,
        PermissionFieldErrorCode.endInPast,
      ),
    );
  }

  if (input.maxOpenings < PermissionLimits.minOpenings ||
      input.maxOpenings > PermissionLimits.oneTimeMaxOpenings) {
    errors.add(
      const PermissionFieldError(
        PermissionField.maxOpenings,
        PermissionFieldErrorCode.outOfRange,
      ),
    );
  }

  return errors;
}
```

```dart
// lib/features/permissions/domain/permission_failure.dart
import '../../../core/errors/app_failure.dart';
import 'permission_validation.dart';

/// An expected failure from `PermissionRepository`.
sealed class PermissionFailure extends AppFailure {
  /// Creates a permission failure with a stable [code].
  const PermissionFailure(super.code, {super.detail});
}

/// The backend rejected the input. [errors] lists each invalid field.
final class PermissionValidationFailure extends PermissionFailure {
  /// Creates the failure with the field [errors] (never empty).
  const PermissionValidationFailure(this.errors) : super('permission-invalid');

  /// What is wrong, field by field.
  final List<PermissionFieldError> errors;
}

/// The user is not a signed-in approved resident (FR-03).
final class PermissionNotAllowedFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionNotAllowedFailure() : super('permission-not-allowed');
}

/// The backend cannot be reached. Nothing was saved (NFR-14).
final class PermissionUnavailableFailure extends PermissionFailure {
  /// Creates the failure; [detail] is for developers only.
  const PermissionUnavailableFailure({super.detail})
    : super('permission-unavailable');
}
```

```dart
// lib/features/permissions/domain/permission_repository.dart
import 'permission.dart';

/// Creates and lists the signed-in resident's permissions (P-F02).
///
/// Callers never pass a resident ID: the backend decides who the owner is.
abstract interface class PermissionRepository {
  /// Creates a one-time permission from [input] and returns it.
  ///
  /// [clientRequestId] makes the call idempotent: the form creates one ID
  /// (with `newClientRequestId()`) when it opens and sends the same ID on
  /// every retry, so a retry never creates a second permission.
  ///
  /// Throws `PermissionValidationFailure`, `PermissionNotAllowedFailure` or
  /// `PermissionUnavailableFailure`.
  Future<Permission> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  });

  /// The signed-in resident's own permissions, newest first.
  ///
  /// Throws `PermissionNotAllowedFailure` or `PermissionUnavailableFailure`.
  Future<List<Permission>> listMyPermissions();
}
```

---

## 4. Error-handling convention

| Situation | What the code does | Why |
|---|---|---|
| Expected failure from a repository (wrong password, invalid draft, backend unreachable, not allowed) | The repository **throws** a subclass of `AppFailure` from its feature's `domain/…_failure.dart`. The classes are `sealed`, so a `switch` must handle every case. | One error type for screens. `try`/`catch` is plain Dart that students already know. |
| Unexpected exception inside an implementation (SDK error, `SocketException`, JSON error) | The implementation **catches it at its boundary** and rethrows the matching `…UnavailableFailure(detail: e.toString())`. A raw SDK exception never leaves `data/`. | Screens never import `supabase_flutter` or `dart:io` types. |
| "No result" that is part of normal use | **Returned, not thrown**: `currentUser` / `restoreSession()` give `null`; `DraftRepository.get` gives `null`; `AiDraftService` returns `AiDraftResult.unavailable(...)` / `.invalid(...)` and **never throws** (FR-42: the manual form must always open). | Normal outcomes are not errors. |
| Controller | Catches `AppFailure` (or the specific sealed type), stores it in a field (e.g. `AppFailure? lastFailure`), sets `isBusy = false`, calls `notifyListeners()`. It does not rethrow to the widget. | The screen only renders state. |
| Screen | Turns `failure.code` (or the sealed subtype / `PermissionFieldErrorCode`) into a **localised** message from the ARB files. It never shows `detail`. | `detail` is developer information (NFR-16 messages say what happened and what to do). |
| Logging | `detail` may be printed with `debugPrint` in debug builds. Never log passwords, tokens or the AI input text (NFR-05, NFR-21). | Privacy. |

Failure codes are stable strings: `auth-invalid-credentials`, `auth-email-already-registered`,
`auth-invalid-email`, `auth-weak-password`, `auth-invalid-full-name`, `auth-unavailable`,
`gates-unavailable`, `draft-not-found`, `draft-storage`, `permission-invalid`,
`permission-not-allowed`, `permission-unavailable`. Tests assert on the
type or the code, never on a message.

Controller example (shape only, for LIO-8):

```text
Future<void> signIn(String email, String password) async {
  isBusy = true; lastFailure = null; notifyListeners();
  try {
    await authRepository.signInWithEmailAndPassword(email: email, password: password);
  } on AuthFailure catch (failure) {
    lastFailure = failure;               // screen shows a localised message for failure.code
  } finally {
    isBusy = false; notifyListeners();
  }
}
```

---

## 5. Composition root and `BackendKind`

`lib/app/dependencies.dart` (PR #7) is the only file that names implementations. After LIO-8,
LIO-9 and LIO-19 it grows to this shape. It is illustrative: the exact constructor parameters of
the implementation classes belong to those tasks.

```text
factory AppDependencies.create({AppConfig? config, AiProviderConfig? aiConfig}) {
  final appConfig = config ?? AppConfig.fromEnvironment();
  final ai = aiConfig ?? const EnvironmentAiProviderConfig();
  final prefs = /* SharedPreferencesAsync() */;
  // AI does not depend on BackendKind: Gemini (if a key exists) with the local parser behind it.
  final aiDraftService = FallbackAiDraftService(
    primary: GeminiDraftService(config: ai),          // no key → notConfigured, no network call
    fallback: LocalRuleBasedDraftService(),
  );
  final drafts = LocalDraftRepository(prefs);         // drafts are always on-device
  switch (appConfig.backendKind) {
    case BackendKind.local:
      final auth = LocalAuthRepository(seed: LocalSeed.demo, store: LocalAuthStore(prefs));
      return AppDependencies(
        config: appConfig,
        authRepository: auth,
        gateRepository: LocalGateRepository(seed: LocalSeed.demo),
        aiDraftService: aiDraftService,
        draftRepository: drafts,
        session: SessionController(authRepository: auth),
      );
    // case BackendKind.supabase:   ← added later by the backend implementer (§8); no screen changes
  }
}
```

- `main()` awaits `authRepository.restoreSession()` before `runApp`, or `SessionController` shows a
  splash until it completes, so a signed-in user never sees the sign-in screen flash.
- Fields of `AppDependencies` are typed with the **interfaces** (`AuthRepository`,
  `GateRepository`, `AiDraftService`, `DraftRepository`), never with the implementation classes.
- `PortaApp` registers them with `provider`, and controllers get them through their constructor,
  so they stay testable with fakes. Tests build `AppDependencies(...)` directly (PR #7 does this already).
- `BackendKind` is read from `--dart-define=PORTA_BACKEND=local` once a second kind exists. **The
  default stays `local`**, and without `GEMINI_API_KEY` the app uses the offline parser. A fresh clone
  therefore runs with no keys and no network.
- `PermissionRepository` is wired by the P-F02 owners when they build P-F02.

---

## 6. The `local` backend and seeded demo data

The `local` backend is a set of in-memory classes. It needs **no network, no account and no key**
(D-38), and it behaves deterministically, so tests can rely on it.

**One seed object.** `lib/core/local_seed/local_seed.dart` (pure Dart, created with the first
`Local…` repository) holds the demo data that all local implementations share:

| Seed item | Value | Source |
|---|---|---|
| Community | `id: 'community-demo'`, name "Demo community", `timeZone: 'Asia/Jerusalem'` | E-01, one seeded community (P-F01 §7.2) |
| Gate | `id: 'gate-main'`, name "Main gate", `isActive: true` | E-03, one gate (FR-04 seed) |
| Approved resident | `id: 'user-resident'`, "Dana Demo", `resident@porta.local`, `role: resident`, `approved` | P-F01 §7.2 |
| Administrator | `id: 'user-admin'`, "Avi Admin", `admin@porta.local`, `role: admin`, `approved` | P-F01 §7.2 |
| Demo password (both users) | `porta-demo` | Local fake only, see below |

Rules for the seed:

- The `.local` domain and the shared demo password are **not secrets**. They exist only in the
  in-memory backend, which has no data worth protecting. They are shown on the sign-in screen in
  debug builds only. **They must never be used as real accounts.** Supabase demo users get
  different passwords, which are kept out of the repository (§8).
- Users that are pending, rejected or removed are not seeded in Sprint 01 (P-F01 §7.2). Tests that
  need them build their own seed.
- **Session persistence and sign-up.** `LocalAuthRepository` keeps two things through
  `LocalAuthStore` (`shared_preferences`, free; tests use an in-memory map):
  1. the signed-in **user ID** (the "session"), read by `restoreSession()`;
  2. accounts created with sign-up: profile fields and a **salted SHA-256 password hash**
     (`package:crypto`, free), **never the password itself**.

  This is a demo mechanism with no real security, because a device's preferences are readable on
  a rooted phone. The real backend replaces it (§8). An unknown or unreadable stored ID gives
  `null` (fail closed). Seeded users are always present and cannot be registered again
  (`EmailAlreadyRegisteredFailure`).
- **Drafts.** `LocalDraftRepository` stores the list of `PermissionDraft`s as one JSON string in
  `shared_preferences`, keyed per user. The JSON mapping lives in `data/local/`, not in `domain/`.
  Drafts survive restarts. `sourceText` is the resident's own text kept on their own device. It is
  never uploaded except to the AI engine when a draft is created.
- If the P-F02 owners build a `LocalPermissionRepository`, the recommended shape is a `Map` keyed
  by `(residentId, clientRequestId)` for idempotency. It runs `validateNewOneTimePermission` and
  the role check **as if it were the server**.
- `LocalRuleBasedDraftService` is deterministic: the same `text`, `locale`, `now` and gates
  always give the same result. Tests use a fake primary engine that returns each
  `AiUnavailableReason`, to test `FallbackAiDraftService` and the manual fallback (FR-42). The `timeZone` argument is
  accepted, but Sprint 01 assumes the device is in the community zone (pure Dart has no time
  zone database). The Sprint 3 proxy resolves dates on the server.

---

## 7. What must move to the trusted backend

`AGENTS.md` §7 and NFR-04: the client is never the authority. In Sprint 01 the `local` classes
*imitate* the server inside the app, which is acceptable only because there is no server yet.
When a real backend exists, each item below **must** be enforced there. The client copy stays
only for fast feedback.

| Logic | Sprint 01 (local) | With the real backend (required) |
|---|---|---|
| Who the user is, role, membership (FR-03); sign-up rules (FR-01) | `LocalAuthRepository` (seed + local accounts) | Supabase Auth JWT; RLS policies and functions read `auth.uid()` and the `users` row. The client never sends `residentId`. |
| Permission validation (FR-06/07) | `validateNewOneTimePermission` and the draft sanitiser in the app | The same rules in the database function / RPC that inserts the permission; the app's copy is advisory. |
| Owner, community, `usedOpenings`, `storedStatus`, timestamps | Set by `LocalPermissionRepository` | Set by the server only. RLS **denies** client writes to counters and status (NFR-04). |
| Idempotency of `createRequestId` | `Map` lookup | Unique constraint `(resident_id, create_request_id)`. The insert returns the existing row on conflict. |
| Opening counters, gate-open decision, rate limits (FR-08, Diagram 3, NFR-06/07) | Not in Sprint 01 | One transactional database function (D-34). Never in the app. |
| Invitation tokens (NFR-05) | Not in Sprint 01 | Generated and digested on the server (≥ 128-bit CSPRNG). The app never creates or sees a token except the owner's link. |
| Derived status (FR-13, NFR-12) | May be computed for display from the device clock | Computed with the **server** clock for every decision. |
| AI draft: key, caps, sanitising, schema check (NFR-21) | **Interim (D-48): the Gemini key is in the app build** via `--dart-define`; the app does the schema check, the 8 s timeout and the sanitiser. There is no per-user cap. Local parser as fallback | Edge Function proxy holds the key, checks "approved resident", reserves quota atomically (E-13), times out after 8 s, checks the schema. The server re-validates the confirmed draft like manual input. |

---

## 8. Mapping to Supabase (for B)

D-34 (Supabase Free) is still **Proposed** (Q-09). This section says *how* it would plug in, so
the contracts do not have to change later. It does **not** approve Supabase. No Supabase project,
key or package is added in Sprint 01.

| Contract | Supabase implementation (`data/supabase/`) | Notes |
|---|---|---|
| `AuthRepository.signUpWithEmailAndPassword` | `supabase.auth.signUp(email:, password:, data: {'full_name': …})`, plus a trigger that inserts the `users` row (role `RESIDENT`, membership `NONE`) | Map "user already registered" → `EmailAlreadyRegisteredFailure`, the weak-password error → `WeakPasswordFailure`. Email confirmation settings are B's decision (free tier). |
| `AuthRepository.signInWithEmailAndPassword` | `supabase.auth.signInWithPassword(email:, password:)`, then read the `users` row for role and membership → `AppUser` | Map `AuthException` with invalid-credentials status → `InvalidCredentialsFailure`. Map network and timeout errors → `AuthUnavailableFailure`. |
| `restoreSession()` / `currentUser` | `supabase.auth.currentSession` (restored by the SDK from secure storage) + `users` row; `null` if either is missing | Supabase persists the session itself (secure storage per NFR-08). `LocalAuthStore` is not used. |
| `authStateChanges()` | `supabase.auth.onAuthStateChange` mapped to `AppUser?` | Emit the current value first, as the contract requires. |
| `signOut()` | `supabase.auth.signOut()` in a `try`; always completes | Also deletes the device push token (NFR-08) once push exists. |
| `GateRepository.listActiveGates(communityId:)` | `select` from `gates` where `community_id` and `is_active` (RLS limits rows to the caller's community) | |
| `createOneTimePermission` | `rpc('create_one_time_permission', params: {...input, client_request_id})` | The function validates FR-06, sets owner, community and counters from `auth.uid()`, and is idempotent on `(resident_id, create_request_id)`. Validation errors come back as field codes → `PermissionValidationFailure`. |
| `listMyPermissions()` | `select` from `permissions` where `resident_id = auth.uid()` (RLS) order by `created_at desc` | |
| `AiDraftService.createDraft` | `functions.invoke('ai-draft', body: {...})` → `ProxyAiDraftService`, which replaces `GeminiDraftService` as the primary engine | The Edge Function holds the Gemini key. Every error or timeout → `AiDraftResult.unavailable(...)`. After that, the app no longer contains a key (NFR-21). |
| `DraftRepository` | Stays local (`LocalDraftRepository`) | Drafts are device-only by design. No table needed. |

Naming: Dart `camelCase` fields ↔ Postgres `snake_case` columns (`validFrom` ↔ `valid_from`);
enums are stored as the upper-case PRD values (`ONE_TIME`, `ACTIVE`, `FORM`, `AI_DRAFT`), with the
mapping in one `…_mapper.dart` per feature inside `data/supabase/`. Timestamps are `timestamptz`
and are converted to UTC `DateTime`.

What B adds, in order: the `supabase_flutter` dependency (free) → `BackendKind.supabase` →
`data/supabase/` classes and their tests (with a faked client) → one new `case` in
`dependencies.dart`. The Supabase URL and the **anon** key come from `--dart-define` and are never
committed. The service-role key never goes into the app (NFR-08).

---

## 9. Deviations from the CEO baseline and from the feature PRDs

| Item | Baseline / PRD said | This document | Reason |
|---|---|---|---|
| Auth session object | P-F01 §11.2: `AuthSession` | `AppUser` | The task names `AppUser`/role. One object is simpler, and Sprint 01 needs no token in the UI. |
| `AuthRepository` names | P-F01 §11.2: `signIn`, `currentSession`, `sessionChanges` | `signInWithEmailAndPassword`, `currentUser` + `restoreSession()`, `authStateChanges` | Clearer names that match Supabase/Firebase vocabulary, so B's mapping is obvious. |
| Sign-up in Sprint 01 | P-F01 §7.2: sign-up is Sprint 2 | `signUpWithEmailAndPassword` in the contract and the local implementation | Lior's scope change (14 Dec). Joining a community with a code stays Sprint 2, so new users have `MembershipStatus.none`. |
| AI result shape | P-F06 §11.2: `Draft` or `Unavailable(reason)` | `AiDraftResult` with `status` ok / unavailable / invalid; flags and source on the result | The task asked for these three statuses. One class with named constructors is easier to explain than a sealed hierarchy. `invalid` covers empty or too-long input (FR-35). |
| AI inputs | P-F06 §11.2: `referenceDate` | `now` (instant) + `locale` | The task asked for `now` and `locale`. "Today" is derived from `now` and `timeZone`. |
| Gates | Not in the task list | `community/` feature with `GateRepository` | F06 needs gate names but must not depend on P-F02 (scope change). Gates are read-only (FR-04). |
| F06 flow | P-F06 §7.2: draft opens in S-03 and is saved as a permission | F06 stores drafts with `DraftRepository`. Turning a draft into a permission is P-F02 integration | Lior's scope change (14 Dec): F06 must not need `PermissionRepository` or S-03. |
| AI provider | P-F06 §7.2: local parser only in Sprint 01; provider via backend proxy (Q-04) | `GeminiDraftService` primary (key via `--dart-define`), local parser fallback | Lior's scope change (14 Dec). Interim client-side key, see D-48 and §7. |
| `PermissionDraft` name | Revision 1: P-F02 create input | Now the F06 draft entity; P-F02 input is `NewOneTimePermission` | The scope change asks for a `PermissionDraft` entity that F02 consumes later. |
| Recurring permissions | E-04 `startDate`/`endDate`, E-06 | Not in the Sprint 01 entity | Sprint 01 creates one-time permissions only. Adding them later is non-breaking (§3.2). |
| Layout, state management, navigation | CEO baseline | **Adopted unchanged**, matching PR #7 | — |
