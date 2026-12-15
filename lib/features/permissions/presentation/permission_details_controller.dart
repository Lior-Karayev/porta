import 'package:flutter/foundation.dart';

import '../domain/permission_failure.dart';
import '../domain/permission_repository.dart';
import '../domain/permission_status.dart';
import '../domain/permission_view.dart';

/// A lifecycle action on S-04 (FR-10, FR-11).
enum PermissionAction {
  /// Suspend an active or scheduled permission.
  suspend,

  /// Resume a suspended permission.
  resume,

  /// Cancel for good (after the confirmation dialog).
  cancel,
}

/// The actions S-04 offers for a [status] (P-F02 §10, FD-02.10):
///
/// - active or scheduled: suspend, cancel;
/// - suspended: resume, cancel;
/// - expired or exhausted: cancel;
/// - cancelled: none.
List<PermissionAction> actionsFor(PermissionStatus status) => switch (status) {
  PermissionStatus.active || PermissionStatus.scheduled => const [
    PermissionAction.suspend,
    PermissionAction.cancel,
  ],
  PermissionStatus.suspended => const [
    PermissionAction.resume,
    PermissionAction.cancel,
  ],
  PermissionStatus.expired ||
  PermissionStatus.exhausted => const [PermissionAction.cancel],
  PermissionStatus.cancelled => const [],
};

/// The state of S-04 Permission details.
///
/// The status shown changes only after the repository confirms an action
/// (FD-02.14). A failed action leaves it unchanged and remembers which
/// action failed, so the screen can say so and offer Retry (AC-03.2).
class PermissionDetailsController extends ChangeNotifier {
  /// Creates the controller for [permissionId] and loads it.
  ///
  /// [onChanged] is called with every confirmed new state, so the shared
  /// list (S-02) can update.
  PermissionDetailsController({
    required this._repository,
    required this.permissionId,
    this._onChanged,
  }) {
    load();
  }

  final PermissionRepository _repository;
  final void Function(PermissionView view)? _onChanged;

  /// The permission shown.
  final String permissionId;

  PermissionView? _view;
  bool _loading = true;
  PermissionAction? _running;
  PermissionAction? _failedAction;
  PermissionFailure? _failure;
  bool _disposed = false;

  /// The confirmed permission, or null before it is loaded.
  PermissionView? get view => _view;

  /// Whether the first load is running.
  bool get isLoading => _loading;

  /// The action that is running, or null.
  PermissionAction? get running => _running;

  /// The action that failed last, or null.
  PermissionAction? get failedAction => _failedAction;

  /// Why loading or the last action failed, or null.
  PermissionFailure? get failure => _failure;

  /// Reads the permission again.
  Future<void> load() async {
    try {
      _view = await _repository.getPermission(permissionId);
      _failure = null;
    } on PermissionFailure catch (failure) {
      _failure = failure;
    }
    _loading = false;
    _notify();
  }

  /// Runs [action]. Returns whether it was confirmed.
  Future<bool> run(PermissionAction action) async {
    if (_running != null) return false;
    _running = action;
    _failedAction = null;
    _failure = null;
    _notify();
    try {
      final updated = await switch (action) {
        PermissionAction.suspend => _repository.suspendPermission(permissionId),
        PermissionAction.resume => _repository.resumePermission(permissionId),
        PermissionAction.cancel => _repository.cancelPermission(permissionId),
      };
      _view = updated;
      _onChanged?.call(updated);
      return true;
    } on PermissionInvalidTransitionFailure catch (failure) {
      // The status changed in the meantime: show the current one.
      _failure = failure;
      _failedAction = action;
      await load();
      _failure = failure;
      return false;
    } on PermissionFailure catch (failure) {
      _failure = failure;
      _failedAction = action;
      return false;
    } finally {
      _running = null;
      _notify();
    }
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
