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
import 'access_event_json.dart';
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
    return [
      for (final item in decoded)
        ?decodeAccessEvent(item, version: schemaVersion),
    ];
  }

  Future<void> _append(String ownerUserId, AccessEvent event) async {
    final events = [..._read(ownerUserId), event];
    final bool saved;
    try {
      saved = await _storage.setString(
        _key(ownerUserId),
        jsonEncode([
          for (final item in events)
            encodeAccessEvent(item, version: schemaVersion),
        ]),
      );
    } on Object catch (e) {
      throw AccessEventsUnavailableFailure(detail: e.runtimeType.toString());
    }
    if (!saved) {
      throw const AccessEventsUnavailableFailure(detail: 'setString false');
    }
  }
}
