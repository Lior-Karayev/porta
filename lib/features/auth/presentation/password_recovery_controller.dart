import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_repository.dart';
import '../domain/recovery_link.dart';

/// The sub-states of S-01 that belong to password recovery (Q-F012-4: no new
/// S-number).
enum RecoveryStage {
  /// The normal sign-in form.
  signIn,

  /// The email form of "Forgot password".
  requestForm,

  /// The neutral confirmation after a request (AC-14.34, AC-14.35).
  requestSent,

  /// The new-password form, reached from the email link (AC-14.36).
  newPassword,

  /// The reset link could not be used (AC-14.37).
  linkError,
}

/// Runs the password-recovery sub-states of S-01 and listens for reset links.
///
/// It owns no session: [AuthRepository] holds the recovery session and keeps
/// the app signed out. The router listens to this object so that a link
/// received on the sign-up page moves the user to S-01 (`redirectForSession`).
///
/// Like `SessionController`, it catches failures; screens read [failure] and
/// never need `try`/`catch`.
class PasswordRecoveryController extends ChangeNotifier {
  /// Creates the controller. When [links] is given, every link it emits is
  /// handled (one at a time) as soon as this object exists.
  PasswordRecoveryController({
    required AuthRepository authRepository,
    Stream<Uri>? links,
  }) : _auth = authRepository {
    _subscription = links?.listen((link) => unawaited(handleLink(link)));
  }

  final AuthRepository _auth;
  StreamSubscription<Uri>? _subscription;

  RecoveryStage _stage = RecoveryStage.signIn;
  bool _isBusy = false;
  AppFailure? _failure;
  String? _requestedEmail;
  bool _passwordChanged = false;
  bool _disposed = false;
  Future<void> _linkQueue = Future<void>.value();

  /// Which sub-state S-01 shows.
  RecoveryStage get stage => _stage;

  /// Whether a request is running. Buttons are disabled meanwhile (AC-14.11).
  bool get isBusy => _isBusy;

  /// The failure of the last step, or null.
  AppFailure? get failure => _failure;

  /// The address of the last request, shown in the confirmation.
  String? get requestedEmail => _requestedEmail;

  /// True after the new password was saved, until the next step: S-01 says
  /// that the user can now sign in.
  bool get passwordChanged => _passwordChanged;

  /// Whether a reset link has taken over S-01 (new-password form or link
  /// error). The router keeps the user on S-01 then.
  bool get isLinkFlow =>
      _stage == RecoveryStage.newPassword || _stage == RecoveryStage.linkError;

  /// Opens the email form ("Forgot password", "Request a new link"). Leaving
  /// the link flow this way drops the recovery session (PR149-02).
  void showRequestForm() {
    final wasLinkFlow = isLinkFlow;
    _go(RecoveryStage.requestForm);
    if (wasLinkFlow) unawaited(_auth.cancelPasswordReset());
  }

  /// Returns to the sign-in form. From the new-password form or the link
  /// error it also drops the recovery session without changing the password
  /// (PR149-02); the repository does nothing when none is held.
  Future<void> backToSignIn() async {
    final wasLinkFlow = isLinkFlow;
    _go(RecoveryStage.signIn);
    if (wasLinkFlow) await _auth.cancelPasswordReset();
  }

  /// Asks for a reset email. The confirmation is the same for every address
  /// that passes the shape check (AC-14.35).
  Future<bool> requestReset(String email) => _run(() async {
    await _auth.requestPasswordReset(email: email);
    _requestedEmail = email.trim();
    _stage = RecoveryStage.requestSent;
  });

  /// Saves the new password and returns to the sign-in form (AC-14.36).
  Future<bool> saveNewPassword(String password) => _run(() async {
    try {
      await _auth.completePasswordReset(newPassword: password);
    } on AuthRecoveryLinkFailure {
      // The recovery session is gone: the user needs a new link (AC-14.37).
      _stage = RecoveryStage.linkError;
      rethrow;
    }
    _stage = RecoveryStage.signIn;
    _passwordChanged = true;
  });

  /// Handles a reset link. Links are handled in the order they arrive.
  Future<void> handleLink(Uri link) {
    final result = _linkQueue.then((_) => _openLink(link));
    _linkQueue = result;
    return result;
  }

  /// Forgets [failure], for example when the user edits a field.
  void clearFailure() {
    if (_failure == null) return;
    _failure = null;
    _notify();
  }

  Future<void> _openLink(Uri link) async {
    _isBusy = true;
    _failure = null;
    _notify();
    try {
      final outcome = await _auth.openRecoveryLink(link);
      if (outcome == RecoveryLinkOutcome.passwordFormReady) {
        _stage = RecoveryStage.newPassword;
        _passwordChanged = false;
      }
    } on AppFailure catch (failure) {
      _failure = failure;
      _stage = RecoveryStage.linkError;
    } on Object catch (error) {
      _failure = AuthUnavailableFailure(detail: error.runtimeType.toString());
      _stage = RecoveryStage.linkError;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (_isBusy) return false;
    _isBusy = true;
    _failure = null;
    _passwordChanged = false;
    _notify();
    try {
      await action();
      return true;
    } on AppFailure catch (failure) {
      _failure = failure;
      return false;
    } on Object catch (error) {
      _failure = AuthUnavailableFailure(detail: error.runtimeType.toString());
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  void _go(RecoveryStage stage) {
    _stage = stage;
    _failure = null;
    _passwordChanged = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
