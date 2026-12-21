import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/domain/recovery_link.dart';
import 'package:porta/features/auth/presentation/password_recovery_controller.dart';

import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_recovery_link_source.dart';

final _link = Uri.parse('il.ac.kinneret.porta://recovery-callback/?code=x');

void main() {
  late FakeBackendAuthRepository auth;
  late PasswordRecoveryController controller;

  setUp(() {
    auth = FakeBackendAuthRepository()..latency = null;
    controller = PasswordRecoveryController(authRepository: auth);
  });
  tearDown(() => controller.dispose());

  test('starts on the sign-in form', () {
    expect(controller.stage, RecoveryStage.signIn);
    expect(controller.isBusy, isFalse);
    expect(controller.failure, isNull);
    expect(controller.isLinkFlow, isFalse);
  });

  group('request', () {
    test('"Forgot password" opens the email form; back returns', () async {
      controller.showRequestForm();
      expect(controller.stage, RecoveryStage.requestForm);
      await controller.backToSignIn();
      expect(controller.stage, RecoveryStage.signIn);
      expect(auth.cancelCalls, 0, reason: 'no recovery session to drop');
    });

    test('a request shows the confirmation with the typed address', () async {
      controller.showRequestForm();
      expect(await controller.requestReset('  a@b.co '), isTrue);
      expect(controller.stage, RecoveryStage.requestSent);
      expect(controller.requestedEmail, 'a@b.co');
      expect(auth.resetRequests, ['  a@b.co ']);
    });

    test('a failure keeps the form and exposes the failure', () async {
      controller.showRequestForm();
      auth.nextResetError = const AuthRateLimitedFailure();
      expect(await controller.requestReset('a@b.co'), isFalse);
      expect(controller.stage, RecoveryStage.requestForm);
      expect(controller.failure, isA<AuthRateLimitedFailure>());
      expect(controller.isBusy, isFalse);

      // The next try clears the old failure.
      expect(await controller.requestReset('a@b.co'), isTrue);
      expect(controller.failure, isNull);
    });

    test('an unexpected error is auth-unavailable', () async {
      controller.showRequestForm();
      auth.nextResetError = StateError('boom');
      expect(await controller.requestReset('a@b.co'), isFalse);
      expect(controller.failure, isA<AuthUnavailableFailure>());
    });

    test('a double tap makes one request (AC-14.11)', () async {
      auth.latency = const Duration(milliseconds: 5);
      controller.showRequestForm();
      final first = controller.requestReset('a@b.co');
      expect(controller.isBusy, isTrue);
      expect(await controller.requestReset('a@b.co'), isFalse);
      await first;
      expect(auth.resetRequests, hasLength(1));
    });
  });

  group('link', () {
    test('an accepted link opens the new-password form', () async {
      await controller.handleLink(_link);
      expect(controller.stage, RecoveryStage.newPassword);
      expect(controller.isLinkFlow, isTrue);
      expect(controller.failure, isNull);
    });

    test('a link error shows the link-error state with the failure', () async {
      auth.nextLinkResult = const AuthRecoveryLinkFailure();
      await controller.handleLink(_link);
      expect(controller.stage, RecoveryStage.linkError);
      expect(controller.failure, isA<AuthRecoveryLinkFailure>());
      expect(controller.isLinkFlow, isTrue);
    });

    test('an ignored link changes nothing', () async {
      controller.showRequestForm();
      auth.nextLinkResult = RecoveryLinkOutcome.ignored;
      await controller.handleLink(_link);
      expect(controller.stage, RecoveryStage.requestForm);
    });

    test(
      '"request a new link" leaves the link error for the email form',
      () async {
        auth.nextLinkResult = const AuthRecoveryLinkFailure();
        await controller.handleLink(_link);
        controller.showRequestForm();
        expect(controller.stage, RecoveryStage.requestForm);
        expect(controller.failure, isNull);
        expect(controller.isLinkFlow, isFalse);
      },
    );

    test(
      'links from the source are handled in order, as they arrive',
      () async {
        final source = FakeRecoveryLinkSource();
        addTearDown(source.close);
        final fromSource = PasswordRecoveryController(
          authRepository: auth,
          links: source.links,
        );
        addTearDown(fromSource.dispose);

        auth.nextLinkResult = const AuthRecoveryLinkFailure();
        source.open(_link);
        source.open(_link);
        await Future<void>.delayed(Duration.zero);
        await fromSource.handleLink(_link);
        // First link failed, the second opened the form, the third (above) too.
        expect(fromSource.stage, RecoveryStage.newPassword);
      },
    );
  });

  group('new password', () {
    test('saving returns to sign-in and says the password changed', () async {
      await controller.handleLink(_link);
      expect(await controller.saveNewPassword('long-enough-1'), isTrue);
      expect(controller.stage, RecoveryStage.signIn);
      expect(controller.passwordChanged, isTrue);
      expect(auth.savedPasswords, ['long-enough-1']);
      expect(controller.isLinkFlow, isFalse);
    });

    test('the confirmation disappears at the next step', () async {
      await controller.handleLink(_link);
      await controller.saveNewPassword('long-enough-1');
      controller.showRequestForm();
      expect(controller.passwordChanged, isFalse);
    });

    test('an input failure keeps the form and the session', () async {
      await controller.handleLink(_link);
      auth.nextSaveError = const InvalidInputFailure({AuthInputField.password});
      expect(await controller.saveNewPassword('long-enough-1'), isFalse);
      expect(controller.stage, RecoveryStage.newPassword);
      expect(controller.failure, isA<InvalidInputFailure>());
    });

    test('a rate limit keeps the form (retry later)', () async {
      await controller.handleLink(_link);
      auth.nextSaveError = const AuthRateLimitedFailure();
      expect(await controller.saveNewPassword('long-enough-1'), isFalse);
      expect(controller.stage, RecoveryStage.newPassword);
      expect(controller.failure, isA<AuthRateLimitedFailure>());
    });

    test('an ended recovery session moves to the link error', () async {
      await controller.handleLink(_link);
      auth.nextSaveError = const AuthRecoveryLinkFailure();
      expect(await controller.saveNewPassword('long-enough-1'), isFalse);
      expect(controller.stage, RecoveryStage.linkError);
      expect(controller.failure, isA<AuthRecoveryLinkFailure>());
    });

    test(
      'every exit of the link flow drops the recovery session (PR149-02)',
      () async {
        // From the link error, "Back to sign in".
        auth.nextLinkResult = const AuthRecoveryLinkFailure();
        await controller.handleLink(_link);
        await controller.backToSignIn();
        expect(auth.cancelCalls, 1);

        // From the link error, "Request a new link".
        auth.nextLinkResult = const AuthRecoveryLinkFailure();
        await controller.handleLink(_link);
        controller.showRequestForm();
        await Future<void>.delayed(Duration.zero);
        expect(auth.cancelCalls, 2);

        // From the new-password form, "Request a new link" is not offered, but
        // the email form route also drops the session.
        await controller.handleLink(_link);
        controller.showRequestForm();
        await Future<void>.delayed(Duration.zero);
        expect(auth.cancelCalls, 3);

        // Outside the link flow nothing is cancelled.
        controller.showRequestForm();
        await controller.backToSignIn();
        expect(auth.cancelCalls, 3);
      },
    );

    test('a failing second link while the form is open keeps the exit '
        'working: leaving still drops the session', () async {
      await controller.handleLink(_link);
      auth.nextLinkResult = const AuthRecoveryLinkFailure();
      await controller.handleLink(_link);
      expect(controller.stage, RecoveryStage.linkError);
      await controller.backToSignIn();
      expect(auth.cancelCalls, 1);
    });

    test('leaving the form drops the recovery session', () async {
      await controller.handleLink(_link);
      await controller.backToSignIn();
      expect(controller.stage, RecoveryStage.signIn);
      expect(auth.cancelCalls, 1);
    });
  });

  test('a result that arrives after dispose notifies nobody', () async {
    auth.latency = const Duration(milliseconds: 5);
    var notified = 0;
    final other = PasswordRecoveryController(authRepository: auth)
      ..addListener(() => notified++);
    final pending = other.requestReset('a@b.co');
    final before = notified;
    other.dispose();
    await pending;
    expect(notified, before);
  });
}
