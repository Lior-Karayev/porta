import 'package:flutter/foundation.dart';

import '../domain/membership_failure.dart';
import '../domain/membership_repository.dart';

/// The message shown after a membership action that did not work.
enum MembershipNotice {
  /// The code field was empty.
  emptyCode,

  /// No community has the typed code.
  codeNotFound,

  /// The server blocks further tries for a while (NFR-06).
  tooManyAttempts,

  /// The server could not be reached.
  unreachable,

  /// The server refused the action.
  refused,
}

/// The actions of the membership states of S-01: join, cancel and check again.
///
/// One action runs at a time, so a double tap sends one request. After every
/// change the session is read again (F013-6); the screen then follows the new
/// status.
class MembershipController extends ChangeNotifier {
  /// Creates the controller. [refreshSession] reads the session again and
  /// returns false when the server could not be asked.
  MembershipController({
    required this._repository,
    required this._refreshSession,
  });

  final MembershipRepository _repository;
  final Future<bool> Function() _refreshSession;

  bool _isBusy = false;
  MembershipNotice? _notice;
  bool _disposed = false;

  /// Whether an action is running.
  bool get isBusy => _isBusy;

  /// The message of the last action, or null.
  MembershipNotice? get notice => _notice;

  /// Asks to join the community with [code].
  Future<void> join(String code) => _run(() async {
    if (normalizeJoinCode(code).isEmpty) return MembershipNotice.emptyCode;
    final outcome = await _repository.join(code);
    if (outcome == JoinOutcome.codeNotFound) {
      return MembershipNotice.codeNotFound;
    }
    // `alreadyMember` is not an error: the session shows the membership the
    // caller already has (AC-10.7a).
    return _readAgain();
  });

  /// Withdraws the pending request.
  Future<void> cancel() => _run(() async {
    await _repository.cancelJoin();
    return _readAgain();
  });

  /// Reads the status again.
  Future<void> checkAgain() => _run(_readAgain);

  Future<MembershipNotice?> _readAgain() async =>
      await _refreshSession() ? null : MembershipNotice.unreachable;

  Future<void> _run(Future<MembershipNotice?> Function() action) async {
    if (_isBusy) return;
    _isBusy = true;
    _notice = null;
    _notify();
    try {
      _notice = await action();
    } on MembershipFailure catch (failure) {
      _notice = await switch (failure) {
        JoinBlockedFailure() => Future.value(MembershipNotice.tooManyAttempts),
        // The status changed on the server: show what it is now.
        MembershipRemovedFailure() ||
        MembershipNotPendingFailure() => _readAgain(),
        MembershipNotAllowedFailure() => _readAgain().then(
          (notice) => notice ?? MembershipNotice.refused,
        ),
        CommunityUnavailableFailure() => Future.value(
          MembershipNotice.unreachable,
        ),
      };
    } finally {
      _isBusy = false;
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
