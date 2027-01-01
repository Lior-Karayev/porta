import 'package:flutter/foundation.dart';

import '../domain/access_event.dart';
import '../domain/access_event_failure.dart';
import '../domain/activity_history.dart';

/// What the "Recent activity" section of S-04 shows (P-F05.5 §10).
enum RecentActivityState {
  /// The entries are loading.
  loading,

  /// The server refused, or something unexpected went wrong: an error with
  /// Retry (AC-06.37).
  failed,

  /// The server cannot be reached and there is no saved copy: the error, and
  /// that nothing is saved (AC-06.38).
  failedNoneSaved,

  /// The server answered that this permission has no entries.
  empty,

  /// There is a saved copy, but no entry of this permission is in it. That
  /// does not mean that nobody entered (AC-06.38).
  noneSaved,

  /// There are entries to show.
  list,
}

/// The state of the "Recent activity" section: the newest entries of one
/// permission, current or from the saved copy.
class RecentActivityController extends ChangeNotifier {
  /// Creates the controller for [permissionId]. Call [load] to start.
  RecentActivityController({
    required this._history,
    required this.permissionId,
  });

  /// How many entries the section shows (AC-06.36).
  static const int maxEvents = 5;

  final ActivityHistory _history;

  /// The permission whose entries are shown.
  final String permissionId;

  RecentActivityState _state = RecentActivityState.loading;
  List<AccessEvent> _events = const [];
  DateTime? _savedAt;
  bool _disposed = false;

  /// What the section shows.
  RecentActivityState get state => _state;

  /// The newest entries, newest first, at most [maxEvents].
  List<AccessEvent> get events => _events;

  /// When the entries were loaded, if they come from the saved copy; null for
  /// a current answer.
  DateTime? get savedAt => _savedAt;

  /// Reads the entries of the permission. The old ones are removed first, so
  /// they never look current (AC-06.14).
  Future<void> load() async {
    _show(RecentActivityState.loading);
    try {
      final result = await _history.load(permissionId: permissionId);
      final events = result.events.take(maxEvents).toList();
      _show(
        events.isNotEmpty
            ? RecentActivityState.list
            : result.savedAt == null
            ? RecentActivityState.empty
            : RecentActivityState.noneSaved,
        events: events,
        savedAt: result.savedAt,
      );
    } on AccessEventsUnavailableFailure {
      _show(RecentActivityState.failedNoneSaved);
    } on Object {
      _show(RecentActivityState.failed);
    }
  }

  void _show(
    RecentActivityState state, {
    List<AccessEvent> events = const [],
    DateTime? savedAt,
  }) {
    if (_disposed) return;
    _state = state;
    _events = events;
    _savedAt = savedAt;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
