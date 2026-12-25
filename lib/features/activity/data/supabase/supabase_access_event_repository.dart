import '../../domain/access_event.dart';
import '../../domain/access_event_failure.dart';
import '../../domain/access_event_repository.dart';
import 'access_event_list_port.dart';

/// Reads the signed-in resident's activity history from the server
/// (`list_my_access_events()`, P-F05.2 §11).
///
/// The filters run in the database, and the server decides whose events are
/// returned and in which order (newest first, at most 500). This class only
/// translates the rows into [AccessEvent]s.
///
/// It is strict: a row with a missing field or an unknown value fails the
/// whole read (AC-06.25). Showing the other rows would hide an entry from the
/// resident without saying so.
class SupabaseAccessEventRepository implements AccessEventRepository {
  /// Creates the repository over [port].
  const SupabaseAccessEventRepository({required this._port});

  final AccessEventListPort _port;

  @override
  Future<List<AccessEvent>> listMine({
    String? permissionId,
    AccessResult? result,
  }) async {
    try {
      final rows = await _port.listMine(
        permissionId: permissionId,
        result: result?.name.toUpperCase(),
      );
      return [for (final row in rows) _event(row)];
    } on AccessEventListRefused {
      throw const AccessEventsNotAllowedFailure();
    } on Object catch (error) {
      // Offline, timeout, an unknown server error or a bad row. Only the type
      // is kept: a row holds a guest's name, which must not reach a log.
      throw AccessEventsUnavailableFailure(detail: '${error.runtimeType}');
    }
  }

  /// Reads one row. Throws a [FormatException] that names the field and never
  /// its value.
  static AccessEvent _event(Map<String, dynamic> row) {
    final result = switch (row['result']) {
      'GRANTED' => AccessResult.granted,
      'DENIED' => AccessResult.denied,
      _ => throw _bad('result'),
    };
    return AccessEvent(
      id: _optional<String>(row, 'id') ?? (throw _bad('id')),
      kind: switch (row['kind']) {
        'RECEIPT' => AccessEventKind.receipt,
        'RATE_LIMIT_SUMMARY' => AccessEventKind.rateLimitSummary,
        _ => throw _bad('kind'),
      },
      occurredAt: _instant(row, 'occurred_at'),
      channel: switch (row['channel']) {
        'WEB' => AccessChannel.web,
        'APP' => AccessChannel.app,
        _ => throw _bad('channel'),
      },
      result: result,
      reason: _reason(row, result),
      communityId: _optional<String>(row, 'community_id'),
      permissionId: _optional<String>(row, 'permission_id'),
      requestedGateId: _optional<String>(row, 'requested_gate_id'),
      requestedGateName: _optional<String>(row, 'requested_gate_name'),
      guestNameSnapshot: _optional<String>(row, 'guest_name_snapshot'),
      remainingAfter: _optional<int>(row, 'remaining_after'),
      attemptCount: _optional<int>(row, 'attempt_count'),
    );
  }

  /// A denied event has a known reason, and a granted one has none.
  static AccessReason? _reason(Map<String, dynamic> row, AccessResult result) {
    final code = _optional<String>(row, 'reason_code');
    final reason = AccessReason.fromCode(code);
    final isDenied = result == AccessResult.denied;
    if (isDenied ? reason == null : code != null) throw _bad('reason_code');
    return reason;
  }

  /// A time with its offset, in UTC. A text without an offset is refused,
  /// because Dart would read it as the phone's local time.
  static DateTime _instant(Map<String, dynamic> row, String key) {
    final text = row[key];
    final time = text is String ? DateTime.tryParse(text) : null;
    if (time == null || !time.isUtc) throw _bad(key);
    return time;
  }

  static T? _optional<T>(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value is T?) return value;
    throw _bad(key);
  }

  static FormatException _bad(String key) =>
      FormatException('list_my_access_events: bad "$key"');
}
