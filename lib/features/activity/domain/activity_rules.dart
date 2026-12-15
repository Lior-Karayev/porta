import 'access_event.dart';

/// Keeps the [events] that match the filters and orders them newest first
/// (FR-27, AC-06.4).
///
/// [permissionId] and [result] are the S-06 filters; null means "any". Two
/// events at the same instant are ordered by ID, so the order never changes
/// between two reads.
List<AccessEvent> filterAccessEvents(
  Iterable<AccessEvent> events, {
  String? permissionId,
  AccessResult? result,
}) {
  final matching = [
    for (final event in events)
      if ((permissionId == null || event.permissionId == permissionId) &&
          (result == null || event.result == result))
        event,
  ];
  matching.sort((a, b) {
    final byTime = b.occurredAt.compareTo(a.occurredAt);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  });
  return matching;
}

/// Whether an entry notification is sent for [event] (FR-29, AC-06.11).
///
/// A notification goes out only for a **granted** single request, and only
/// when both switches are on: the permission's own "Notify me on entry"
/// ([permissionNotifyOn], E-04 `notifyOnEntry`, owned by P-F02) and the
/// resident's global switch on S-12 ([allEntriesOn]). While the global
/// switch is off it overrides every permission; turning it back on restores
/// each permission's own setting, because that setting was never changed.
///
/// On the server, P-F04's `gate-open` function applies this rule after the
/// commit (PD-F04-10). The local demo uses it to show a demo notification.
bool shouldNotifyEntry({
  required AccessEvent event,
  required bool allEntriesOn,
  required bool permissionNotifyOn,
}) =>
    event.kind == AccessEventKind.receipt &&
    event.result == AccessResult.granted &&
    allEntriesOn &&
    permissionNotifyOn;
