import 'package:flutter/foundation.dart';

import '../../permissions/domain/permission_view.dart';
import '../data/local/local_access_event_store.dart';
import '../domain/access_event.dart';
import '../domain/access_event_repository.dart';
import '../domain/activity_rules.dart';
import '../domain/notification_settings.dart';

/// What S-06 shows besides the list.
enum ActivityViewState {
  /// The history is loading (AC-06.14).
  loading,

  /// Loading failed: an error with Retry, and no old list (AC-06.14).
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
/// It reads the history through [AccessEventRepository] with the selected
/// filters (permission, result) and tells an empty history apart from
/// filters that match nothing. In the demo build it can also simulate a
/// guest's entry through [DemoAccessEventRecorder], because the gate
/// (P-F04) does not exist yet.
class ActivityController extends ChangeNotifier {
  /// Creates the controller. Call [load] to start.
  ActivityController({
    required this._events,
    this._demoRecorder,
    this._notificationSettings,
  });

  final AccessEventRepository _events;
  final DemoAccessEventRecorder? _demoRecorder;
  final NotificationSettings? _notificationSettings;

  ActivityViewState _state = ActivityViewState.loading;
  List<AccessEvent> _visible = const [];
  String? _permissionFilter;
  AccessResult? _resultFilter;
  bool _disposed = false;

  /// What the screen shows.
  ActivityViewState get state => _state;

  /// The events that match the filters, newest first.
  List<AccessEvent> get visible => _visible;

  /// The selected permission, or null for all permissions.
  String? get permissionFilter => _permissionFilter;

  /// The selected result, or null for all results.
  AccessResult? get resultFilter => _resultFilter;

  /// Whether any filter is selected.
  bool get hasFilters => _permissionFilter != null || _resultFilter != null;

  /// Whether this build can simulate entries (demo and development only).
  bool get canSimulate => _demoRecorder != null;

  /// Reads the history with the current filters.
  Future<void> load() async {
    _state = ActivityViewState.loading;
    _notify();
    try {
      final events = await _events.listMine(
        permissionId: _permissionFilter,
        result: _resultFilter,
      );
      if (events.isNotEmpty) {
        _visible = events;
        _state = ActivityViewState.list;
      } else {
        _visible = const [];
        // Tell "nothing yet" (AC-06.3) from "nothing matches" (AC-06.15).
        final any = hasFilters && (await _events.listMine()).isNotEmpty;
        _state = any ? ActivityViewState.noResults : ActivityViewState.empty;
      }
    } on Object {
      // No stale list is presented as current (AC-06.14).
      _visible = const [];
      _state = ActivityViewState.failed;
    } finally {
      _notify();
    }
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
    final allOn = await _notificationSettings?.allEntriesOn() ?? true;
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
