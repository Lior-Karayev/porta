import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/app.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/app/router.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/local_seed/local_seed.dart';
import 'package:porta/features/auth/domain/auth_repository.dart';
import 'package:porta/features/auth/presentation/session_controller.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';

import 'test_device.dart';

/// The demo resident's email.
const residentEmail = 'resident@porta.local';

/// The demo administrator's email.
const adminEmail = 'admin@porta.local';

/// The demo password.
const demoPassword = LocalSeed.demoPassword;

/// Builds [AppDependencies] for a test, the way the composition root does.
///
/// By default it uses a `LocalAuthRepository` over [device] (a new device if
/// none is given). Pass [authRepository] to swap the implementation
/// (AC-14.20). [signedIn] signs in the demo resident first, then restores
/// the session like `main()` does.
Future<AppDependencies> buildDependencies({
  AuthRepository? authRepository,
  TestDevice? device,
  bool signedIn = false,
  bool isDemoMode = true,
  AppConfig config = const AppConfig(),
  ({String email, String password})? debugCredentials,
}) async {
  final repository = authRepository ?? (device ?? TestDevice()).openApp();
  if (signedIn) {
    await repository.signIn(email: residentEmail, password: demoPassword);
  }
  final session = SessionController(authRepository: repository);
  await session.restore();
  return AppDependencies(
    config: config,
    authRepository: repository,
    gateRepository: const LocalGateRepository(seed: LocalSeed.demo),
    session: session,
    isDemoMode: isDemoMode,
    debugCredentials: debugCredentials,
  );
}

/// Starts the whole app over [dependencies] and waits for the first frame
/// and navigation.
Future<void> pumpAppWith(
  WidgetTester tester,
  AppDependencies dependencies, {
  Locale locale = const Locale('en'),
  String initialLocation = AppRoutes.homePath,
}) async {
  addTearDown(dependencies.dispose);
  await tester.pumpWidget(
    PortaApp(
      dependencies: dependencies,
      locale: locale,
      initialLocation: initialLocation,
    ),
  );
  await tester.pumpAndSettle();
}

/// Builds the dependencies with [buildDependencies] and starts the app.
///
/// [locale] forces a language; Hebrew is right to left.
Future<AppDependencies> pumpPortaApp(
  WidgetTester tester, {
  bool signedIn = true,
  TestDevice? device,
  AuthRepository? authRepository,
  bool isDemoMode = true,
  AppConfig config = const AppConfig(),
  ({String email, String password})? debugCredentials,
  Locale locale = const Locale('en'),
  String initialLocation = AppRoutes.homePath,
}) async {
  final dependencies = await buildDependencies(
    authRepository: authRepository,
    device: device,
    signedIn: signedIn,
    isDemoMode: isDemoMode,
    config: config,
    debugCredentials: debugCredentials,
  );
  await pumpAppWith(
    tester,
    dependencies,
    locale: locale,
    initialLocation: initialLocation,
  );
  return dependencies;
}
