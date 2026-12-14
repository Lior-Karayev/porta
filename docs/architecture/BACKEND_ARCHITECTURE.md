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

> **Revision 2 (14 Dec, CEO scope change from Lior).** Auth gains sign-up and session restore.
> F06 gains `DraftRepository` and a Gemini + local fallback, and no longer depends on P-F02. Gates
> and limits move to shared places. P-F02's create input is renamed `NewOneTimePermission`, so the
> name `PermissionDraft` now means the F06 draft that P-F02 consumes later. If you copied
> revision 1, replace it.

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

Who implements what:

| Contract | Sprint 01 implementation | Later implementation | Task |
|---|---|---|---|
| `AuthRepository` | `LocalAuthRepository` (`auth/data/local/`) | `data/supabase/` (Q-09) | LIO-8 |
| `GateRepository` | `LocalGateRepository` (`community/data/local/`, reads the seed) | `data/supabase/` | LIO-8 (seed) |
| `AiDraftService` | `GeminiDraftService` (`ai_draft/data/gemini/`, primary) + `LocalRuleBasedDraftService` (`ai_draft/data/local/`, fallback), combined by `FallbackAiDraftService` | `ProxyAiDraftService` (backend proxy, NFR-21) | LIO-19 (Gemini), LIO-9 (local, composite wiring) |
| `DraftRepository` | `LocalDraftRepository` (`ai_draft/data/local/`, `shared_preferences` JSON) | stays local | LIO-9 |
| `PermissionRepository` | — (P-F02, owned by Daniel/Avishag; proposal only) | `data/supabase/` | P-F02 owners |

### 3.1 Shared core

```dart
// lib/core/config/ai_provider_config.dart

/// Settings for the external AI provider, read at build time.
///
/// It is an interface so tests can pass a fake with or without a key.
abstract interface class AiProviderConfig {
  /// The Gemini API key, or `null` when none was given.
  ///
  /// With no key, `GeminiDraftService` returns "not configured" and the app
  /// uses the local parser. Never print or log this value.
  String? get geminiApiKey;
}

/// Reads [AiProviderConfig] from `--dart-define` flags.
///
/// Run with `--dart-define=GEMINI_API_KEY=...` (or
/// `--dart-define-from-file=config/local.json`, which must be listed in `.gitignore`). The key
/// is never written in the repository.
class EnvironmentAiProviderConfig implements AiProviderConfig {
  /// Creates the configuration.
  const EnvironmentAiProviderConfig();

  static const String _geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

  @override
  String? get geminiApiKey => _geminiApiKey.isEmpty ? null : _geminiApiKey;

  @override
  String toString() =>
      'EnvironmentAiProviderConfig(geminiApiKey: '
      '${_geminiApiKey.isEmpty ? 'absent' : 'present'})';
}
```

```dart
// lib/core/rules/permission_limits.dart

/// The FR-06 and FR-07 limits, in one place.
///
/// P-F06 (draft sanitiser) and P-F02 (form and validation) both read these,
/// so neither depends on the other. The backend enforces the same numbers
/// independently (§7).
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
/// (32 hex characters, 128 bits).
///
/// Used for local draft IDs and for idempotent create requests. It is not a
/// secret.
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

/// The signed-in user as the app sees them (a subset of E-02).
///
/// Credentials are never part of this object: the authentication service
/// keeps them (E-02 notes).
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

  /// Stable user ID issued by the backend (a UUID with Supabase).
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

  /// Whether this user may use resident features (FR-03, NFR-21).
  ///
  /// For showing the right screens only. The backend checks the same rule
  /// again on every request.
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
  String toString() =>
      'AppUser($id, $email, ${role.name}, '
      '${membershipStatus.name})';
}
```

```dart
// lib/features/auth/domain/auth_rules.dart

/// The FR-01 account rules that the sign-up form checks before calling
/// `AuthRepository`. The repository (and later the backend) checks them again.
abstract final class AuthRules {
  /// Shortest allowed password (FR-01).
  static const int minPasswordLength = 8;

  /// Longest allowed full name, in characters, after trimming.
  static const int fullNameMaxLength = 80;

  static final RegExp _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Whether [email] looks like an email address (`name@domain.tld`).
  ///
  /// A shape check only: it cannot tell whether the address exists.
  static bool isPlausibleEmail(String email) =>
      _emailShape.hasMatch(email.trim());
}
```

