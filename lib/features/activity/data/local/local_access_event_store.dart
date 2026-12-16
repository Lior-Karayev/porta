import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/time/clock.dart';
import '../../../auth/domain/app_user.dart';
import '../../../permissions/domain/permission_view.dart';
import '../../domain/access_event.dart';
import '../../domain/access_event_failure.dart';
import '../../domain/access_event_repository.dart';
import '../../domain/activity_rules.dart';
import 'demo_gate_decision.dart';

/// Writes simulated events in the local demo (D-53). **Not part of the app
/// contract:** on the server, only P-F04's gate-open transaction writes
/// events (PD-F04-9, AC-06.9). The demo uses it because P-F04 is not built
/// yet, so S-06 can be tried end to end.
abstract interface class DemoAccessEventRecorder {
  /// Records one gate-open request with [view] through the guest page, with
  /// the answer of [demoGateDecision].
  Future<AccessEvent> recordEntryAttempt(PermissionView view);

  /// Records a burst of [attempts] requests in one minute: the first 10 are
  /// allowed by the rate limit (NFR-06) and the rest become **one** summary
  /// row (AC-06.8). Only the summary is recorded here, because the demo has
  /// no counter to spend.
  Future<AccessEvent> recordRateLimitBurst(
    PermissionView view, {
    int attempts = 40,
  });
}

/// **Demo-only** activity history kept in the app's private storage
/// (`shared_preferences`), one list per resident (P-F05 §11, D-53).
///
/// [listMine] is the read side that S-06 uses, as it will be with the
/// server. The [DemoAccessEventRecorder] methods stand in for the server's
/// writes. Only development and demo builds create this class (the
/// composition root refuses a production build, AC-14.17).
class LocalAccessEventStore
    implements AccessEventRepository, DemoAccessEventRecorder {
  /// Creates the store. [currentUser] returns the signed-in user, or null.
  /// Tests pass [newId] for predictable IDs.
  LocalAccessEventStore({
    required this._storage,
    required this._clock,
    required this._currentUser,
    this._newId = newClientRequestId,
  });

  /// Requests per invitation per minute that are processed before
  /// `RATE_LIMITED` starts (NFR-06).
  static const int requestsPerMinute = 10;

  /// The version of the stored record format.
  static const int schemaVersion = 1;

  final SharedPreferences _storage;
  final Clock _clock;
  final AppUser? Function() _currentUser;
  final String Function() _newId;

  static String _key(String ownerUserId) => 'porta.activity.$ownerUserId';

  @override
  Future<List<AccessEvent>> listMine({
    String? permissionId,
    AccessResult? result,
  }) async {
    final user = _requireResident();
    return filterAccessEvents(
      _read(user.id),
      permissionId: permissionId,
      result: result,
    );
  }

  @override
  Future<AccessEvent> recordEntryAttempt(PermissionView view) async {
    final user = _requireResident();
    final decision = demoGateDecision(view);
    final left = view.remainingOpenings;
    final event = AccessEvent(
      id: _newId(),
      kind: AccessEventKind.receipt,
      occurredAt: _clock.now().toUtc(),
      channel: AccessChannel.web,
      result: decision.result,
      reason: decision.reason,
      communityId: view.permission.communityId,
      permissionId: view.id,
      requestedGateId: view.permission.gateId,
      requestId: _newId(),
      guestNameSnapshot: view.permission.guestName,
      // What the server would report after this request. The demo itself
      // spends no opening: only P-F04's transaction changes the counter.
      remainingAfter: decision.result == AccessResult.granted && left > 0
          ? left - 1
          : left,
    );
    await _append(user.id, event);
    return event;
  }

  @override
  Future<AccessEvent> recordRateLimitBurst(
    PermissionView view, {
    int attempts = 40,
  }) async {
    final user = _requireResident();
    final limited = attempts - requestsPerMinute;
    final event = AccessEvent(
      id: _newId(),
      kind: AccessEventKind.rateLimitSummary,
      occurredAt: _clock.now().toUtc(),
      channel: AccessChannel.web,
      result: AccessResult.denied,
      reason: AccessReason.rateLimited,
      communityId: view.permission.communityId,
      permissionId: view.id,
      requestedGateId: view.permission.gateId,
      guestNameSnapshot: view.permission.guestName,
      attemptCount: limited < 1 ? 1 : limited,
    );
    await _append(user.id, event);
    return event;
  }

  AppUser _requireResident() {
    final user = _currentUser();
    if (user == null || user.role != UserRole.resident) {
      throw const AccessEventsNotAllowedFailure();
    }
    return user;
  }

  // --- storage -------------------------------------------------------------

  List<AccessEvent> _read(String ownerUserId) {
    final String? text;
    try {
      text = _storage.getString(_key(ownerUserId));
    } on Object catch (e) {
      throw AccessEventsUnavailableFailure(detail: e.runtimeType.toString());
    }
    if (text == null) return [];
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return [];
    }
    if (decoded is! List) return [];
    return [for (final item in decoded) ?_decode(item)];
  }

  Future<void> _append(String ownerUserId, AccessEvent event) async {
    final events = [..._read(ownerUserId), event];
    final bool saved;
    try {
      saved = await _storage.setString(
        _key(ownerUserId),
        jsonEncode([for (final item in events) _encode(item)]),
      );
    } on Object catch (e) {
      throw AccessEventsUnavailableFailure(detail: e.runtimeType.toString());
    }
    if (!saved) {
      throw const AccessEventsUnavailableFailure(detail: 'setString false');
    }
  }

  static Map<String, Object?> _encode(AccessEvent event) => {
    'v': schemaVersion,
    'id': event.id,
    'kind': event.kind.name,
    'occurredAt': event.occurredAt.toIso8601String(),
    'channel': event.channel.name,
    'result': event.result.name,
    'reasonCode': event.reason?.code,
    'communityId': event.communityId,
    'permissionId': event.permissionId,
    'requestedGateId': event.requestedGateId,
    'invitationId': event.invitationId,
    'requestId': event.requestId,
    'guestNameSnapshot': event.guestNameSnapshot,
    'remainingAfter': event.remainingAfter,
    'attemptCount': event.attemptCount,
  };

  static AccessEvent? _decode(Object? item) {
    if (item is! Map || item['v'] != schemaVersion) return null;
    final id = item['id'];
    final occurredAt = DateTime.tryParse('${item['occurredAt']}');
    final kind = _byName(AccessEventKind.values, item['kind']);
    final channel = _byName(AccessChannel.values, item['channel']);
    final result = _byName(AccessResult.values, item['result']);
    if (id is! String ||
        occurredAt == null ||
        kind == null ||
        channel == null ||
        result == null) {
      return null;
    }
    final reasonCode = item['reasonCode'];
    return AccessEvent(
      id: id,
      kind: kind,
      occurredAt: occurredAt,
      channel: channel,
      result: result,
      reason: AccessReason.fromCode(reasonCode is String ? reasonCode : null),
      communityId: _string(item['communityId']),
      permissionId: _string(item['permissionId']),
      requestedGateId: _string(item['requestedGateId']),
      invitationId: _string(item['invitationId']),
      requestId: _string(item['requestId']),
      guestNameSnapshot: _string(item['guestNameSnapshot']),
      remainingAfter: _int(item['remainingAfter']),
      attemptCount: _int(item['attemptCount']),
    );
  }

  static T? _byName<T extends Enum>(List<T> values, Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }

  static String? _string(Object? value) => value is String ? value : null;

  static int? _int(Object? value) => value is int ? value : null;
}
