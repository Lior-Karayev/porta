import 'package:flutter/foundation.dart';

import '../domain/permission.dart';
import '../domain/permission_failure.dart';
import '../domain/permission_repository.dart';
import '../domain/permission_status.dart';
import '../domain/permission_view.dart';
import '../domain/saved_permissions.dart';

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
/// action failed, so the screen can say so and offer Retry (AC-03.2). When the
/// answer was lost, the permission is read again to find out what happened
/// (AC-03.14).
class PermissionDetailsController extends ChangeNotifier {
  /// Creates the controller for [permissionId] and loads it.
  ///
  /// [onChanged] is called with every state the repository answers, so the
  /// shared list (S-02) and the saved copy can update (P-F02.3 §8 rule 9).
  /// [saved] is the copy to show without a connection. [onRefused] is told that
  /// this permission, or all of P-F02, is no longer the caller's, so the shared
  /// list can follow (rule 10).
  PermissionDetailsController({
    required this._repository,
    required this.permissionId,
    this._onChanged,
    this._saved,
    this._onRefused,
  }) {
    load();
  }

  final PermissionRepository _repository;
  final void Function(PermissionView view)? _onChanged;
  final SavedPermissions? _saved;
  final void Function(PermissionFailure failure)? _onRefused;

  /// The permission shown.
  final String permissionId;

  PermissionView? _view;
  DateTime? _savedAt;
  bool _loading = true;
  PermissionAction? _running;
  PermissionAction? _failedAction;
  PermissionAction? _unknownAction;
  PermissionFailure? _failure;
  bool _unconfirmed = false;
  bool _savingNotify = false;
  bool _notifyFailed = false;
  bool _refused = false;
  bool _disposed = false;

  /// The confirmed permission, or null before it is loaded.
  PermissionView? get view => _view;

  /// Null when [view] is current. Otherwise it comes from the saved copy of
  /// this time, and the screen offers no action (P-F02.2 §10).
  DateTime? get savedAt => _savedAt;

  /// Whether [view] is what the repository answered last. When it is not, the
  /// screen offers no action, only Retry: either [view] is the saved copy of
  /// [savedAt], or reading it again after a failure got no answer.
  bool get isCurrent => _savedAt == null && !_unconfirmed;

  /// Whether the first load, or Retry, is running.
  bool get isLoading => _loading;

  /// The action that is running, or null.
  PermissionAction? get running => _running;

  /// The action that failed last, or null.
  PermissionAction? get failedAction => _failedAction;

  /// Why loading or the last action failed, or null.
  PermissionFailure? get failure => _failure;

  /// Whether it is unknown if the last action was stored: its answer was lost,
  /// and the permission could not be read after it. [load] finds out.
  bool get isResultUnknown => _unknownAction != null;

  /// Whether the entry-notification switch is being saved.
  bool get isSavingNotify => _savingNotify;

  /// Whether the last change of the entry-notification switch was not stored.
  /// The switch then shows the stored value, read again (FD-02.14).
  bool get notifyFailed => _notifyFailed;

  /// Whether the server refused the last change and the permission could not be
  /// read again after that. The details are then not current, so the screen
  /// says only that nothing was changed.
  bool get changeRefused => _refused;

  /// Reads the permission again. After an action with an unknown result it also
  /// says whether the action happened.
  Future<void> load() => _read();

  /// See [load]. The list is told about the answer; after the screen was closed
  /// only when the read belongs to an action ([afterAction]).
  Future<void> _read({bool afterAction = false}) async {
    if (!isCurrent) {
      _loading = true;
      _notify();
    }
    try {
      final current = await _repository.getPermission(permissionId);
      _view = current;
      _failedAction = null;
      _refused = false;
      _savedAt = null;
      _unconfirmed = false;
      _failure = null;
      _settle(current);
      if (afterAction || !_disposed) _onChanged?.call(current);
    } on PermissionUnavailableFailure catch (failure) {
      _failure = failure;
      _unconfirmed = _view != null;
      final copy = await _saved?.read();
      for (final view in copy?.views ?? const <PermissionView>[]) {
        if (view.id != permissionId) continue;
        _view = view;
        _savedAt = copy!.savedAt;
        _unconfirmed = false;
        _failure = null;
      }
    } on PermissionFailure catch (failure) {
      // The server answered: this permission may not be shown any more.
      _dropDetails(failure, report: afterAction || !_disposed);
    }
    _loading = false;
    _notify();
  }

