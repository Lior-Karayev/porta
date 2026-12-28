import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/dependencies.dart';
import 'core/config/build_flavor.dart';

/// Starts Porta.
///
/// 1. Decides the [BuildFlavor] from the build mode (debug, profile or
///    release) and the explicit demo flag
///    (`--dart-define=PORTA_DEMO=true`). This is the only place that reads
///    `PORTA_DEMO`.
/// 2. The composition root ([AppDependencies.create]) builds every
///    long-lived object. A production build always uses the Supabase backend:
///    `PORTA_BACKEND=local` is rejected there (AC-14.17), and a missing or
///    invalid Supabase configuration (no `https` URL, no publishable key)
///    refuses to start. It never falls back to the demo-only local backend.
///    The one Supabase client is created here, with no network call
///    (INF.1).
/// 3. The saved session is restored **before** the first route is shown, so
///    a signed-in user lands on Home without a flash of the sign-in screen.
///    Then saved permissions of anybody else are deleted (P-F02.2).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final flavor = BuildFlavor.resolve(
    isDebugBuild: kDebugMode,
    isReleaseBuild: kReleaseMode,
    demoFlag: const bool.fromEnvironment('PORTA_DEMO'),
  );
  final dependencies = await AppDependencies.create(flavor: flavor);
  await dependencies.session.restore();
  await dependencies.onSessionRestored?.call();
  runApp(PortaApp(dependencies: dependencies));
}
