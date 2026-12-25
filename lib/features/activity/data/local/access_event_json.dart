import '../../domain/access_event.dart';

/// Turns [event] into the JSON object that the app's private storage keeps,
/// marked with the format [version].
Map<String, Object?> encodeAccessEvent(
  AccessEvent event, {
  required int version,
}) => {
  'v': version,
  'id': event.id,
  'kind': event.kind.name,
  'occurredAt': event.occurredAt.toIso8601String(),
  'channel': event.channel.name,
  'result': event.result.name,
  'reasonCode': event.reason?.code,
  'communityId': event.communityId,
  'permissionId': event.permissionId,
  'requestedGateId': event.requestedGateId,
  'requestedGateName': event.requestedGateName,
  'invitationId': event.invitationId,
  'requestId': event.requestId,
  'guestNameSnapshot': event.guestNameSnapshot,
  'remainingAfter': event.remainingAfter,
  'attemptCount': event.attemptCount,
};

/// Reads what [encodeAccessEvent] wrote. Returns null for another [version],
/// a missing field or an unknown value. Only an unknown reason code is kept,
/// as an event without a reason.
AccessEvent? decodeAccessEvent(Object? item, {required int version}) {
  if (item is! Map || item['v'] != version) return null;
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
  return AccessEvent(
    id: id,
    kind: kind,
    occurredAt: occurredAt,
    channel: channel,
    result: result,
    reason: AccessReason.fromCode(_string(item['reasonCode'])),
    communityId: _string(item['communityId']),
    permissionId: _string(item['permissionId']),
    requestedGateId: _string(item['requestedGateId']),
    requestedGateName: _string(item['requestedGateName']),
    invitationId: _string(item['invitationId']),
    requestId: _string(item['requestId']),
    guestNameSnapshot: _string(item['guestNameSnapshot']),
    remainingAfter: _int(item['remainingAfter']),
    attemptCount: _int(item['attemptCount']),
  );
}

T? _byName<T extends Enum>(List<T> values, Object? name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}

String? _string(Object? value) => value is String ? value : null;

int? _int(Object? value) => value is int ? value : null;
