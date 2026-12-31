import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/guest_invitation.dart';
import '../domain/guest_invitation_repository.dart';

/// The button of S-11, by what it says.
enum GuestInvitationAction {
  /// "Check again": the state may change.
  checkAgain,

  /// "Try again": the invitation could not be checked.
  tryAgain,
}

/// The state of S-11: one invitation link at a time (P-F03.3 §8 and §10).
///
/// It asks the server and shows only the latest answer. While a question is
/// running, and after one that failed, no earlier state stays on the screen.
/// When the server named the moment at which the state ends, it asks again at
/// that moment.
///
/// The token lives only in this object and is forgotten in [dispose]
/// (AC-09.9).
class GuestInvitationController extends ChangeNotifier {
  /// Creates the controller. Call [open] to start.
  GuestInvitationController({required this._repository});

  /// The shortest wait before the app asks again by itself, so a small
  /// difference between two clocks cannot cause a stream of questions.
  static const Duration minWait = Duration(seconds: 1);

  /// The longest wait. A state that lasts longer is simply confirmed.
  static const Duration maxWait = Duration(days: 1);

  final GuestInvitationRepository _repository;

  String _token = '';
  int _question = 0;
  Timer? _timer;
  bool _disposed = false;
  bool _isLoading = true;
  GuestInvitation? _invitation;
  GuestInvitationAction? _action;

  /// Whether a question is running.
  bool get isLoading => _isLoading;

  /// The latest answer. Null while [isLoading], and when the invitation could
  /// not be checked.
  GuestInvitation? get invitation => _invitation;

  /// The button that the latest answer calls for, or null for none. It stays
  /// while a question is running, so that a person who uses a screen reader or
  /// a keyboard does not lose their place on the screen.
  GuestInvitationAction? get action => _action;

  /// Shows the invitation behind [token], in place of an earlier one
  /// (AC-09.10).
  Future<void> open(String token) {
    _token = token;
    _action = null;
    return check();
  }

  /// Asks for the state now. A question that is still running is replaced, and
  /// its late answer is ignored.
  Future<void> check() async {
    if (_disposed) return;
    _timer?.cancel();
    final mine = ++_question;
    _isLoading = true;
    _invitation = null;
    notifyListeners();
    GuestInvitation? answer;
    try {
      answer = await _repository.status(_token);
    } on Object {
      answer = null; // Shown as "could not check", with a retry.
    }
    if (_disposed || mine != _question) return;
    _isLoading = false;
    _invitation = answer;
    _action = switch (answer?.state) {
      null => GuestInvitationAction.tryAgain,
      GuestInvitationState.ready => null,
      final state when state.isFinal => null,
      _ => GuestInvitationAction.checkAgain,
    };
    final wait = answer?.changesAfter;
    if (wait != null) {
      _timer = Timer(
        wait < minWait ? minWait : (wait > maxWait ? maxWait : wait),
        check,
      );
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _token = '';
    super.dispose();
  }
}
