import 'package:flutter/foundation.dart';

import '../domain/membership_failure.dart';
import '../domain/membership_repository.dart';

/// The message shown after an administrator action that did not work.
enum AdminNotice {
  /// Somebody else decided or cancelled the request first.
  alreadyHandled,

  /// The server could not be reached.
  unreachable,

  /// The caller may not decide requests.
  refused,
}

/// The state of S-08: the pending requests and the decision being sent.
class AdminRequestsController extends ChangeNotifier {
  /// Creates the controller. [refreshSession] reads the session again after a
  /// decision or a refusal.
  AdminRequestsController({
    required this._repository,
    required this._refreshSession,
  });

  final MembershipRepository _repository;
  final Future<bool> Function() _refreshSession;

  List<PendingMember>? _requests;
  bool _isLoading = false;
  bool _isDeciding = false;
  AdminNotice? _notice;
  bool _disposed = false;

  /// The requests, oldest first; null until a load succeeds.
  List<PendingMember>? get requests => _requests;

  /// Whether the list is being read.
  bool get isLoading => _isLoading;

  /// Whether a decision is being sent: no second one can start.
  bool get isDeciding => _isDeciding;

  /// The message of the last action, or null.
  AdminNotice? get notice => _notice;

  /// Reads the list. A failed read keeps the list already shown.
  Future<void> load() async {
    if (_isLoading) return;
    _notice = null;
    await _read();
  }

  /// The community's name for the confirmation question, or null when it
  /// cannot be read.
  Future<String?> communityName() async {
    try {
      return await _repository.communityName();
    } on MembershipFailure {
      return null;
    }
  }

  /// Sends [decision] for [member].
  Future<void> decide(PendingMember member, MembershipDecision decision) async {
    if (_isDeciding) return;
    _isDeciding = true;
    _notice = null;
    _notify();
    try {
      await _repository.decide(member.userId, decision);
      _requests = [
        for (final request in _requests ?? const <PendingMember>[])
          if (request.userId != member.userId) request,
      ];
      await _refreshSession();
    } on MembershipFailure catch (failure) {
      _notice = _noticeFor(failure);
      if (failure is MembershipNotPendingFailure) await _read();
      if (failure is MembershipNotAllowedFailure) await _refreshSession();
    } finally {
      _isDeciding = false;
      _notify();
    }
  }

  Future<void> _read() async {
    _isLoading = true;
    _notify();
    try {
      _requests = await _repository.listPending();
    } on MembershipFailure catch (failure) {
      _notice = _noticeFor(failure);
      if (failure is MembershipNotAllowedFailure) {
        _requests = null;
        await _refreshSession();
      }
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  static AdminNotice _noticeFor(MembershipFailure failure) => switch (failure) {
    MembershipNotPendingFailure() => AdminNotice.alreadyHandled,
    MembershipNotAllowedFailure() => AdminNotice.refused,
    JoinBlockedFailure() ||
    MembershipRemovedFailure() ||
    CommunityUnavailableFailure() => AdminNotice.unreachable,
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