```dart
// lib/features/auth/domain/auth_failure.dart
import '../../../core/errors/app_failure.dart';

/// An expected authentication failure.
///
/// `sealed` means these are the only kinds, so a `switch` over an
/// [AuthFailure] must handle every one of them.
sealed class AuthFailure extends AppFailure {
  /// Creates an authentication failure with a stable [code].
  const AuthFailure(super.code, {super.detail});
}

/// Sign-in: the email or password is wrong, or the account does not exist.
///
/// It never says which of the two was wrong (P-F01 §11.2).
final class InvalidCredentialsFailure extends AuthFailure {
  /// Creates the failure.
  const InvalidCredentialsFailure() : super('auth-invalid-credentials');
}

/// Sign-up: an account with this email already exists.
final class EmailAlreadyRegisteredFailure extends AuthFailure {
  /// Creates the failure.
  const EmailAlreadyRegisteredFailure()
    : super('auth-email-already-registered');
}

/// Sign-up: the email address is not valid.
final class InvalidEmailFailure extends AuthFailure {
  /// Creates the failure.
  const InvalidEmailFailure() : super('auth-invalid-email');
}

/// Sign-up: the password is too short or otherwise too weak (FR-01).
final class WeakPasswordFailure extends AuthFailure {
  /// Creates the failure.
  const WeakPasswordFailure() : super('auth-weak-password');
}

/// Sign-up: the full name is empty or longer than allowed.
final class InvalidFullNameFailure extends AuthFailure {
  /// Creates the failure.
  const InvalidFullNameFailure() : super('auth-invalid-full-name');
}

/// The authentication service cannot be reached or did not answer in time.
final class AuthUnavailableFailure extends AuthFailure {
  /// Creates the failure; [detail] is for developers only.
  const AuthUnavailableFailure({super.detail}) : super('auth-unavailable');
}
```

```dart
// lib/features/auth/domain/auth_repository.dart
import 'app_user.dart';
import 'auth_failure.dart';

/// Registers users, signs them in and out, and reports who is signed in.
///
/// Screens and controllers use only this interface. Sprint 01 uses
/// `LocalAuthRepository` (seeded demo users plus local sign-up, no network).
/// A backend implementation can replace it later without changing screens.
abstract interface class AuthRepository {
  /// The user signed in right now, or `null`. Reads memory only.
  ///
  /// It is `null` until [restoreSession] has finished.
  AppUser? get currentUser;

  /// Restores the session saved on this device, if any, and returns the user.
  ///
  /// Call it once at app start, before the first route is chosen. This is
  /// what keeps a user signed in across restarts (FR-01). Never throws: a
  /// missing, unreadable or expired session returns `null` (fail closed).
  Future<AppUser?> restoreSession();

  /// A stream of the signed-in user, `null` meaning signed out.
  ///
  /// A new listener first receives [currentUser], then one event per change
  /// (sign-up, sign-in, sign-out, session expiry). The route guard listens
  /// to it through `SessionController`.
  Stream<AppUser?> authStateChanges();

  /// Creates an account and signs the new user in (FR-01).
  ///
  /// The new user is a [UserRole.resident] with [MembershipStatus.none] and
  /// no community, until they join one with a code (FR-02, Sprint 2).
  ///
  /// Throws [InvalidFullNameFailure], [InvalidEmailFailure],
  /// [WeakPasswordFailure], [EmailAlreadyRegisteredFailure] or
  /// [AuthUnavailableFailure].
  Future<AppUser> signUpWithEmailAndPassword({
    required String fullName,
    required String email,
    required String password,
  });

  /// Signs in with [email] and [password] and returns the signed-in user.
  ///
  /// The session is saved, so the user stays signed in after a restart until
  /// they sign out (FR-01).
  ///
  /// Throws [InvalidCredentialsFailure] or [AuthUnavailableFailure].
  Future<AppUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  /// Signs out and removes the saved session on this device (NFR-08).
  ///
  /// Never throws: the local session is always cleared.
  Future<void> signOut();
}
```

