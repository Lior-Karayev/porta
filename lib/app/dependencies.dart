import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../core/time/clock.dart';
import '../features/ai_draft/data/local/local_draft_repository.dart';
import '../features/ai_draft/data/local/local_rule_based_draft_service.dart';
import '../features/ai_draft/domain/ai_draft_service.dart';
import '../features/ai_draft/domain/draft_context.dart';
import '../features/ai_draft/domain/draft_repository.dart';
import '../features/ai_draft/domain/draft_sanitizer.dart';
import '../features/ai_draft/domain/fallback_draft_service.dart';
import '../features/auth/presentation/session_controller.dart';

/// The composition root: the one place that creates the app's long-lived
/// objects and decides which implementation of each dependency is used.
///
/// Screens never create repositories or controllers themselves. They read
/// them from the widget tree (`context.read<T>()`), where `PortaApp`
/// registers them with `provider`. Tests build their own [AppDependencies]
/// with fakes, so every screen can be tested without a backend.
///
/// To add a feature: create its repositories and controllers here, add a
/// field for each, and register them in `PortaApp`.
class AppDependencies {
  /// Creates the dependencies from explicit parts (used by tests).
  AppDependencies({
    required this.config,
    required this.session,
    required this.clock,
    required this.aiDraftService,
    required this.draftRepository,
    required this.draftContext,
  });

  /// Creates the dependencies for a real app run, based on [config].
  static Future<AppDependencies> create({AppConfig? config}) async {
    final appConfig = config ?? AppConfig.fromEnvironment();
    switch (appConfig.backendKind) {
      case BackendKind.local:
        const clock = SystemClock();
        return AppDependencies(
          config: appConfig,
          session: SessionController(
            initiallySignedIn: appConfig.debugStartSignedIn,
          ),
          clock: clock,
          // No remote engine: the local parser drafts and no network call is
          // made (AC-13.28). A free AI engine is added here later (D-50).
          aiDraftService: FallbackDraftService(
            local: const LocalRuleBasedDraftService(),
            sanitize: sanitizeDraft,
          ),
          draftRepository: LocalDraftRepository(
            storage: await SharedPreferences.getInstance(),
            clock: clock,
          ),
          // TODO(LIO-8): read the user from AuthRepository and the gates from
          // GateRepository. These are the demo seed values (BACKEND_ARCHITECTURE §6).
          draftContext: () => const DraftContext(
            ownerUserId: 'user-resident',
            timeZone: 'Asia/Jerusalem',
            activeGateNames: ['Main gate'],
          ),
        );
    }
  }

  /// Build-time configuration.
  final AppConfig config;

  /// The signed-in flag the router's redirect listens to.
  ///
  /// LIO-8 replaces the body of [SessionController] (or this field) with the
  /// real authentication state.
  final SessionController session;

  /// Tells the time. Drafts judge "today" against this, not the device.
  final Clock clock;

  /// Turns the resident's words into a draft (P-F06). Wired to
  /// `FallbackDraftService`; screens only know this interface.
  final AiDraftService aiDraftService;

  /// Saves drafts on this device (P-F06).
  final DraftRepository draftRepository;

  /// The signed-in user, time zone and active gates that drafts need.
  final DraftContextProvider draftContext;

  /// Releases resources held by the dependencies.
  void dispose() {
    session.dispose();
  }
}
