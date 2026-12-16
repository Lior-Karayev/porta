import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/errors/app_failure.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/time/clock.dart';
import '../../../auth/domain/app_user.dart';
import '../../../community/domain/community_context.dart';
import '../../../community/domain/gate.dart';
import '../../../community/domain/gate_repository.dart';
import '../../domain/local_time.dart';
import '../../domain/permission.dart';
import '../../domain/permission_failure.dart';
import '../../domain/permission_repository.dart';
import '../../domain/permission_status.dart';
import '../../domain/permission_validation.dart';
import '../../domain/permission_view.dart';
import '../../domain/recurring_schedule.dart';

/// **Demo-only** [PermissionRepository] that keeps permissions as JSON in
/// the app's private storage (`shared_preferences`), with no network
/// (P-F02 §11.3, PD-F02-3).
///
/// It imitates what the server will do, so the screens can be built and
/// tested now:
///
/// - **Who may act (FD-02.01).** Every call needs a signed-in user with role
///   resident and membership approved; anyone else gets
///   [PermissionNotAllowedFailure] and nothing changes. The owner and the
///   community come from [_currentUser], never from the input. Another
///   resident's permission ID behaves exactly like an unknown ID
///   ([PermissionNotFoundFailure]).
/// - **Idempotent create (FD-02.16).** The key is (owner, request ID). The
///   same key with the same input returns the first result; with different
///   input it throws [PermissionRequestReusedFailure].
/// - **Lifecycle (FD-02.10).** See [suspendPermission], [resumePermission]
///   and [cancelPermission].
/// - **One write at a time.** Calls run one after another (see
///   [_serialized]), so two taps at the same moment cannot create two
///   permissions or lose an update (AC-01.25, AC-03.10).
///
/// **Not security.** A user who controls the device can edit this storage.
/// It is a stand-in that only runs in development and demo builds (the
/// composition root refuses a production build, AC-14.17). A backend must
/// enforce every rule again. `usedOpenings` always stays 0 here, because
/// gate opening never runs in the app (architecture §7).
class LocalPermissionRepository implements PermissionRepository {
  /// Creates the repository.
  ///
  /// `currentUser` returns the signed-in user, or null. `gates` lists the
  /// active gates of a community. `community` gives the community time zone,
  /// in which recurring permissions are evaluated (FD-02.07). `newId` makes
  /// new permission IDs; tests pass a predictable one.
  LocalPermissionRepository({
    required this._storage,
    required this._clock,
    required this._currentUser,
    required this._gates,
    required this._community,
    this._newId = newClientRequestId,
  });

  final SharedPreferences _storage;
  final Clock _clock;
  final AppUser? Function() _currentUser;
  final GateRepository _gates;
  final CommunityContext _community;
  final String Function() _newId;

  /// The version of the stored record format. A record with another version
  /// is skipped and kept untouched.
  static const int schemaVersion = 1;

  // The end of the queue of running calls; see [_serialized].
  Future<void> _queue = Future<void>.value();

  static String _key(String ownerUserId) => 'porta.permissions.$ownerUserId';

  // --- PermissionRepository ----------------------------------------------

  @override
  Future<PermissionView> createOneTimePermission({
    required NewOneTimePermission input,
    required String clientRequestId,
  }) => _create(
    clientRequestId: clientRequestId,
    payload: input.canonicalPayload,
    validate: (now, activeGates, location) =>
        validateNewOneTimePermission(input, now: now, activeGates: activeGates),
    build: (base) => base(
      type: PermissionType.oneTime,
      guestName: input.guestName,
      gateId: input.gateId,
      validFrom: input.validFrom.toUtc(),
      validUntil: input.validUntil.toUtc(),
      maxOpenings: input.maxOpenings,
      notifyOnEntry: input.notifyOnEntry,
      createdVia: input.createdVia,
    ),
  );

  @override
  Future<PermissionView> createRecurringPermission({
    required NewRecurringPermission input,
    required String clientRequestId,
  }) => _create(
    clientRequestId: clientRequestId,
    payload: input.canonicalPayload,
    validate: (now, activeGates, location) => validateNewRecurringPermission(
      input,
      now: now,
      activeGates: activeGates,
      location: location,
    ),
    build: (base) => base(
      type: PermissionType.recurring,
      guestName: input.guestName,
      gateId: input.gateId,
      schedule: input.schedule,
      maxOpenings: input.maxOpenings,
      notifyOnEntry: input.notifyOnEntry,
      createdVia: input.createdVia,
    ),
  );

