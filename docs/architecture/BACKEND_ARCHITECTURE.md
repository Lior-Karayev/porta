# Porta — Provider-independent backend architecture (Sprint 01)

| | |
|---|---|
| Status | **Proposed** (decisions D-39 to D-42, awaiting Lior and the team) |
| Owner of this document | Lior Karayev (C), cross-component contracts (`CONTRIBUTORS.md`) |
| Written by | CTO agent (Paperclip, Lior Co.), task LIO-6 |
| Applies to | The Flutter app (`package:porta`) from Sprint 01 onward |
| Related | Master PRD §11 (E-01…E-13), P-F01 §11.2, P-F06 §11.2, `AGENTS.md` §6–§7, PR #7 (app skeleton) |

**Why this exists.** Sprint 01 must run with **no network backend and no cost** (D-38): the
backend (Supabase Free, D-34) is still **Proposed** under Q-09. The app therefore talks to
**interfaces**. Sprint 01 provides in-memory (`local`) implementations. Later, Avishag (B)
adds `data/supabase/` implementations of the same interfaces, and the only file that changes
is the composition root, `lib/app/dependencies.dart`. No screen changes.

> **For LIO-8 (auth) and LIO-9 (AI draft):** copy the code in [§3 Contracts](#3-contracts-copy-verbatim)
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
| `domain/` | Entities, enums, value rules (pure functions), **abstract** repository and service interfaces, typed failures | `dart:core`, `dart:async`, `dart:math`, `lib/core/errors/`, other features' `domain/` | `package:flutter`, any backend SDK (`supabase_flutter`, `firebase_*`, `http`…), `data/`, `presentation/` |
| `data/local/` | Sprint 01 in-memory implementations (`Local…`) | `domain/`, `lib/core/`, `dart:*`, small free storage packages (`shared_preferences`) | `presentation/`, backend SDKs |
| `data/supabase/` | **Reserved for B.** Supabase implementations (`Supabase…`) | `domain/`, `lib/core/`, `supabase_flutter` | `presentation/` |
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
    I[[AuthRepository · PermissionRepository · AiDraftService]]
    E[Entities · enums · validation rules · typed failures]
  end
  subgraph data["data/"]
    L["local/ (Sprint 01, in-memory)"]
    SB["supabase/ (reserved for B)"]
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
  ROOT -->|provides interfaces via provider| C
  SB -->|HTTPS| SUPA[(Supabase: Auth · Postgres + RLS · Edge Functions)]
```

Arrows point from the code that imports to the code it depends on. Nothing points into
`presentation/`, and `domain/` points at nothing outside itself and `lib/core/errors/`.

---

## 2. Folder layout

The layout follows the CEO baseline and the app skeleton (PR #7, branch `s01/app-skeleton`).
Files marked **new** are created by the task in the last column.

```text
lib/
  main.dart                                   # runApp(PortaApp(dependencies: AppDependencies.create()))
  app/
    app.dart                                  # PortaApp: MultiProvider + MaterialApp.router
    router.dart                               # go_router routes + redirectForSession
    main_shell.dart                           # bottom navigation shell
    dependencies.dart                         # composition root (§5)
  core/
    config/app_config.dart                    # AppConfig, BackendKind
    errors/app_failure.dart                   # AppFailure (base of all expected failures)
    ids/request_id.dart                       # new · newClientRequestId()              (LIO-6 contract, implemented with P-F02 slice)
    l10n/ · theme/
  features/
    auth/
      domain/app_user.dart                    # new · AppUser, UserRole, MembershipStatus  (LIO-8)
      domain/auth_failure.dart                # new · AuthFailure and subclasses            (LIO-8)
      domain/auth_repository.dart             # new · AuthRepository                        (LIO-8)
      data/local/local_auth_repository.dart   # new · LocalAuthRepository                   (LIO-8)
      data/local/local_session_store.dart     # new · remembers the signed-in user id       (LIO-8)
      data/supabase/                          # reserved for B
      presentation/session_controller.dart    # exists (skeleton); LIO-8 connects it to AuthRepository
      presentation/sign_in_screen.dart        # exists (skeleton)
    home/presentation/home_screen.dart        # exists (skeleton)
    permissions/
      domain/gate.dart                        # new · Gate (E-03 subset)
      domain/permission.dart                  # new · Permission, PermissionDraft, enums (E-04)
      domain/permission_limits.dart           # new · PermissionLimits (FR-06)
      domain/permission_validation.dart       # new · PermissionField, PermissionFieldError, validatePermissionDraft
      domain/permission_failure.dart          # new · PermissionFailure and subclasses
      domain/permission_repository.dart       # new · PermissionRepository
      data/local/local_permission_repository.dart
      data/supabase/                          # reserved for B
      presentation/                           # S-03 form, list on S-02
    ai_draft/
      domain/ai_permission_draft.dart         # new · AiPermissionDraft, AiDraftField, AiDraftFlag (LIO-9)
      domain/ai_draft_result.dart             # new · AiDraftResult, AiDraftStatus, reasons  (LIO-9)
      domain/ai_draft_service.dart            # new · AiDraftService                         (LIO-9)
      data/local/local_rule_based_draft_service.dart                                       (LIO-9)
      data/supabase/                          # Sprint 3: ProxyAiDraftService (calls B's Edge Function)
      presentation/                           # S-13 describe screen, draft review in S-03
  shared/widgets/
test/                                         # mirrors lib/ (test/features/auth/domain/…, etc.)
```

---

## 3. Contracts (copy verbatim)

All code below is pure Dart, compiles with Dart 3.14, and was checked with `dart analyze`
(see the LIO-6 result comment). The one shared dependency is `AppFailure`, which already
exists in the skeleton (PR #7) at `lib/core/errors/app_failure.dart`:

```dart
// lib/core/errors/app_failure.dart (already in PR #7, shown for reference, do not change)
class AppFailure implements Exception {
  const AppFailure(this.code, {this.detail});
  final String code;
  final String? detail;
}
```

### 3.1 Auth (P-F01, LIO-8)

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
/// keeps them, and Porta never stores a password (E-02 notes).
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

  /// Whether this user may use resident features such as creating
  /// permissions and AI drafts (FR-03, NFR-21).
  ///
  /// This is for showing the right screens only. The backend checks the same
  /// rule again on every request (§7 of BACKEND_ARCHITECTURE.md).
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
  String toString() => 'AppUser($id, $email, ${role.name}, '
      '${membershipStatus.name})';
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

/// The email or password is wrong, or the account does not exist.
///
/// It never says which of the two was wrong, so the screen cannot reveal
/// whether an email is registered (P-F01 §11.2).
final class InvalidCredentialsFailure extends AuthFailure {
  /// Creates the failure.
  const InvalidCredentialsFailure()
    : super('auth-invalid-credentials');
}

/// The authentication service cannot be reached or did not answer in time.
final class AuthUnavailableFailure extends AuthFailure {
  /// Creates the failure; [detail] is for developers only.
  const AuthUnavailableFailure({String? detail})
    : super('auth-unavailable', detail: detail);
}
```

```dart
// lib/features/auth/domain/auth_repository.dart
import 'app_user.dart';

/// Signs users in and out and reports who is signed in.
///
/// Screens and controllers use only this interface. Sprint 01 uses
/// `LocalAuthRepository` (seeded demo users, no network). B later adds a
/// Supabase implementation in `data/supabase/` without changing screens.
abstract interface class AuthRepository {
  /// Returns the user signed in right now, or `null` if nobody is.
  ///
  /// Never throws. If a stored session cannot be read or is no longer valid,
  /// the method returns `null` (fail closed), so the app shows sign-in.
  Future<AppUser?> currentUser();

  /// A stream of the signed-in user, `null` meaning signed out.
  ///
  /// A new listener first receives the current value, then one event per
  /// change (sign-in, sign-out, session expiry). The route guard listens to
  /// this through `SessionController`.
  Stream<AppUser?> authStateChanges();

  /// Signs in with [email] and [password] and returns the signed-in user.
  ///
  /// The session is remembered, so the user stays signed in after an app
  /// restart until they sign out (FR-01).
  ///
  /// Throws [InvalidCredentialsFailure] (from `auth_failure.dart`) for a
  /// wrong email or password, and [AuthUnavailableFailure] when the service
  /// cannot be reached. Callers must not call this with an empty field; the
  /// form checks that first (AC-14.10).
  Future<AppUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  /// Signs out and removes the stored session on this device (NFR-08).
  ///
  /// Never throws: the local session is always cleared, even if the backend
  /// cannot be told.
  Future<void> signOut();
}
```

> The DartDoc of `signInWithEmailAndPassword` refers to the failure classes by name. To keep
> `dart doc` links resolving, add `import 'auth_failure.dart';` with
> `// ignore: unused_import` **or** leave the names un-bracketed. Both are acceptable;
> the reference build uses the import.

### 3.2 Permissions (P-F02 Sprint 01 slice: create one-time, list mine)

```dart
// lib/features/permissions/domain/gate.dart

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

  /// Only active gates can be chosen for a new permission.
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
// lib/features/permissions/domain/permission.dart

/// One-time or recurring (E-04 `type`). Sprint 01 creates only [oneTime].
enum PermissionType {
  /// Valid between two instants (FR-06).
  oneTime,

  /// Valid on chosen weekdays and hours in a date range (FR-07, Sprint 2).
  recurring,
}

/// The stored state of a permission (E-04 `storedStatus`).
///
/// The status shown to the user is derived from this, the time window and
/// the counter (FR-13). Only the backend changes it.
enum PermissionStoredStatus {
  /// Not suspended or cancelled.
  active,

  /// Temporarily blocked by the resident (FR-10).
  suspended,

  /// Permanently cancelled by the resident (FR-11).
  cancelled,
}

/// How the permission was created (E-04 `createdVia`), to measure P-F06 use.
enum PermissionCreatedVia {
  /// Filled in by hand in the S-03 form.
  form,

  /// Started from an AI draft and confirmed in S-03 (P-F06).
  aiDraft,
}

/// What a resident fills in to create a one-time permission (FR-06).
///
/// It holds only the fields the resident chooses. Everything else (IDs,
/// owner, community, counters, status, timestamps) is set by the backend.
class PermissionDraft {
  /// Creates a draft. [maxOpenings] defaults to 2 (FR-06: entry and exit).
  const PermissionDraft({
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

  /// The one gate the permission is valid at (D-29). Must be active.
  final String gateId;

  /// Start of the validity window (an instant; shown in the community time
  /// zone).
  final DateTime validFrom;

  /// End of the validity window: after [validFrom], at most 7 days later,
  /// and in the future.
  final DateTime validUntil;

  /// Total number of gate openings allowed, 1–20.
  final int maxOpenings;

  /// Whether the resident wants an entry notification (FR-29, Should).
  final bool notifyOnEntry;

  /// Form or AI draft.
  final PermissionCreatedVia createdVia;
}

/// A guest permission as stored by the backend (E-04).
///
/// The app never changes these fields directly. Counters and status change
/// only through backend operations (NFR-04).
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

  /// Stored state; see [PermissionStoredStatus].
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

E-04 fields `startDate`, `endDate` (recurring local dates) and E-06 `RecurrenceRule` are
**not** in the Sprint 01 entity. Sprint 2 adds them as nullable fields, which is a
non-breaking change because `validFrom`/`validUntil` are already nullable.

```dart
// lib/features/permissions/domain/permission_limits.dart

/// The FR-06 limits for a one-time permission, in one place.
///
/// The form, the AI draft sanitiser and the local repository all read these.
/// The backend enforces the same numbers independently (§7).
abstract final class PermissionLimits {
  /// Longest allowed guest name, in characters, after trimming.
  static const int guestNameMaxLength = 60;

  /// Smallest allowed opening limit.
  static const int minOpenings = 1;

  /// Largest allowed opening limit.
  static const int maxOpenings = 20;

  /// The opening limit the form starts with (entry and exit).
  static const int defaultOpenings = 2;

  /// Longest allowed one-time validity window.
  static const Duration maxOneTimeWindow = Duration(days: 7);
}
```

```dart
// lib/features/permissions/domain/permission_validation.dart
import 'gate.dart';
import 'permission.dart';
import 'permission_limits.dart';

/// A field of [PermissionDraft] that can be invalid.
enum PermissionField {
  /// [PermissionDraft.guestName].
  guestName,

  /// [PermissionDraft.gateId].
  gate,

  /// [PermissionDraft.validFrom].
  validFrom,

  /// [PermissionDraft.validUntil].
  validUntil,

  /// [PermissionDraft.maxOpenings].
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

  /// The window is longer than [PermissionLimits.maxOneTimeWindow].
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

/// Checks [draft] against the FR-06 rules and returns every problem found.
///
/// An empty list means the draft is valid. [now] is the current time, passed
/// in so tests are deterministic. [activeGates] are the active gates of the
/// resident's community.
///
/// This gives the user fast feedback. It is **not** the security check: the
/// backend runs the same rules again before saving (AGENTS.md §7).
List<PermissionFieldError> validatePermissionDraft(
  PermissionDraft draft, {
  required DateTime now,
  required List<Gate> activeGates,
}) {
  final errors = <PermissionFieldError>[];

  final name = draft.guestName.trim();
  if (name.isEmpty) {
    errors.add(const PermissionFieldError(
        PermissionField.guestName, PermissionFieldErrorCode.required));
  } else if (name.length > PermissionLimits.guestNameMaxLength) {
    errors.add(const PermissionFieldError(
        PermissionField.guestName, PermissionFieldErrorCode.tooLong));
  }

  final gateIsActive = activeGates
      .any((gate) => gate.id == draft.gateId && gate.isActive);
  if (draft.gateId.isEmpty) {
    errors.add(const PermissionFieldError(
        PermissionField.gate, PermissionFieldErrorCode.required));
  } else if (!gateIsActive) {
    errors.add(const PermissionFieldError(
        PermissionField.gate, PermissionFieldErrorCode.gateInactive));
  }

  if (!draft.validUntil.isAfter(draft.validFrom)) {
    errors.add(const PermissionFieldError(
        PermissionField.validUntil, PermissionFieldErrorCode.endNotAfterStart));
  } else if (draft.validUntil.difference(draft.validFrom) >
      PermissionLimits.maxOneTimeWindow) {
    errors.add(const PermissionFieldError(
        PermissionField.validUntil, PermissionFieldErrorCode.windowTooLong));
  }
  if (!draft.validUntil.isAfter(now)) {
    errors.add(const PermissionFieldError(
        PermissionField.validUntil, PermissionFieldErrorCode.endInPast));
  }

  if (draft.maxOpenings < PermissionLimits.minOpenings ||
      draft.maxOpenings > PermissionLimits.maxOpenings) {
    errors.add(const PermissionFieldError(
        PermissionField.maxOpenings, PermissionFieldErrorCode.outOfRange));
  }

  return errors;
}
```

```dart
// lib/features/permissions/domain/permission_failure.dart
import '../../../core/errors/app_failure.dart';
import 'permission_validation.dart';

/// An expected failure from [PermissionRepository] (in
/// `permission_repository.dart`).
sealed class PermissionFailure extends AppFailure {
  /// Creates a permission failure with a stable [code].
  const PermissionFailure(super.code, {super.detail});
}

/// The backend rejected the draft. [errors] lists each invalid field.
final class PermissionValidationFailure extends PermissionFailure {
  /// Creates the failure with the field [errors] (never empty).
  const PermissionValidationFailure(this.errors)
    : super('permission-invalid');

  /// What is wrong, field by field.
  final List<PermissionFieldError> errors;
}

/// The signed-in user may not do this (not signed in, or not an approved
/// resident, FR-03).
final class PermissionNotAllowedFailure extends PermissionFailure {
  /// Creates the failure.
  const PermissionNotAllowedFailure() : super('permission-not-allowed');
}

/// The backend cannot be reached. Nothing was saved, and the form keeps the
/// entered data (NFR-14).
final class PermissionUnavailableFailure extends PermissionFailure {
  /// Creates the failure; [detail] is for developers only.
  const PermissionUnavailableFailure({String? detail})
    : super('permission-unavailable', detail: detail);
}
```

```dart
// lib/features/permissions/domain/permission_repository.dart
import 'gate.dart';
import 'permission.dart';

/// Creates and lists the signed-in resident's permissions.
///
/// The implementation knows who is signed in (it is given the
/// `AuthRepository` or uses the backend session). Callers never pass a
/// resident ID: the backend decides who the owner is.
abstract interface class PermissionRepository {
  /// The active gates of the signed-in resident's community, sorted by name.
  ///
  /// Used by the S-03 form and as `activeGateNames` for [AiDraftService].
  /// Throws `PermissionNotAllowedFailure` or `PermissionUnavailableFailure`.
  Future<List<Gate>> listActiveGates();

  /// Creates a one-time permission from [draft] and returns it.
  ///
  /// [clientRequestId] makes the call idempotent: the screen creates one ID
  /// (with `newClientRequestId()`) when the form opens, and sends the same
  /// ID on every retry. If a permission with this ID already exists for the
  /// resident, it is returned and no second one is created (E-04
  /// `createRequestId`).
  ///
  /// Throws `PermissionValidationFailure` if a rule in
  /// `validatePermissionDraft` fails, `PermissionNotAllowedFailure` if the
  /// user is not a signed-in approved resident, and
  /// `PermissionUnavailableFailure` if the backend cannot be reached.
  Future<Permission> createOneTimePermission({
    required PermissionDraft draft,
    required String clientRequestId,
  });

  /// The signed-in resident's own permissions, newest first.
  ///
  /// Throws `PermissionNotAllowedFailure` or `PermissionUnavailableFailure`.
  Future<List<Permission>> listMyPermissions();
}
```

> `AiDraftService` in the DartDoc above is plain text on purpose (no brackets), so
> `permissions/domain` does not import `ai_draft/domain`.

```dart
// lib/core/ids/request_id.dart
import 'dart:math';

final Random _random = Random.secure();

/// Returns a new random ID for an idempotent create request, such as
/// `3f9c0a1b6d2e4f708192a3b4c5d6e7f8` (32 hex characters, 128 bits).
///
/// It is not a secret. It only lets the backend recognise a retry of the
/// same request.
String newClientRequestId() {
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i++) {
    buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
```

### 3.3 AI draft (P-F06, LIO-9)

```dart
// lib/features/ai_draft/domain/ai_permission_draft.dart
import '../../permissions/domain/permission.dart';

/// A field of an AI draft that can be flagged "please choose".
enum AiDraftField {
  /// One-time or recurring.
  type,

  /// [AiPermissionDraft.guestName].
  guestName,

  /// [AiPermissionDraft.gateName].
  gate,

  /// [AiPermissionDraft.validFrom].
  validFrom,

  /// [AiPermissionDraft.validUntil].
  validUntil,

  /// [AiPermissionDraft.startDate].
  startDate,

  /// [AiPermissionDraft.endDate].
  endDate,

  /// [AiPermissionDraft.daysOfWeek].
  daysOfWeek,

  /// [AiPermissionDraft.startTime].
  startTime,

  /// [AiPermissionDraft.endTime].
  endTime,

  /// [AiPermissionDraft.maxOpenings].
  maxOpenings,
}

/// Why a draft field was left empty.
enum AiFlagReason {
  /// The text did not say (the form shows "please choose").
  undetermined,

  /// The text gave a value outside the FR-06/FR-07 limits; it was cleared.
  outOfRange,

  /// The gate name matched no active gate, or more than one; it was cleared.
  gateNotMatched,
}

/// One flagged field: which one, and why it is empty.
class AiDraftFlag {
  /// Creates a flag for [field] with [reason].
  const AiDraftFlag(this.field, this.reason);

  /// The empty field.
  final AiDraftField field;

  /// Why it is empty.
  final AiFlagReason reason;

  @override
  bool operator ==(Object other) =>
      other is AiDraftFlag && other.field == field && other.reason == reason;

  @override
  int get hashCode => Object.hash(field, reason);

  @override
  String toString() => 'AiDraftFlag(${field.name}, ${reason.name})';
}

/// A structured permission draft read from free text (Master PRD §11.4).
///
/// Every field is nullable: `null` means "not determined", and the matching
/// [AiDraftFlag] in the result says why. Nothing here is saved until the
/// resident reviews it in S-03 and taps Save (FR-41).
///
/// Date-times are **wall-clock values in the community time zone** (local
/// fields, `isUtc == false`); S-03 converts them to instants when it builds a
/// `PermissionDraft`.
class AiPermissionDraft {
  /// Creates a draft. Omitted fields are undetermined.
  const AiPermissionDraft({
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

  /// One-time or recurring, if the text made it clear.
  final PermissionType? type;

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

  /// Recurring: daily end, as time since midnight.
  final Duration? endTime;

  /// Total openings allowed.
  final int? maxOpenings;
}
```

```dart
// lib/features/ai_draft/domain/ai_draft_result.dart
import 'ai_permission_draft.dart';

/// The outcome of [AiDraftService.createDraft] (in `ai_draft_service.dart`).
enum AiDraftStatus {
  /// A draft was produced (some fields may be flagged).
  ok,

  /// No draft: the service cannot help now. Open the manual form with the
  /// text kept (FR-42).
  unavailable,

  /// No draft: the input text itself is not acceptable.
  invalid,
}

/// Why the service is unavailable. Each maps to an AC-13.2 / AC-13.5 message.
enum AiUnavailableReason {
  /// No approved provider or the feature is switched off.
  notConfigured,

  /// No answer within 8 seconds.
  timeout,

  /// The provider's free quota is used up.
  quotaExhausted,

  /// The resident's or the project's daily cap is reached (E-13).
  dailyLimitReached,

  /// The provider's free offer changed and AI was switched off.
  providerChanged,

  /// Any other error.
  error,

  /// The text was understood as nothing at all ("couldn't understand").
  notUnderstood,
}

/// Why the input text was rejected before any parsing.
enum AiInvalidReason {
  /// The text is empty or only spaces.
  empty,

  /// The text is longer than `AiDraftService.maxTextLength`.
  tooLong,
}

/// The result of asking for a draft. Exactly one of the three shapes:
///
/// - [AiDraftStatus.ok]: [draft] is set, [flags] lists the empty fields;
/// - [AiDraftStatus.unavailable]: [unavailableReason] is set;
/// - [AiDraftStatus.invalid]: [invalidReason] is set.
class AiDraftResult {
  /// A successful draft with its [flags] (possibly empty).
  const AiDraftResult.ok(AiPermissionDraft this.draft, {this.flags = const []})
    : status = AiDraftStatus.ok,
      unavailableReason = null,
      invalidReason = null;

  /// The service cannot help now; the form opens with the text kept.
  const AiDraftResult.unavailable(AiUnavailableReason this.unavailableReason)
    : status = AiDraftStatus.unavailable,
      draft = null,
      flags = const [],
      invalidReason = null;

  /// The input text is not acceptable.
  const AiDraftResult.invalid(AiInvalidReason this.invalidReason)
    : status = AiDraftStatus.invalid,
      draft = null,
      flags = const [],
      unavailableReason = null;

  /// Which of the three shapes this is.
  final AiDraftStatus status;

  /// The draft, when [status] is [AiDraftStatus.ok].
  final AiPermissionDraft? draft;

  /// Fields left empty, with the reason. Empty unless [status] is ok.
  final List<AiDraftFlag> flags;

  /// Set when [status] is [AiDraftStatus.unavailable].
  final AiUnavailableReason? unavailableReason;

  /// Set when [status] is [AiDraftStatus.invalid].
  final AiInvalidReason? invalidReason;
}
```

```dart
// lib/features/ai_draft/domain/ai_draft_service.dart
import 'ai_draft_result.dart';

/// Turns a resident's free text into a permission draft (P-F06).
///
/// Sprint 01 uses `LocalRuleBasedDraftService` (offline, deterministic, no
/// key, no cost). Sprint 3 adds `ProxyAiDraftService`, which calls only
/// Porta's backend proxy; the app never holds an AI key (NFR-21).
abstract interface class AiDraftService {
  /// Longest accepted input, in characters (FR-35).
  static const int maxTextLength = 300;

  /// Reads [text] and returns a draft, or the reason there is none.
  ///
  /// - [text]: the resident's words, Hebrew or English, at most
  ///   [maxTextLength] characters. Treated as untrusted data.
  /// - [locale]: the app language, `'he'` or `'en'`.
  /// - [now]: the current instant, used to resolve "today" and "tomorrow".
  /// - [timeZone]: the community's IANA time zone, e.g. `'Asia/Jerusalem'`.
  /// - [activeGateNames]: names of the active gates of the resident's own
  ///   community. A gate is filled only if the text matches exactly one.
  ///
  /// Never throws. Empty or too-long text returns [AiDraftStatus.invalid];
  /// any failure, timeout or cap returns [AiDraftStatus.unavailable], so the
  /// manual form always remains available (FR-42).
  Future<AiDraftResult> createDraft({
    required String text,
    required String locale,
    required DateTime now,
    required String timeZone,
    required List<String> activeGateNames,
  });
}
```

**Draft sanitiser (LIO-9 owns it).** Every `ok` result, whichever implementation produced it,
passes through one pure function in `ai_draft/domain/` before S-03 shows it. It clears any
value outside `PermissionLimits` (and the FR-07 limits once recurring exists) or a gate name
that does not match exactly one entry of `activeGateNames`, and adds the matching
`AiDraftFlag` (`outOfRange` / `gateNotMatched`). Limits are enforced by code, never by the
model (Master PRD §11.4). Suggested signature:
`AiDraftResult sanitizeAiDraft(AiDraftResult result, {required List<String> activeGateNames})`.

---

*Sections 4–9 follow in the next commit.*
