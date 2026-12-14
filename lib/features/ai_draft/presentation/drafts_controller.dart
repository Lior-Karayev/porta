import 'package:flutter/foundation.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/draft_context.dart';
import '../domain/draft_repository.dart';
import '../domain/permission_draft.dart';

/// The signed-in resident's saved drafts, for "My drafts" on Home (S-02) and
/// the drafts list (S-13a).
///
/// One instance is shared by both screens, so a save or delete in one place
/// shows in the other. Pass [refreshOn] (for example the session) to reload
/// when the signed-in user changes.
class DraftsController extends ChangeNotifier {
  /// Creates the controller and starts the first [load].
  DraftsController({
    required this._repository,
    required this._context,
    this._refreshOn,
  }) {
    _refreshOn?.addListener(load);
    load();
  }

  final DraftRepository _repository;
  final DraftContextProvider _context;
  final Listenable? _refreshOn;

  List<PermissionDraft> _drafts = const [];
  bool _someUnreadable = false;
  bool _loading = true;
  AppFailure? _failure;
  bool _disposed = false;

  /// The readable drafts, most recently updated first.
  List<PermissionDraft> get drafts => _drafts;

  /// Whether some stored drafts could not be read (AC-13.24).
  bool get someUnreadable => _someUnreadable;

  /// Whether the first load is still running.
  bool get isLoading => _loading;

  /// The last storage failure, if any.
  AppFailure? get failure => _failure;

  /// Reads the drafts of the current user again.
  Future<void> load() async {
    try {
      final list = await _repository.list(ownerUserId: _context().ownerUserId);
      _drafts = list.drafts;
      _someUnreadable = list.someUnreadable;
      _failure = null;
    } on NoSignedInUser {
      // Signed out: there is no owner, so there is nothing to show.
      _drafts = const [];
      _someUnreadable = false;
      _failure = null;
    } catch (_) {
      // list() must not throw; treat a surprise as "could not read".
      _drafts = const [];
      _someUnreadable = true;
    }
    _loading = false;
    if (!_disposed) notifyListeners();
  }

  /// Deletes the draft with [id], then reloads. Returns whether it worked.
  Future<bool> delete(String id) async {
    try {
      await _repository.delete(id: id, ownerUserId: _context().ownerUserId);
      _failure = null;
    } on AppFailure catch (failure) {
      _failure = failure;
      if (!_disposed) notifyListeners();
      return false;
    }
    await load();
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _refreshOn?.removeListener(load);
    super.dispose();
  }
}