### 3.3 Community gates (shared, read-only)

Both P-F06 (gate names for the AI) and P-F02 (the form) need the community's gates, and neither
may depend on the other. So gates live in a small shared read model.

```dart
// lib/features/community/domain/gate.dart

/// A simulated community gate (a subset of E-03).
///
/// Gates are created by the team's setup script (FR-04); the app only reads
/// them. The simulated OPEN/CLOSED state belongs to P-F04 and is not here.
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
  /// The active gates of [communityId], sorted by name.
  ///
  /// Returns an empty list for an unknown community. Throws an `AppFailure`
  /// with code `gates-unavailable` if the data cannot be read.
  Future<List<Gate>> listActiveGates({required String communityId});
}
```

### 3.4 AI draft and drafts (P-F06: LIO-9, LIO-19)

P-F06 is **independent of P-F02**. It produces and stores drafts. It never calls
`PermissionRepository` and never opens S-03. Turning a `PermissionDraft` into a real permission
is P-F02 integration work (Daniel/Avishag), done later.

```dart
// lib/features/ai_draft/domain/permission_draft.dart

/// One-time or recurring, as far as the draft knows.
///
/// P-F06's own enum, so P-F06 does not depend on P-F02. P-F02 maps it to its
/// own permission type when it consumes a draft.
enum DraftPermissionType {
  /// Valid between two date-times (FR-06).
  oneTime,

  /// Valid on chosen weekdays and hours in a date range (FR-07).
  recurring,
}

/// A field of a draft that can be flagged "please choose".
enum DraftField {
  /// [PermissionDraftFields.type].
  type,

  /// [PermissionDraftFields.guestName].
  guestName,

  /// [PermissionDraftFields.gateName].
  gate,

  /// [PermissionDraftFields.validFrom].
  validFrom,

  /// [PermissionDraftFields.validUntil].
  validUntil,

  /// [PermissionDraftFields.startDate].
  startDate,

  /// [PermissionDraftFields.endDate].
  endDate,

  /// [PermissionDraftFields.daysOfWeek].
  daysOfWeek,

  /// [PermissionDraftFields.startTime].
  startTime,

  /// [PermissionDraftFields.endTime].
  endTime,

  /// [PermissionDraftFields.maxOpenings].
  maxOpenings,
}

/// Why a draft field is empty.
enum DraftFlagReason {
  /// The text did not say (the UI shows "please choose").
  undetermined,

  /// The text gave a value outside the FR-06/FR-07 limits; it was cleared.
  outOfRange,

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

/// Which engine (or person) produced a draft's content.
enum DraftSource {
  /// The Gemini free-tier service.
  gemini,

  /// The offline rule-based parser.
  localRules,

  /// Typed or edited by the resident.
  manual,
}

/// The content of a permission draft (Master PRD §11.4 output).
///
/// Every field is nullable: `null` means "not determined yet". Date-times are
/// **wall-clock values in the community time zone** (`isUtc == false`).
class PermissionDraftFields {
  /// Creates draft content. Omitted fields are undetermined.
  const PermissionDraftFields({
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
}

/// A saved permission draft (P-F06), kept on this device by
/// `DraftRepository`.
///
/// This is the object P-F02 consumes later to pre-fill its creation form.
/// Nothing in a draft is a permission: no gate opens because of it.
class PermissionDraft {
  /// Creates a draft. Normally only a `DraftRepository` calls this.
  const PermissionDraft({
    required this.id,
    required this.ownerUserId,
    required this.fields,
    required this.flags,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
    this.sourceText,
  });

  /// Stable local ID.
  final String id;

  /// The user who created the draft. Drafts are listed per user.
  final String ownerUserId;

  /// The draft's content.
  final PermissionDraftFields fields;

  /// Fields that still need the resident's choice.
  final List<DraftFlag> flags;

  /// Which engine produced the content (or [DraftSource.manual]).
  final DraftSource source;

  /// The resident's original words, kept on this device only, or `null`.
  final String? sourceText;

  /// When the draft was first saved.
  final DateTime createdAt;

  /// When the draft was last saved.
  final DateTime updatedAt;

  /// Whether no field is flagged any more.
  bool get isComplete => flags.isEmpty;

  /// Returns a copy with new [fields], [flags] and/or [source]. The
  /// repository sets [updatedAt] when it saves the copy.
  PermissionDraft copyWith({
    PermissionDraftFields? fields,
    List<DraftFlag>? flags,
    DraftSource? source,
  }) {
    return PermissionDraft(
      id: id,
      ownerUserId: ownerUserId,
      fields: fields ?? this.fields,
      flags: flags ?? this.flags,
      source: source ?? this.source,
      sourceText: sourceText,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
```

