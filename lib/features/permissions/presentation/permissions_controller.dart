import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/errors/app_failure.dart';
import '../../community/domain/community_context.dart';
import '../../community/domain/gate_repository.dart';
import '../domain/local_time.dart';
import '../domain/permission_failure.dart';
import '../domain/permission_repository.dart';
import '../domain/permission_status.dart';
import '../domain/permission_view.dart';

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
  PermissionsController({
    required this._repository,
    required this._community,
    required this._gates,
    this._refreshOn,
  }) {
    _refreshOn?.addListener(load);
    load();
  }

  final PermissionRepository _repository;
  final CommunityContext _community;
  final GateRepository _gates;
  final Listenable? _refreshOn;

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

  /// Whether a load is running.
  bool get isLoading => _loading;

  /// Why the last load failed, or null.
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
  Future<void> load() async {
    _loading = true;
    if (!_disposed) notifyListeners();
    await _loadDisplayInfo();
    try {
      _all = await _repository.listMyPermissions();
      _failure = null;
    } on PermissionNotAllowedFailure {
      _all = const [];
      _failure = null;
    } on PermissionFailure catch (failure) {
      // Keep what was shown before; the panel offers Retry.
      _failure = failure;
    }
    _loading = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> _loadDisplayInfo() async {
    try {
      final community = await _community.current();
      _location = locationFor(community.timeZone);
      final gates = await _gates.listActiveGates(communityId: community.id);
      _gateNames = {for (final gate in gates) gate.id: gate.name};
    } on AppFailure {
      // Times and gate names fall back gracefully; the list still loads.
    }
  }

  /// Replaces one permission after an action on S-04, so the list shows the
  /// confirmed result at once.
  void replace(PermissionView view) {
    final index = _all.indexWhere((item) => item.id == view.id);
    if (index < 0) {
      load();
      return;
    }
    _all = [..._all]..[index] = view;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _refreshOn?.removeListener(load);
    super.dispose();
  }
}
