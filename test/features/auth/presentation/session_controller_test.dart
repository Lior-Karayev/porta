import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_failure.dart';
import 'package:porta/features/auth/presentation/session_controller.dart';

import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/test_device.dart';

void main() {
  late TestDevice device;
  late SpyAuthRepository repo;
  late SessionController controller;

  setUp(() {
    device = TestDevice();
    repo = SpyAuthRepository(device.openApp());
    controller = SessionController(authRepository: repo);
    addTearDown(controller.dispose);
  });

  test('starts signed out', () {
    expect(controller.isSignedIn, isFalse);
    expect(controller.session, isNull);
    expect(controller.role, isNull);
    expect(controller.isBusy, isFalse);
    expect(controller.lastFailure, isNull);
  });

  test('sign-in updates the session, role and listeners', () async {
    var notifications = 0;
    controller.addListener(() => notifications++);

    final ok = await controller.signIn(
      email: residentEmail,
      password: demoPassword,
    );

    expect(ok, isTrue);
    expect(controller.isSignedIn, isTrue);
    expect(controller.role, UserRole.resident);
    expect(controller.lastFailure, isNull);
    expect(controller.isBusy, isFalse);
    expect(notifications, greaterThan(0));
  });

  test('wrong credentials set lastFailure and stay signed out', () async {
    final ok = await controller.signIn(email: residentEmail, password: 'bad');
    expect(ok, isFalse);
    expect(controller.isSignedIn, isFalse);
    expect(controller.lastFailure, isA<InvalidCredentialsFailure>());
    expect(controller.isBusy, isFalse);
  });

  test('a new attempt clears the previous failure; clearFailure too', () async {
    await controller.signIn(email: residentEmail, password: 'bad');
    expect(controller.lastFailure, isNotNull);
    await controller.signIn(email: residentEmail, password: demoPassword);
    expect(controller.lastFailure, isNull);

    await controller.signOut();
    await controller.signIn(email: residentEmail, password: 'bad');
    controller.clearFailure();
    expect(controller.lastFailure, isNull);
  });

  test('sign-up signs the new resident in', () async {
    final ok = await controller.signUp(
      fullName: 'Noa Levi',
      email: 'noa@example.com',
      password: 'long-enough-1',
    );
    expect(ok, isTrue);
    expect(controller.session!.user.fullName, 'Noa Levi');
    expect(controller.role, UserRole.resident);
  });

  test('sign-up failures are stored: duplicate email, invalid input', () async {
    expect(
      await controller.signUp(
        fullName: 'X',
        email: residentEmail,
        password: 'long-enough-1',
      ),
      isFalse,
    );
    expect(controller.lastFailure, isA<EmailAlreadyUsedFailure>());

    await controller.signUp(fullName: '', email: 'bad', password: '1');
    final failure = controller.lastFailure;
    expect(failure, isA<InvalidInputFailure>());
    expect((failure! as InvalidInputFailure).fields, hasLength(3));
  });

  test('an unexpected exception becomes AuthUnavailableFailure', () async {
    final broken = SessionController(authRepository: _ThrowingRepository());
    addTearDown(broken.dispose);
    expect(await broken.signIn(email: 'a@b.co', password: 'x'), isFalse);
    expect(broken.lastFailure, isA<AuthUnavailableFailure>());
    expect(broken.isBusy, isFalse);
  });

  test('a second request while one is running is ignored (AC-14.11)', () async {
    repo.gate = Completer<void>();
    final first = controller.signIn(
      email: residentEmail,
      password: demoPassword,
    );
    expect(controller.isBusy, isTrue);
    final second = await controller.signIn(
      email: residentEmail,
      password: demoPassword,
    );
    expect(second, isFalse);
    repo.gate!.complete();
    expect(await first, isTrue);
    expect(repo.signInCalls, 1);
    expect(controller.isBusy, isFalse);
  });

  test('sign-out clears the session', () async {
    await controller.signIn(email: residentEmail, password: demoPassword);
    await controller.signOut();
    expect(controller.isSignedIn, isFalse);
    expect(controller.role, isNull);
  });

  test('restore() picks up the saved session of an earlier app run', () async {
    await device.openApp().signIn(email: adminEmail, password: demoPassword);
    final reopened = SessionController(authRepository: device.openApp());
    addTearDown(reopened.dispose);
    expect(reopened.isSignedIn, isFalse);
    await reopened.restore();
    expect(reopened.role, UserRole.admin);
  });

  test('follows changes that happen in the repository', () async {
    await repo.inner.signIn(email: residentEmail, password: demoPassword);
    await Future<void>.delayed(Duration.zero);
    expect(controller.isSignedIn, isTrue);
    await repo.inner.signOut();
    await Future<void>.delayed(Duration.zero);
    expect(controller.isSignedIn, isFalse);
  });

  test('notifies listeners only when the session really changes', () async {
    await controller.signIn(email: residentEmail, password: demoPassword);
    var notifications = 0;
    controller.addListener(() => notifications++);
    await controller.restore(); // same user; time has not moved
    expect(notifications, 0);
  });

  test('does not notify after dispose', () async {
    final other = SessionController(authRepository: device.openApp());
    other.dispose();
    // A late event from the repository must not throw.
    await device.openApp().signIn(email: residentEmail, password: demoPassword);
  });

  group('refresh (P-F01.3)', () {
    late FakeBackendAuthRepository backend;
    late SessionController signedIn;

    setUp(() async {
      backend = FakeBackendAuthRepository()..latency = null;
      signedIn = SessionController(authRepository: backend);
      addTearDown(signedIn.dispose);
      await signedIn.signIn(
        email: FakeBackendAuthRepository.adminEmail,
        password: FakeBackendAuthRepository.password,
      );
    });

    test('takes the new role and membership', () async {
      expect(signedIn.isApprovedAdmin, isTrue);
      backend.setMembership(
        FakeBackendAuthRepository.adminEmail,
        status: MembershipStatus.removed,
      );

      expect(await signedIn.refresh(), isTrue);

      expect(signedIn.isApprovedAdmin, isFalse);
      expect(signedIn.membershipStatus, MembershipStatus.removed);
    });

    test('a failed read is reported and changes nothing', () async {
      backend.refreshError = const AuthUnavailableFailure();

      expect(await signedIn.refresh(), isFalse);

      expect(signedIn.isSignedIn, isTrue);
      expect(signedIn.isApprovedAdmin, isTrue);
    });

    test('signed out: there is nothing to read', () async {
      expect(await controller.refresh(), isTrue);
      expect(controller.isSignedIn, isFalse);
    });
  });
}

class _ThrowingRepository extends FakeBackendAuthRepository {
  @override
  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) => throw StateError('boom');
}
