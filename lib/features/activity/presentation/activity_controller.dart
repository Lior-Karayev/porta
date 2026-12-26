import 'package:flutter/foundation.dart';

import '../../../core/errors/app_failure.dart';
import '../../permissions/domain/permission_view.dart';
import '../domain/access_event.dart';
import '../domain/activity_history.dart';
import '../domain/activity_rules.dart';
import '../domain/demo_access_event_recorder.dart';
import '../domain/notification_settings.dart';

/// What S-06 shows besides the list.
enum ActivityViewState {
  /// The history is loading (AC-06.14).
  loading,

  /// Loading failed and there is no saved copy: an error with Retry
  /// (AC-06.14, AC-06.30).
  failed,

  /// There are no events at all (AC-06.3).
  empty,

  /// There are events, but none matches the filters (AC-06.15).
  noResults,

  /// The list has rows.
  list,
}

/// The state and actions of S-06 Activity (FR-27, P-F05 §10).
///
/// It reads the [ActivityHistory] with the selected filters (permission,
/// result) and tells an empty history apart from filters that match nothing.
/// Without a connection the history may answer with a saved copy; [savedAt]
/// is then set and the screen marks the list. In the demo build it can also
/// simulate a guest's entry through [DemoAccessEventRecorder], because the
/// gate (P-F04) does not exist yet.
class ActivityController extends ChangeNotifier {
  /// Creates the controller. Call [load] to start.
  ActivityController({
    required this._history,
    this._demoRecorder,
    this._notificationSettings,
  });

  final ActivityHistory _history;
  final DemoAccessEventRecorder? _demoRecorder;
  final NotificationSettings? _notificationSettings;

  ActivityViewState _state = ActivityViewState.loading;
  List<AccessEvent> _visible = const [];
  String? _permissionFilter;
  AccessResult? _resultFilter;
  DateTime? _savedAt;
  int _loads = 0;
  bool _disposed = false;

  /// What the screen shows.
  ActivityViewState get state => _state;

  /// The events that match the filters, newest first.
  List<AccessEvent> get visible => _visible;

  /// When the shown list was loaded, if it is a saved copy and not current;
  /// null for a current list (P-F05.5 §8 rule 2).
  DateTime? get savedAt => _savedAt;

  /// The selected permission, or null for all permissions.
  String? get permissionFilter => _permissionFilter;

  /// The selected result, or null for all results.
  AccessResult? get resultFilter => _resultFilter;

  /// Whether any filter is selected.
  bool get hasFilters => _permissionFilter != null || _resultFilter != null;

  /// Whether this build can simulate entries (demo and development only).
  bool get canSimulate => _demoRecorder != null;

  /// Reads the history with the current filters.
  ///
  /// When another load starts before this one ends (the user changed a
  /// filter), the answer of this one is dropped: it is for the old filters.
  Future<void> load() async {
    final load = ++_loads;
    _state = ActivityViewState.loading;
    _savedAt = null;
    _notify();
    var visible = const <AccessEvent>[];
    DateTime? savedAt;
    ActivityViewState state;
    try {
      final result = await _history.load(
        permissionId: _permissionFilter,
        result: _resultFilter,
      );
      visible = result.events;
      savedAt = result.savedAt;
      // Tell "nothing yet" (AC-06.3) from "nothing matches" (AC-06.15).
      if (visible.isNotEmpty) {
        state = ActivityViewState.list;
      } else {
        state = result.historyIsEmpty
            ? ActivityViewState.empty
            : ActivityViewState.noResults;
      }
    } on Object {
      // No stale list is presented as current (AC-06.14).
      visible = const [];
      savedAt = null;
      state = ActivityViewState.failed;
    }
    if (load != _loads) return;
    _visible = visible;
    _savedAt = savedAt;
    _state = state;
    _notify();
  }

  /// Shows only the events of [permissionId] (null: all permissions).
  Future<void> selectPermission(String? permissionId) {
    _permissionFilter = permissionId;
    return load();
  }

  /// Shows only [result] events (null: granted and denied).
  Future<void> selectResult(AccessResult? result) {
    _resultFilter = result;
    return load();
  }

  /// Removes both filters (AC-06.15).
  Future<void> clearFilters() {
    _permissionFilter = null;
    _resultFilter = null;
    return load();
  }

  /// **Demo only.** Simulates the guest of [view] opening the gate and
  /// returns the recorded event, then reloads the list. Returns whether an
  /// entry notification would be sent ([shouldNotifyEntry]).
  Future<({AccessEvent event, bool notify})> simulateEntry(
    PermissionView view,
  ) async {
    final event = await _demoRecorder!.recordEntryAttempt(view);
    bool allOn;
    try {
      allOn = await _notificationSettings?.allEntriesOn() ?? true;
    } on AppFailure {
      // The entry is recorded and listed, only without the demo message
      // (P-F05.4 §11).
      allOn = false;
    }
    await load();
    return (
      event: event,
      notify: shouldNotifyEntry(
        event: event,
        allEntriesOn: allOn,
        permissionNotifyOn: view.permission.notifyOnEntry,
      ),
    );
  }

  /// **Demo only.** Simulates 40 quick attempts on [view]'s link, recorded
  /// as one rate-limit summary (AC-06.8), then reloads the list.
  Future<AccessEvent> simulateBurst(PermissionView view) async {
    final event = await _demoRecorder!.recordRateLimitBurst(view);
    await load();
    return event;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