```dart
// lib/features/ai_draft/domain/ai_draft_result.dart
import 'permission_draft.dart';

/// The outcome of `AiDraftService.createDraft`.
enum AiDraftStatus {
  /// Draft content was produced (some fields may be flagged).
  ok,

  /// No draft: this engine cannot help now. The caller falls back to the
  /// next engine or to manual entry, with the text kept (FR-42).
  unavailable,

  /// No draft: the input text itself is not acceptable.
  invalid,
}

/// Why an engine is unavailable. Each maps to a short message (AC-13.2,
/// AC-13.5).
enum AiUnavailableReason {
  /// No API key or no approved provider (Gemini without a key).
  notConfigured,

  /// No answer within 8 seconds.
  timeout,

  /// The provider's free quota or rate limit is used up (e.g. HTTP 429).
  quota,

  /// No network connection, or the provider could not be reached.
  network,

  /// The provider's free offer or API changed; AI is switched off.
  providerChanged,

  /// The provider answered, but not with valid draft JSON (schema check).
  invalidOutput,

  /// Porta's own per-user or project daily cap is reached (E-13, later).
  dailyLimitReached,

  /// The text was understood as nothing at all ("couldn't understand").
  notUnderstood,

  /// Any other error.
  error,
}

/// Why the input text was rejected before any parsing.
enum AiInvalidReason {
  /// The text is empty or only spaces.
  empty,

  /// The text is longer than `AiDraftService.maxTextLength`.
  tooLong,
}

/// The result of asking for a draft. Exactly one of three shapes:
///
/// - [AiDraftStatus.ok]: [fields], [flags] and [source] are set;
/// - [AiDraftStatus.unavailable]: [unavailableReason] is set;
/// - [AiDraftStatus.invalid]: [invalidReason] is set.
class AiDraftResult {
  /// Draft content from [source], with its [flags] (possibly empty).
  ///
  /// [primaryUnavailableReason] is set by `FallbackAiDraftService` when the
  /// primary engine was unavailable and the fallback produced this result,
  /// so the UI can say "made offline".
  const AiDraftResult.ok(
    PermissionDraftFields this.fields, {
    required DraftSource this.source,
    this.flags = const [],
    this.primaryUnavailableReason,
  }) : status = AiDraftStatus.ok,
       unavailableReason = null,
       invalidReason = null;

  /// This engine cannot help now.
  const AiDraftResult.unavailable(AiUnavailableReason this.unavailableReason)
    : status = AiDraftStatus.unavailable,
      fields = null,
      source = null,
      flags = const [],
      primaryUnavailableReason = null,
      invalidReason = null;

  /// The input text is not acceptable.
  const AiDraftResult.invalid(AiInvalidReason this.invalidReason)
    : status = AiDraftStatus.invalid,
      fields = null,
      source = null,
      flags = const [],
      primaryUnavailableReason = null,
      unavailableReason = null;

  /// Which of the three shapes this is.
  final AiDraftStatus status;

  /// The draft content, when [status] is [AiDraftStatus.ok].
  final PermissionDraftFields? fields;

  /// The engine that produced [fields], when [status] is ok.
  final DraftSource? source;

  /// Fields left empty, with the reason. Empty unless [status] is ok.
  final List<DraftFlag> flags;

  /// Set when [status] is [AiDraftStatus.unavailable].
  final AiUnavailableReason? unavailableReason;

  /// Set on an ok result that came from a fallback engine: why the primary
  /// engine could not help.
  final AiUnavailableReason? primaryUnavailableReason;

  /// Set when [status] is [AiDraftStatus.invalid].
  final AiInvalidReason? invalidReason;
}
```

