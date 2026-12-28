import '../domain/permission.dart';
import '../domain/permission_status.dart';
import '../domain/permission_view.dart';

/// Reads a permission view as the server sends it (CONTRACTS.md §16.4).
///
/// It is strict: a missing field, an unknown value or a time without an offset
/// throws a [FormatException]. The message names the field and never its
/// value, because a view holds a guest's name.
///
/// Recurring permissions are refused: the server does not send them before
/// P-F02.4, and showing one without its schedule would be wrong.
PermissionView permissionViewFromJson(Map<String, dynamic> json) {
  final type = _enumValue(json, 'type', PermissionType.values);
  if (type != PermissionType.oneTime) throw _bad('type');
  return PermissionView(
    permission: Permission(
      id: _value(json, 'id'),
      residentId: _value(json, 'resident_id'),
      communityId: _value(json, 'community_id'),
      gateId: _value(json, 'gate_id'),
      guestName: _value(json, 'guest_name'),
      type: type,
      validFrom: _instant(json, 'valid_from'),
      validUntil: _instant(json, 'valid_until'),
      maxOpenings: _value(json, 'max_openings'),
      usedOpenings: _value(json, 'used_openings'),
      storedStatus: _enumValue(
        json,
        'stored_status',
        PermissionStoredStatus.values,
      ),
      notifyOnEntry: _value(json, 'notify_on_entry'),
      createdVia: _enumValue(json, 'created_via', PermissionCreatedVia.values),
      createRequestId: _value(json, 'create_request_id'),
      createdAt: _instant(json, 'created_at'),
      updatedAt: _instant(json, 'updated_at'),
    ),
    status: _enumValue(json, 'status', PermissionStatus.values),
    remainingOpenings: _value(json, 'remaining_openings'),
    serverTime: _instant(json, 'server_time'),
    nextWindowStart: _optionalInstant(json, 'next_window_start'),
    nextWindowEnd: _optionalInstant(json, 'next_window_end'),
  );
}

/// Writes [view] in the same form, for the saved copy on the device.
Map<String, Object?> permissionViewToJson(PermissionView view) {
  final permission = view.permission;
  return {
    'id': permission.id,
    'resident_id': permission.residentId,
    'community_id': permission.communityId,
    'gate_id': permission.gateId,
    'guest_name': permission.guestName,
    'type': wireName(permission.type),
    'valid_from': _text(permission.validFrom),
    'valid_until': _text(permission.validUntil),
    'max_openings': permission.maxOpenings,
    'used_openings': permission.usedOpenings,
    'stored_status': wireName(permission.storedStatus),
    'notify_on_entry': permission.notifyOnEntry,
    'created_via': wireName(permission.createdVia),
    'create_request_id': permission.createRequestId,
    'created_at': _text(permission.createdAt),
    'updated_at': _text(permission.updatedAt),
    'status': wireName(view.status),
    'next_window_start': _text(view.nextWindowStart),
    'next_window_end': _text(view.nextWindowEnd),
    'remaining_openings': view.remainingOpenings,
    'server_time': _text(view.serverTime),
  };
}

/// The server's name of an enum [value]: `oneTime` is `ONE_TIME`
/// (CONTRACTS.md §7.2).
String wireName(Enum value) => value.name
    .replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m.group(0)}')
    .toUpperCase();

T _enumValue<T extends Enum>(
  Map<String, dynamic> json,
  String key,
  List<T> values,
) {
  final text = json[key];
  for (final value in values) {
    if (wireName(value) == text) return value;
  }
  throw _bad(key);
}

T _value<T>(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is T) return value;
  throw _bad(key);
}

DateTime _instant(Map<String, dynamic> json, String key) =>
    _optionalInstant(json, key) ?? (throw _bad(key));

/// A time in UTC. A text without an offset is refused, because Dart would
/// read it as the phone's local time.
DateTime? _optionalInstant(Map<String, dynamic> json, String key) {
  final text = json[key];
  if (text == null) return null;
  final time = text is String ? DateTime.tryParse(text) : null;
  if (time == null || !time.isUtc) throw _bad(key);
  return time;
}

String? _text(DateTime? instant) => instant?.toUtc().toIso8601String();

FormatException _bad(String key) => FormatException('permission: bad "$key"');
