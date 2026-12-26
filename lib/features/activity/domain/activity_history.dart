import 'access_event.dart';

/// What [ActivityHistory.load] returns: the events, whether they are current,
/// and whether there is any history at all.
class ActivityResult {
  /// Creates the result.
  const ActivityResult(
    this.events, {
    required this.historyIsEmpty,
    this.savedAt,
  });

  /// The events that match the filters, newest first.
  final List<AccessEvent> events;

  /// Whether there are no events even without the filters. It tells "nothing
  /// yet" (AC-06.3) from "nothing matches" (AC-06.15).
  final bool historyIsEmpty;

  /// Null when the events are current. Otherwise the server could not be
  /// reached, and this is when the saved copy was loaded. A screen must then
  /// mark the list as saved (P-F05.5 §8 rule 2).
  final DateTime? savedAt;
}

/// The activity history as a screen reads it (S-06): current, or saved from
/// the last load when there is no connection (NFR-14, P-F05.5).
///
/// Screens know only this interface. The composition root decides whether the
/// build keeps a saved copy.
abstract interface class ActivityHistory {
  /// The caller's events that match the filters; null means "any".
  ///
  /// Throws an `AccessEventsNotAllowedFailure` when the server refuses, and
  /// an `AccessEventsUnavailableFailure` when it cannot be reached and there
  /// is no saved copy.
  Future<ActivityResult> load({String? permissionId, AccessResult? result});
}