  @override
  Future<List<PermissionView>> listMyPermissions() => _serialized(() async {
    final user = _requireApprovedResident();
    final permissions = [for (final record in _read(user.id)) record.permission]
      ..sort(newestFirst);
    final location = await _location();
    return [for (final permission in permissions) _view(permission, location)];
  });

  @override
  Future<PermissionView> getPermission(String permissionId) =>
      _serialized(() async {
        final user = _requireApprovedResident();
        final permission = _find(_read(user.id), permissionId).permission;
        return _view(permission, await _location());
      });

  /// Suspend (FR-10, FD-02.10): accepted when the derived status is active
  /// or scheduled. A suspended permission stays suspended and the call
  /// succeeds. Expired, exhausted or cancelled → invalid transition.
  @override
  Future<PermissionView> suspendPermission(String permissionId) =>
      _transition(permissionId, (permission, status) {
        if (permission.storedStatus == PermissionStoredStatus.suspended) {
          return null; // Already the target: success, no change.
        }
        if (status == PermissionStatus.active ||
            status == PermissionStatus.scheduled) {
          return PermissionStoredStatus.suspended;
        }
        throw const PermissionInvalidTransitionFailure();
      });

  /// Resume (FR-10, FD-02.10): accepted when the stored status is
  /// suspended; the stored status becomes active and the status is derived
  /// again (it may be scheduled, expired or exhausted). An active permission
  /// stays active and the call succeeds. Cancelled → invalid transition.
  @override
  Future<PermissionView> resumePermission(String permissionId) =>
      _transition(permissionId, (permission, status) {
        return switch (permission.storedStatus) {
          PermissionStoredStatus.suspended => PermissionStoredStatus.active,
          PermissionStoredStatus.active => null,
          PermissionStoredStatus.cancelled =>
            throw const PermissionInvalidTransitionFailure(),
        };
      });

  /// Cancel (FR-11, FD-02.10): accepted from any status and permanent.
  /// Cancelling a cancelled permission succeeds and changes nothing.
  @override
  Future<PermissionView> cancelPermission(String permissionId) => _transition(
    permissionId,
    (permission, status) =>
        permission.storedStatus == PermissionStoredStatus.cancelled
        ? null
        : PermissionStoredStatus.cancelled,
  );

  /// Entry notification on or off (FR-29). Any status except cancelled; the
  /// same value again succeeds and changes nothing (FD-02.13).
  @override
  Future<PermissionView> setNotifyOnEntry(String permissionId, bool notify) =>
      _serialized(() async {
        final user = _requireApprovedResident();
        final records = _read(user.id);
        final record = _find(records, permissionId);
        final permission = record.permission;
        final location = await _location();
        if (permission.storedStatus == PermissionStoredStatus.cancelled) {
          throw const PermissionInvalidTransitionFailure();
        }
        if (permission.notifyOnEntry == notify) {
          return _view(permission, location);
        }
        final updated = permission.withNotifyOnEntry(
          notify,
          updatedAt: _clock.now().toUtc(),
        );
        records[records.indexOf(record)] = _Record(updated, record.payload);
        await _write(user.id, records);
        return _view(updated, location);
      });

  /// Orders permissions newest first: `createdAt` descending, then `id`
  /// descending when two were created at the same instant (FD-02.12).
  static int newestFirst(Permission a, Permission b) {
    final byTime = b.createdAt.compareTo(a.createdAt);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  }

  // --- helpers -------------------------------------------------------------

