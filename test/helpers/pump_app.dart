import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/app.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/app/router.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/features/auth/presentation/session_controller.dart';

/// Builds [AppDependencies] with a fake in-memory session for tests.
AppDependencies fakeDependencies({bool signedIn = true}) => AppDependencies(
  config: const AppConfig(),
  session: SessionController(initiallySignedIn: signedIn),
);

/// Starts the whole app and waits for the first frame and navigation.
///
/// [locale] forces a language; Hebrew is right to left.
Future<AppDependencies> pumpPortaApp(
  WidgetTester tester, {
  bool signedIn = true,
  Locale locale = const Locale('en'),
  String initialLocation = AppRoutes.homePath,
}) async {
  final dependencies = fakeDependencies(signedIn: signedIn);
  addTearDown(dependencies.dispose);
  await tester.pumpWidget(
    PortaApp(
      dependencies: dependencies,
      locale: locale,
      initialLocation: initialLocation,
    ),
  );
  await tester.pumpAndSettle();
  return dependencies;
}
