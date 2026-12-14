import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/app.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/app/router.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/time/clock.dart';
import 'package:porta/features/ai_draft/data/local/local_draft_repository.dart';
import 'package:porta/features/ai_draft/data/local/local_rule_based_draft_service.dart';
import 'package:porta/features/ai_draft/domain/ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/draft_context.dart';
import 'package:porta/features/ai_draft/domain/draft_repository.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:porta/features/auth/presentation/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A clock that tells a fixed time, for deterministic drafts.
class FixedClock implements Clock {
  /// Creates a clock stuck at [instant].
  const FixedClock(this.instant);

  /// The time this clock always returns.
  final DateTime instant;

  @override
  DateTime now() => instant;
}

/// Sunday 13 Dec 2026, 09:00: the fixed context of P-F06 §9.2.
final DateTime testNow = DateTime(2026, 12, 13, 9);

/// Builds [AppDependencies] with fakes for tests: an in-memory session, the
/// real local draft engine over in-memory storage, and a fixed clock.
///
/// There is **no P-F02 provider** here (AC-13.23). Pass [aiDraftService],
/// [draftRepository] or [owner] to replace a part.
Future<AppDependencies> fakeDependencies({
  bool signedIn = true,
  AiDraftService? aiDraftService,
  DraftRepository? draftRepository,
  String owner = 'user-a',
  List<String> gates = const ['Main'],
}) async {
  SharedPreferences.setMockInitialValues({});
  final clock = FixedClock(testNow);
  return AppDependencies(
    config: const AppConfig(),
    session: SessionController(initiallySignedIn: signedIn),
    clock: clock,
    aiDraftService:
        aiDraftService ??
        FallbackDraftService(
          local: const LocalRuleBasedDraftService(),
          sanitize: sanitizeDraft,
        ),
    draftRepository:
        draftRepository ??
        LocalDraftRepository(
          storage: await SharedPreferences.getInstance(),
          clock: clock,
        ),
    draftContext: () => DraftContext(
      ownerUserId: owner,
      timeZone: 'Asia/Jerusalem',
      activeGateNames: gates,
    ),
  );
}

/// Starts the whole app and waits for the first frame and navigation.
///
/// [locale] forces a language; Hebrew is right to left.
Future<AppDependencies> pumpPortaApp(
  WidgetTester tester, {
  bool signedIn = true,
  Locale locale = const Locale('en'),
  String initialLocation = AppRoutes.homePath,
  AppDependencies? dependencies,
}) async {
  dependencies ??= await fakeDependencies(signedIn: signedIn);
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