  /// The shared create flow of both types (FD-02.16, FD-02.01):
  ///
  /// 1. a repeat of an earlier request returns the first result, or is
  ///    refused if the input differs. This is checked before validation, so
  ///    a retry after the end has passed still returns the saved permission;
  /// 2. the active gates and the community time zone are read;
  /// 3. [validate] runs the rules of the type;
  /// 4. [build] fills in the type's fields; owner, community, counter,
  ///    status and times come from here, never from the input.
  Future<PermissionView> _create({
    required String clientRequestId,
    required String payload,
    required List<PermissionFieldError> Function(
      DateTime now,
      List<Gate> activeGates,
      tz.Location? location,
    )
    validate,
    required Permission Function(_PermissionBuilder base) build,
  }) => _serialized(() async {
    final user = _requireApprovedResident();
    final records = _read(user.id);
    final location = await _location();

    for (final record in records) {
      if (record.permission.createRequestId == clientRequestId) {
        if (record.payload != payload) {
          throw const PermissionRequestReusedFailure();
        }
        return _view(record.permission, location);
      }
    }

    final now = _clock.now();
    final List<Gate> activeGates;
    try {
      activeGates = await _gates.listActiveGates(
        communityId: user.communityId!,
      );
    } on AppFailure catch (failure) {
      throw PermissionUnavailableFailure(detail: failure.code);
    }
    final errors = validate(now, activeGates, location);
    if (errors.isNotEmpty) throw PermissionValidationFailure(errors);

    final permission = build(
      ({
        required type,
        required guestName,
        required gateId,
        validFrom,
        validUntil,
        schedule,
        required maxOpenings,
        required notifyOnEntry,
        required createdVia,
      }) => Permission(
        id: _newId(),
        residentId: user.id,
        communityId: user.communityId!,
        gateId: gateId,
        guestName: guestName.trim(),
        type: type,
        validFrom: validFrom,
        validUntil: validUntil,
        schedule: schedule,
        maxOpenings: maxOpenings,
        usedOpenings: 0,
        storedStatus: PermissionStoredStatus.active,
        notifyOnEntry: notifyOnEntry,
        createdVia: createdVia,
        createRequestId: clientRequestId,
        createdAt: now.toUtc(),
        updatedAt: now.toUtc(),
      ),
    );
    records.add(_Record(permission, payload));
    await _write(user.id, records);
    return _view(permission, location);
  });

  /// The community time zone, or null if it cannot be read or is unknown.
  /// Only recurring permissions need it; see [_view].
  Future<tz.Location?> _location() async {
    try {
      return locationFor((await _community.current()).timeZone);
    } on AppFailure {
      return null;
    }
  }

  /// Runs [action] after every call that started before it has finished.
  ///
  /// Each call waits for the previous one, so reads and writes of the stored
  /// list never interleave. A failure of one call does not block the next.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Applies a lifecycle action. [decide] gets the permission and its derived
  /// status and returns the new stored status, or null for "already there,
  /// change nothing". It throws to refuse the action.
  Future<PermissionView> _transition(
    String permissionId,
    PermissionStoredStatus? Function(Permission, PermissionStatus) decide,
  ) => _serialized(() async {
    final user = _requireApprovedResident();
    final records = _read(user.id);
    final record = _find(records, permissionId);
    final now = _clock.now();
    final location = await _location();
    _requireZoneFor(record.permission, location);
    final target = decide(
      record.permission,
      derivePermissionStatus(record.permission, now, location: location),
    );
    if (target == null) return _view(record.permission, location);

    final updated = record.permission.withStoredStatus(
      target,
      updatedAt: now.toUtc(),
    );
    records[records.indexOf(record)] = _Record(updated, record.payload);
    await _write(user.id, records);
    return _view(updated, location);
  });

  /// The signed-in user if they may use P-F02, otherwise throws
  /// [PermissionNotAllowedFailure] (FD-02.01). Administrators, users who are
  /// not approved and users without a community are all refused
  /// (PD-F02-8, PD-F02-23).
  AppUser _requireApprovedResident() {
    final user = _currentUser();
    if (user == null || !user.isApprovedResident || user.communityId == null) {
      throw const PermissionNotAllowedFailure();
    }
    return user;
  }

  _Record _find(List<_Record> records, String permissionId) {
    for (final record in records) {
      if (record.permission.id == permissionId) return record;
    }
    // Unknown, or another resident's: the same answer (FD-02.01).
    throw const PermissionNotFoundFailure();
  }

  /// The view at the clock's now. A recurring permission without a known
  /// time zone cannot be evaluated, so that is reported as unavailable
  /// rather than guessed.
  PermissionView _view(Permission permission, tz.Location? location) {
    _requireZoneFor(permission, location);
    return PermissionView.at(permission, _clock.now(), location: location);
  }

  static void _requireZoneFor(Permission permission, tz.Location? location) {
    if (permission.type == PermissionType.recurring && location == null) {
      throw const PermissionUnavailableFailure(detail: 'time-zone');
    }
  }

  // --- storage -------------------------------------------------------------