```dart
// lib/features/ai_draft/domain/ai_draft_service.dart
import 'ai_draft_result.dart';

/// Turns a resident's free text into draft content (P-F06).
///
/// Implementations: `GeminiDraftService` (Gemini free tier, LIO-19),
/// `LocalRuleBasedDraftService` (offline parser, LIO-9), and
/// `FallbackAiDraftService`, which tries one and then the other. Later, a
/// backend proxy implementation replaces the direct Gemini call (NFR-21).
abstract interface class AiDraftService {
  /// Longest accepted input, in characters (FR-35).
  static const int maxTextLength = 300;

  /// Reads [text] and returns draft content, or the reason there is none.
  ///
  /// - [text]: the resident's words, Hebrew or English, at most
  ///   [maxTextLength] characters. Treated as untrusted data.
  /// - [locale]: the app language, `'he'` or `'en'`.
  /// - [now]: the current instant, used to resolve "today" and "tomorrow".
  /// - [timeZone]: the community's IANA time zone, e.g. `'Asia/Jerusalem'`.
  /// - [activeGateNames]: names of the active gates of the resident's own
  ///   community. A gate is filled only if the text matches exactly one.
  ///
  /// Never throws. Empty or too-long text returns [AiDraftStatus.invalid].
  /// Any failure, timeout, quota or missing key returns
  /// [AiDraftStatus.unavailable], so manual entry is always possible (FR-42).
  Future<AiDraftResult> createDraft({
    required String text,
    required String locale,
    required DateTime now,
    required String timeZone,
    required List<String> activeGateNames,
  });
}
```

```dart
// lib/features/ai_draft/domain/fallback_ai_draft_service.dart
import 'ai_draft_result.dart';
import 'ai_draft_service.dart';

/// Tries a `primary` engine and, if it is unavailable, a `fallback` engine.
///
/// The composition root wires `GeminiDraftService` as primary and
/// `LocalRuleBasedDraftService` as fallback. Without a Gemini key, the
/// primary answers [AiUnavailableReason.notConfigured] at once, so the local
/// parser is used.
///
/// Rules:
/// - primary ok or invalid → returned as is (invalid input stays invalid);
/// - primary unavailable → fallback is asked;
/// - fallback ok → returned, with [AiDraftResult.primaryUnavailableReason];
/// - fallback not ok → the fallback's result is returned.
class FallbackAiDraftService implements AiDraftService {
  /// Creates the composite.
  FallbackAiDraftService({
    required AiDraftService primary,
    required AiDraftService fallback,
  }) : _primary = primary,
       _fallback = fallback;

  final AiDraftService _primary;
  final AiDraftService _fallback;

  @override
  Future<AiDraftResult> createDraft({
    required String text,
    required String locale,
    required DateTime now,
    required String timeZone,
    required List<String> activeGateNames,
  }) async {
    AiDraftResult first;
    try {
      first = await _primary.createDraft(
        text: text,
        locale: locale,
        now: now,
        timeZone: timeZone,
        activeGateNames: activeGateNames,
      );
    } catch (_) {
      // The contract says engines never throw; this keeps FR-42 safe anyway.
      first = const AiDraftResult.unavailable(AiUnavailableReason.error);
    }
    if (first.status != AiDraftStatus.unavailable) return first;

    AiDraftResult second;
    try {
      second = await _fallback.createDraft(
        text: text,
        locale: locale,
        now: now,
        timeZone: timeZone,
        activeGateNames: activeGateNames,
      );
    } catch (_) {
      second = const AiDraftResult.unavailable(AiUnavailableReason.error);
    }
    if (second.status != AiDraftStatus.ok) return second;

    return AiDraftResult.ok(
      second.fields!,
      source: second.source!,
      flags: second.flags,
      primaryUnavailableReason: first.unavailableReason,
    );
  }
}
```

