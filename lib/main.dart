import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/dependencies.dart';

/// Starts Porta.
///
/// The composition root ([AppDependencies.create]) builds every long-lived
/// object from the build-time configuration, then [PortaApp] shows the UI.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PortaApp(dependencies: await AppDependencies.create()));
}