  /// The owner's readable records. A record that cannot be read, or has
  /// another [schemaVersion], is skipped (like P-F06's drafts, AC-13.24).
  /// It is lost from this list on the next write, so a damaged record never
  /// blocks the resident.
  List<_Record> _read(String ownerUserId) {
    final String? text;
    try {
      text = _storage.getString(_key(ownerUserId));
    } catch (e) {
      throw PermissionUnavailableFailure(detail: e.toString());
    }
    if (text == null) return [];
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      return [];
    }
    if (decoded is! List) return [];
    return [for (final item in decoded) ?_Record.decode(item, ownerUserId)];
  }

  Future<void> _write(String ownerUserId, List<_Record> records) async {
    try {
      final saved = await _storage.setString(
        _key(ownerUserId),
        jsonEncode([for (final record in records) record.encode()]),
      );
      if (!saved) {
        throw const PermissionUnavailableFailure(detail: 'setString false');
      }
    } on PermissionUnavailableFailure {
      rethrow;
    } catch (e) {
      throw PermissionUnavailableFailure(detail: e.toString());
    }
  }
}

/// One stored permission plus the canonical input it was created from
/// (FD-02.16). Private to the local repository.
class _Record {
  const _Record(this.permission, this.payload);

  final Permission permission;
  final String payload;

  Map<String, Object?> encode() => {
    'schemaVersion': LocalPermissionRepository.schemaVersion,
    'id': permission.id,
    'residentId': permission.residentId,
    'communityId': permission.communityId,
    'gateId': permission.gateId,
    'guestName': permission.guestName,
    'type': permission.type.name,
    'validFrom': permission.validFrom?.toUtc().toIso8601String(),
    'validUntil': permission.validUntil?.toUtc().toIso8601String(),
    'schedule': permission.schedule?.toJson(),
    'maxOpenings': permission.maxOpenings,
    'usedOpenings': permission.usedOpenings,
    'storedStatus': permission.storedStatus.name,
    'notifyOnEntry': permission.notifyOnEntry,
    'createdVia': permission.createdVia.name,
    'createRequestId': permission.createRequestId,
    'createdAt': permission.createdAt.toUtc().toIso8601String(),
    'updatedAt': permission.updatedAt.toUtc().toIso8601String(),
    'payload': payload,
  };

  /// Reads one record, or returns null if it is damaged, has another schema
  /// version, or belongs to another owner.
  static _Record? decode(Object? item, String ownerUserId) {
    try {
      if (item is! Map) return null;
      if (item['schemaVersion'] != LocalPermissionRepository.schemaVersion) {
        return null;
      }
      if (item['residentId'] != ownerUserId) return null;
      DateTime? instant(String key) {
        final value = item[key] as String?;
        return value == null ? null : DateTime.parse(value);
      }

      final type = PermissionType.values.byName(item['type'] as String);
      final schedule = item['schedule'] is Map
          ? RecurringSchedule.fromJson(item['schedule'] as Map)
          : null;
      // Each type needs its own fields; a record without them is damaged.
      if (type == PermissionType.recurring && schedule == null) return null;
      if (type == PermissionType.oneTime &&
          (item['validFrom'] == null || item['validUntil'] == null)) {
        return null;
      }

      return _Record(
        Permission(
          id: item['id'] as String,
          residentId: ownerUserId,
          communityId: item['communityId'] as String,
          gateId: item['gateId'] as String,
          guestName: item['guestName'] as String,
          type: type,
          validFrom: instant('validFrom'),
          validUntil: instant('validUntil'),
          schedule: schedule,
          maxOpenings: item['maxOpenings'] as int,
          usedOpenings: item['usedOpenings'] as int,
          storedStatus: PermissionStoredStatus.values.byName(
            item['storedStatus'] as String,
          ),
          notifyOnEntry: item['notifyOnEntry'] as bool,
          createdVia: PermissionCreatedVia.values.byName(
            item['createdVia'] as String,
          ),
          createRequestId: item['createRequestId'] as String,
          createdAt: DateTime.parse(item['createdAt'] as String),
          updatedAt: DateTime.parse(item['updatedAt'] as String),
        ),
        item['payload'] as String,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Builds a new [Permission] from the fields that differ between the types;
/// [LocalPermissionRepository._create] fills in the rest.
typedef _PermissionBuilder = Permission Function({
  required PermissionType type,
  required String guestName,
  required String gateId,
  DateTime? validFrom,
  DateTime? validUntil,
  RecurringSchedule? schedule,
  required int maxOpenings,
  required bool notifyOnEntry,
  required PermissionCreatedVia createdVia,
});