  /// Compares [current] with the action whose answer was lost, if there is one
  /// (P-F02.3 §8 rule 8).
  void _settle(PermissionView current) {
    final action = _unknownAction;
    if (action == null) return;
    _unknownAction = null;
    final stored = current.permission.storedStatus;
    final happened = switch (action) {
      PermissionAction.suspend => stored == PermissionStoredStatus.suspended,
      PermissionAction.resume => stored == PermissionStoredStatus.active,
      PermissionAction.cancel => stored == PermissionStoredStatus.cancelled,
    };
    if (happened) return;
    if (actionsFor(current.status).contains(action)) {
      _failedAction = action;
      _failure = const PermissionUnavailableFailure(maybeStored: true);
    } else {
      // Changed elsewhere in the meantime: trying again cannot work.
      _failure = const PermissionInvalidTransitionFailure();
    }
  }

  /// Shows nothing of the permission any more, because the server answered
  /// that the caller may not see it (P-F02.3 §8 rule 10). [report] tells the
  /// list.
  void _dropDetails(PermissionFailure failure, {required bool report}) {
    _view = null;
    _refused = false;
    _savedAt = null;
    _unconfirmed = false;
    _unknownAction = null;
    _failure = failure;
    if (report) _onRefused?.call(failure);
  }

  /// Runs [action]. Returns whether it was confirmed, by its own answer or by
  /// reading the permission after the answer was lost. Does nothing while
  /// another change is being saved, so an older answer cannot replace a newer
  /// one.
  Future<bool> run(PermissionAction action) async {
    if (_running != null || _savingNotify) return false;
    _running = action;
    _failedAction = null;
    _unknownAction = null;
    _notifyFailed = false;
    _refused = false;
    _failure = null;
    _notify();
    try {
      final updated = await switch (action) {
        PermissionAction.suspend => _repository.suspendPermission(permissionId),
        PermissionAction.resume => _repository.resumePermission(permissionId),
        PermissionAction.cancel => _repository.cancelPermission(permissionId),
      };
      _view = updated;
      _savedAt = null;
      _unconfirmed = false;
      _onChanged?.call(updated);
      return true;
    } on PermissionInvalidTransitionFailure catch (failure) {
      await _readAfterRefusal(failure);
      return false;
    } on PermissionUnavailableFailure catch (failure) {
      if (!failure.maybeStored) {
        _failure = failure;
        _failedAction = action;
        return false;
      }
      _unknownAction = action;
      await _read(afterAction: true);
      return isCurrent && _view != null && _failure == null;
    } on PermissionFailure catch (failure) {
      _dropDetails(failure, report: true);
      return false;
    } finally {
      _running = null;
      _notify();
    }
  }

  /// Turns the entry notification on or off (FR-29, AC-F02.2). The switch
  /// changes only after the repository confirms it.
  ///
  /// After any failure the permission is read again: the change may have been
  /// stored although its answer was lost, and the permission may be cancelled
  /// or no longer the user's (P-F05.4 rule 4).
  Future<void> setNotifyOnEntry(bool value) async {
    if (_savingNotify || _running != null) return;
    _savingNotify = true;
    _notifyFailed = false;
    _refused = false;
    _failure = null;
    _failedAction = null;
    _unknownAction = null;
    _notify();
    try {
      final updated = await _repository.setNotifyOnEntry(permissionId, value);
      _view = updated;
      _onChanged?.call(updated);
    } on PermissionInvalidTransitionFailure catch (failure) {
      await _readAfterRefusal(failure);
    } on PermissionFailure {
      await load();
      // Without a new answer the stored value is not known, so nothing is said
      // about it.
      if (_view case final current? when isCurrent) {
        _notifyFailed = current.permission.notifyOnEntry != value;
      }
    } finally {
      _savingNotify = false;
      _notify();
    }
  }

  /// Shows the current state after the server refused a change because the
  /// status changed in the meantime (AC-F02.3).
  ///
  /// [failure] says that the permission was refreshed, so it is shown only
  /// when that is true. Otherwise the outcome of the read stays, and
  /// [changeRefused] says that nothing was changed.
  Future<void> _readAfterRefusal(
    PermissionInvalidTransitionFailure failure,
  ) async {
    await _read(afterAction: true);
    if (_view == null) return;
    if (isCurrent) {
      _failure = failure;
    } else {
      _refused = true;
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
