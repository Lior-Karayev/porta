import 'package:porta/features/activity/domain/access_event.dart';
import 'package:porta/features/activity/domain/access_event_failure.dart';
import 'package:porta/features/activity/domain/access_event_repository.dart';
import 'package:porta/features/activity/domain/activity_rules.dart';

/// An activity server that can be switched [offline]. It counts the calls.
class SwitchableServer implements AccessEventRepository {
  /// Whether every call fails as "unavailable".
  bool offline = false;

  /// What every call fails with while not [offline], or null.
  AccessEventFailure? refusal;

  /// How many times the server was asked.
  int calls = 0;

  /// The events on the server, newest first.
  List<AccessEvent> events = const [];

  @override
  Future<List<AccessEvent>> listMine({
    String? permissionId,
    AccessResult? result,
  }) async {
    calls++;
    if (offline) throw const AccessEventsUnavailableFailure();
    if (refusal case final refusal?) throw refusal;
    return filterAccessEvents(
      events,
      permissionId: permissionId,
      result: result,
    );
  }
}
