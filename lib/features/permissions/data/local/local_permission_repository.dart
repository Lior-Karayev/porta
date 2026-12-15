import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/time/clock.dart';
import '../../../auth/domain/app_user.dart';
import '../../../community/domain/gate.dart';
import '../../../community/domain/gate_repository.dart';
import '../../domain/permission.dart';
import '../../domain/permission_failure.dart';
import '../../domain/permission_repository.dart';
import '../../domain/permission_status.dart';
import '../../domain/permission_validation.dart';
import '../../domain/permission_view.dart';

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
  /// active gates of a community. `newId` makes new permission IDs; tests
  /// pass a predictable one.
  LocalPermissionRepository({
    required this._storage,
    required this._clock,
    required this._currentUser,
    required this._gates,
    this._newId = newClientRequestId,
  });

  final SharedPreferences _storage;
  final Clock _clock;
  final AppUser? Function() _currentUser;
  final GateRepository _gates;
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
  }) => _serialized(() async {
    final user = _requireApprovedResident();
    final records = _read(user.id);

    // A repeat of an earlier request: return the first result, or refuse
    // if the input differs (FD-02.16). Checked before validation, so a
    // retry after the end has passed still returns the saved permission.
    for (final record in records) {
      if (record.permission.createRequestId == clientRequestId) {
        if (record.payload != input.canonicalPayload) {
          throw const PermissionRequestReusedFailure();
        }
        return _view(record.permission);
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
    final errors = validateNewOneTimePermission(
      input,
      now: now,
      activeGates: activeGates,
    );
    if (errors.isNotEmpty) throw PermissionValidationFailure(errors);

    final permission = Permission(
      id: _newId(),
      residentId: user.id,
      communityId: user.communityId!,
      gateId: input.gateId,
      guestName: input.guestName.trim(),
      type: PermissionType.oneTime,
      validFrom: input.validFrom.toUtc(),
      validUntil: input.validUntil.toUtc(),
      maxOpenings: input.maxOpenings,
      usedOpenings: 0,
      storedStatus: PermissionStoredStatus.active,
      notifyOnEntry: input.notifyOnEntry,
      createdVia: input.createdVia,
      createRequestId: clientRequestId,
      createdAt: now.toUtc(),
      updatedAt: now.toUtc(),
    );
    records.add(_Record(permission, input.canonicalPayload));
    await _write(user.id, records);
    return _view(permission);
  });

  @override
  Future<List<PermissionView>> listMyPermissions() => _serialized(() async {
    final user = _requireApprovedResident();
    final permissions = [for (final record in _read(user.id)) record.permission]
      ..sort(newestFirst);
    return [for (final permission in permissions) _view(permission)];
  });

  @override
  Future<PermissionView> getPermission(String permissionId) =>
      _serialized(() async {
        final user = _requireApprovedResident();
        return _view(_find(_read(user.id), permissionId).permission);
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

  /// Orders permissions newest first: `createdAt` descending, then `id`
  /// descending when two were created at the same instant (FD-02.12).
  static int newestFirst(Permission a, Permission b) {
    final byTime = b.createdAt.compareTo(a.createdAt);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  }

  // --- helpers -------------------------------------------------------------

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
    final target = decide(
      record.permission,
      derivePermissionStatus(record.permission, now),
    );
    if (target == null) return _view(record.permission);

    final updated = record.permission.withStoredStatus(
      target,
      updatedAt: now.toUtc(),
    );
    records[records.indexOf(record)] = _Record(updated, record.payload);
    await _write(user.id, records);
    return _view(updated);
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

  PermissionView _view(Permission permission) =>
      PermissionView.at(permission, _clock.now());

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

      return _Record(
        Permission(
          id: item['id'] as String,
          residentId: ownerUserId,
          communityId: item['communityId'] as String,
          gateId: item['gateId'] as String,
          guestName: item['guestName'] as String,
          type: PermissionType.values.byName(item['type'] as String),
          validFrom: instant('validFrom'),
          validUntil: instant('validUntil'),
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
