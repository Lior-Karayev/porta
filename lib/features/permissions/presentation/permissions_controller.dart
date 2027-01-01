import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/errors/app_failure.dart';
import '../../auth/domain/app_user.dart';
import '../../community/domain/community_context.dart';
import '../../community/domain/gate_repository.dart';
import '../domain/local_time.dart';
import '../domain/permission_failure.dart';
import '../domain/permission_repository.dart';
import '../domain/permission_status.dart';
import '../domain/permission_view.dart';
import '../domain/saved_permissions.dart';

/// What every permission screen needs besides the permissions.
typedef _DisplayInfo = ({String timeZone, Map<String, String> gateNames});

/// The signed-in resident's permissions for the S-02 list panel (FR-14).
///
/// One instance is shared by Home, S-03 and S-04 through `provider`, so a
/// create or an action on S-04 shows in the list without a manual refresh.
/// Pass [refreshOn] (the session) to reload when the user changes.
///
/// It also loads what every permission screen needs to display a
/// permission: the community time zone ([location]) and the gate names
/// ([gateName]).
class PermissionsController extends ChangeNotifier {
  /// Creates the controller and starts the first [load].
  ///
  /// [saved] keeps a copy for the time without a connection; without it (local
  /// storage) there is none. [currentUser] tells whose list is shown.
  PermissionsController({
    required this._repository,
    required this._community,
    required this._gates,
    this._refreshOn,
    this._saved,
    this._currentUser,
  }) {
    _refreshOn?.addListener(load);
    load();
  }

  final PermissionRepository _repository;
  final CommunityContext _community;
  final GateRepository _gates;
  final Listenable? _refreshOn;
  final SavedPermissions? _saved;
  final AppUser? Function()? _currentUser;

  int _calls = 0;
  (String?, String?) _owner = (null, null);
  DateTime? _savedAt;
  String? _timeZone;

  tz.Location? _location;
  Map<String, String> _gateNames = const {};

  /// The community time zone, or null if it could not be resolved.
  tz.Location? get location => _location;

  /// The name of the gate with [gateId], or the ID itself if the gate is
  /// unknown (for example, no longer active).
  String gateName(String gateId) => _gateNames[gateId] ?? gateId;

  List<PermissionView> _all = const [];
  PermissionFilter _filter = PermissionFilter.active;
  bool _loading = true;
  PermissionFailure? _failure;
  bool _disposed = false;

  /// Every permission of the caller, newest first.
  List<PermissionView> get all => _all;

  /// The permissions shown under the current [filter], newest first.
  List<PermissionView> get visible => [
    for (final view in _all)
      if (_filter.includes(view.status)) view,
  ];

  /// The selected filter. The list opens on [PermissionFilter.active]
  /// (FD-02.12).
  PermissionFilter get filter => _filter;

  /// Null when the list is current. Otherwise it is the saved copy, and this
  /// is when it was loaded. Nothing may be changed from it.
  DateTime? get savedAt => _savedAt;

  /// Whether a load is running.
  bool get isLoading => _loading;

  /// Why the last finished load failed, or null. It stays while the next one
  /// runs, so a Retry without a connection still says "Offline".
  PermissionFailure? get failure => _failure;

  /// Shows the permissions of [filter].
  void selectFilter(PermissionFilter filter) {
    if (filter == _filter) return;
    _filter = filter;
    notifyListeners();
  }

  /// Reads the list again.
  ///
  /// A signed-out or not-allowed user gets an empty list without an error
  /// message: Home only shows the panel to approved residents.
  ///
  /// With a saved copy, the copy is shown while the first list is loading and
  /// when the server cannot be reached ([savedAt] is then set). Only the
  /// newest call may change the state, so a slow answer for a user who has
  /// signed out is dropped.
  Future<void> load() async {
    if (_disposed) return;
    final call = ++_calls;
    bool isStale() => _disposed || call != _calls;

    final user = _currentUser?.call();
    final owner = (user?.id, user?.communityId);
    if (owner != _owner) {
      // Another user or community: nothing of the earlier one stays.
      _owner = owner;
      _all = const [];
      _savedAt = null;
      _failure = null;
      _timeZone = null;
      _location = null;
      _gateNames = const {};
    }
    _loading = true;
    _notify();
    if (_all.isEmpty) {
      final copy = await _saved?.read();
      if (isStale()) return;
      if (copy != null) {
        _show(copy);
        _notify();
      }
    }
    final info = await _loadDisplayInfo();
    if (isStale()) return;
    if (info != null) {
      _timeZone = info.timeZone;
      _location = locationFor(info.timeZone);
      // Names of gates that are no longer active are kept.
      _gateNames = {..._gateNames, ...info.gateNames};
    }
    try {
      final views = await _repository.listMyPermissions();
      if (isStale()) return;
      _all = views;
      _savedAt = null;
      _failure = null;
      await _saved?.save(
        views: views,
        timeZone: _timeZone,
        gateNames: _gateNames,
      );
    } on PermissionNotAllowedFailure {
      if (isStale()) return;
      _all = const [];
      _savedAt = null;
      _failure = null;
      await _saved?.clear();
    } on PermissionFailure catch (failure) {
      if (isStale()) return;
      // Keep what was shown before; the panel offers Retry.
      _failure = failure;
      final copy = await _saved?.read();
      if (isStale()) return;
      if (copy != null) _show(copy);
    }
    if (isStale()) return;
    _loading = false;
    _notify();
  }

  /// Shows the saved [copy].
  void _show(SavedPermissionList copy) {
    _all = copy.views;
    _savedAt = copy.savedAt;
    _gateNames = {...copy.gateNames, ..._gateNames};
    if (copy.timeZone case final zone? when _location == null) {
      _timeZone = zone;
      _location = locationFor(zone);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// The community time zone and the names of its active gates, or null when
  /// they cannot be read. Times and gate names then fall back gracefully; the
  /// list still loads.
  Future<_DisplayInfo?> _loadDisplayInfo() async {
    try {
      final community = await _community.current();
      final gates = await _gates.listActiveGates(communityId: community.id);
      return (
        timeZone: community.timeZone,
        gateNames: {for (final gate in gates) gate.id: gate.name},
      );
    } on AppFailure {
      return null;
    }
  }

  /// Replaces one permission by a newer state that S-04 got from the server,
  /// in the list and in the saved copy (P-F02.3 §8 rule 9).
  ///
  /// A load that is running began before this state was known, so its answer
  /// could bring the old one back: it is dropped and started again (AC-03.16).
  void replace(PermissionView view) {
    if (_disposed) return;
    final index = _all.indexWhere((item) => item.id == view.id);
    if (index < 0) {
      load();
      return;
    }
    _all = [..._all]..[index] = view;
    final saving = _saved?.replace(view);
    if (saving != null) unawaited(saving);
    _notify();
    if (_loading) load();
  }

  /// Follows a refusal that S-04 got from the server (P-F02.3 §8 rule 10).
  ///
  /// "Not allowed" empties the list and deletes the saved copy at once, also
  /// when the connection is lost right after it (AC-03.17). In every case the
  /// list is read again, so a permission that is gone disappears.
  Future<void> refused(PermissionFailure failure) async {
    if (_disposed) return;
    if (failure is PermissionNotAllowedFailure) {
      // A load that is running must not bring the rows back.
      _calls++;
      _all = const [];
      _savedAt = null;
      _failure = null;
      _notify();
      await _saved?.clear();
    }
    await load();
  }

  @override
  void dispose() {
    _disposed = true;
    _refreshOn?.removeListener(load);
    super.dispose();
  }
}