```dart
// lib/features/ai_draft/domain/draft_failure.dart
import '../../../core/errors/app_failure.dart';

/// An expected failure from `DraftRepository`.
sealed class DraftFailure extends AppFailure {
  /// Creates a draft failure with a stable [code].
  const DraftFailure(super.code, {super.detail});
}

/// No draft with this ID exists (for example, it was deleted).
final class DraftNotFoundFailure extends DraftFailure {
  /// Creates the failure.
  const DraftNotFoundFailure() : super('draft-not-found');
}

/// The device storage could not be read or written.
final class DraftStorageFailure extends DraftFailure {
  /// Creates the failure; [detail] is for developers only.
  const DraftStorageFailure({super.detail}) : super('draft-storage');
}
```

```dart
// lib/features/ai_draft/domain/draft_repository.dart
import 'draft_failure.dart';
import 'permission_draft.dart';

/// Saves permission drafts on this device (P-F06).
///
/// Sprint 01 implementation: `LocalDraftRepository` (JSON in
/// `shared_preferences`). Drafts never leave the device and are not
/// permissions.
abstract interface class DraftRepository {
  /// Saves a new draft for [ownerUserId] and returns it with its ID and
  /// timestamps.
  ///
  /// Throws [DraftStorageFailure].
  Future<PermissionDraft> create({
    required String ownerUserId,
    required PermissionDraftFields fields,
    required DraftSource source,
    List<DraftFlag> flags = const [],
    String? sourceText,
  });

  /// Saves changes to an existing draft (same [PermissionDraft.id]) and
  /// returns it with a new `updatedAt`.
  ///
  /// Throws [DraftNotFoundFailure] or [DraftStorageFailure].
  Future<PermissionDraft> update(PermissionDraft draft);

  /// The draft with [id], or `null` if there is none.
  ///
  /// Throws [DraftStorageFailure].
  Future<PermissionDraft?> get(String id);

  /// All drafts of [ownerUserId], most recently updated first.
  ///
  /// Throws [DraftStorageFailure].
  Future<List<PermissionDraft>> list({required String ownerUserId});

  /// Deletes the draft with [id]. Deleting a missing draft does nothing.
  ///
  /// Throws [DraftStorageFailure].
  Future<void> delete(String id);
}
```

**Draft sanitiser (LIO-9 owns it).** Every `ok` result, whichever engine produced it, passes
through one pure function in `ai_draft/domain/` before it is shown or saved. It clears values
outside `PermissionLimits` and gate names that do not match exactly one entry of
`activeGateNames`, and adds the matching `DraftFlag` (`outOfRange` / `gateNotMatched`). Limits
are enforced by code, never by the model (Master PRD §11.4). Suggested signature:
`AiDraftResult sanitizeAiDraft(AiDraftResult result, {required List<String> activeGateNames})`.

**Gemini specifics (LIO-19).**
- `GeminiDraftService` lives in `ai_draft/data/gemini/` and `implements AiDraftService`. Its constructor takes
  `AiProviderConfig` (and an HTTP client, for tests).
- No key → `unavailable(notConfigured)` without a network call. HTTP 429 → `quota`.
  `SocketException` or no connection → `network`. More than 8 s → `timeout`. JSON that fails the
  strict schema → `invalidOutput`.
- Send the key in the `x-goog-api-key` header, never in the URL. Free tier only; never a paid
  model (D-38). The text sent is the resident's input plus today's date, the time zone and gate
  names, nothing else (§11.4).
- No Gemini type appears in `domain/`.

### 3.5 Permissions (P-F02: proposal for the P-F02 owners)

P-F02 belongs to Daniel and Avishag. Nothing in Sprint 01 P-F06 depends on these contracts. They
are a proposal, so P-F02 can consume `PermissionDraft` and the UI can stay backend-independent.
The P-F02 owners may change them through §4.3 of the integration guide.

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
