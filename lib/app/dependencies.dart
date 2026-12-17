import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../core/config/build_flavor.dart';
import '../core/local_seed/local_seed.dart';
import '../core/time/clock.dart';
import '../features/activity/data/local/local_access_event_store.dart';
import '../features/activity/data/local/local_notification_settings.dart';
import '../features/activity/domain/access_event_repository.dart';
import '../features/activity/domain/notification_settings.dart';
import '../features/ai_draft/data/local/local_draft_repository.dart';
import '../features/ai_draft/data/local/local_rule_based_draft_service.dart';
import '../features/ai_draft/domain/ai_draft_service.dart';
import '../features/ai_draft/domain/draft_context.dart';
import '../features/ai_draft/domain/draft_repository.dart';
import '../features/ai_draft/domain/draft_sanitizer.dart';
import '../features/ai_draft/domain/fallback_draft_service.dart';
import '../features/auth/data/local/local_auth_repository.dart';
import '../features/auth/data/local/local_session_store.dart';
import '../features/auth/data/local/local_string_storage.dart';
import '../features/auth/data/local/local_user_store.dart';
import '../features/auth/domain/app_user.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/session_controller.dart';
import '../features/community/data/local/local_community_context.dart';
import '../features/community/data/local/local_gate_repository.dart';
import '../features/community/domain/community_context.dart';
import '../features/community/domain/gate_repository.dart';
import '../features/invitations/data/local/local_invitation_repository.dart';
import '../features/invitations/data/platform_share_service.dart';
import '../features/invitations/domain/invitation_repository.dart';
import '../features/invitations/domain/share_service.dart';
import '../features/permissions/data/local/local_permission_repository.dart';
import '../features/permissions/domain/permission_repository.dart';
import 'draft_conversion.dart';

/// The composition root: the one place that creates the app's long-lived
/// objects and decides which implementation of each dependency is used.
///
/// Screens never create repositories or controllers themselves. They read
/// them from the widget tree (`context.read<T>()`), where `PortaApp`
/// registers them with `provider`. Tests build their own [AppDependencies]
/// with fakes, so every screen can be tested without a backend. Replacing
/// the authentication backend means changing only this file (AC-14.20).
///
/// To add a feature: create its repositories and controllers here, add a
/// field for each, and register them in `PortaApp`.
class AppDependencies {
  /// Creates the dependencies from explicit parts (used by tests).
  AppDependencies({
    required this.config,
    required this.authRepository,
    required this.gateRepository,
    required this.session,
    required this.clock,
    required this.aiDraftService,
    required this.draftRepository,
    required this.draftContext,
    this.permissionRepository,
    this.communityContext,
    this.draftConversionLauncher,
    this.invitationRepository,
    this.shareService,
    this.accessEventRepository,
    this.demoAccessEventRecorder,
    this.notificationSettings,
    this.isDemoMode = false,
    this.debugCredentials,
    this.onDispose,
  });

  /// Creates the dependencies for a real app run, following D-60.
  ///
  /// The backend comes from `PORTA_BACKEND` and the build flavor (see
  /// `AppConfig.fromEnvironment`): development defaults to local and may
  /// select Supabase, demo is local only, production is Supabase only.
  /// `AppConfig` throws `BackendConfigException` for an invalid choice
  /// (`local` in production, `supabase` in demo, an unknown value, or a
  /// missing or non-https `SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY`).
  ///
  /// Throws [UnsupportedError], before touching any storage, when:
  /// - the local backend is requested in a production build (the demo-only
  ///   backend must never run there, AC-14.17); or
  /// - the Supabase backend is requested: no adapter exists in this build yet,
  ///   and the app never falls back to the local backend instead. A production
  ///   build therefore refuses to start until the adapter exists.
  ///
  /// [userStorage] and [sessionStorage] default to `shared_preferences` and
  /// the platform's secure storage; tests pass in-memory storage.
  static Future<AppDependencies> create({
    required BuildFlavor flavor,
    AppConfig? config,
    LocalStringStorage? userStorage,
    LocalStringStorage? sessionStorage,
    SharedPreferences? draftStorage,
    Clock clock = const SystemClock(),
    LocalSeed seed = LocalSeed.demo,
  }) async {
    final appConfig = config ?? AppConfig.fromEnvironment(flavor);
    switch (appConfig.backendKind) {
      case BackendKind.supabase:
        // Fail fast, with no fallback: choosing the real backend must never
        // end up running on demo data. The adapter arrives in a later sprint
        // (integration guide §4.1a). The message holds no URL or key.
        throw UnsupportedError(
          'Supabase backend not available in this build yet: refusing to '
          'start. It does not fall back to the local backend.',
        );
      case BackendKind.local:
        if (!flavor.allowsLocalBackend) {
          throw UnsupportedError(
            'Production build without a backend: refusing to start (AC-14.17).',
          );
        }
        final resident = seed.users.firstWhere(
          (user) => user.role == UserRole.resident,
        );
        final auth = LocalAuthRepository(
          seed: seed,
          clock: clock,
          users: LocalUserStore(
            userStorage ?? await openSharedPreferencesStorage(),
          ),
          session: LocalSessionStore(sessionStorage ?? createSecureStorage()),
        );
        if (appConfig.debugStartSignedIn && flavor.allowsDebugSignInBypass) {
          await auth.signIn(email: resident.email, password: resident.password);
        }
        final gateRepository = LocalGateRepository(seed: seed);
        final session = SessionController(authRepository: auth);
        final preferences =
            draftStorage ?? await SharedPreferences.getInstance();
        // P-F02 local slice (demo-only, PD-F02-3). The owner comes from the
        // session each time, never from the screens (FD-02.01).
        final permissions = LocalPermissionRepository(
          storage: preferences,
          clock: clock,
          currentUser: () => session.session?.user,
          gates: gateRepository,
          community: LocalCommunityContext(seed: seed),
        );
        // P-F05 local slice (demo-only, D-53): the history and the demo
        // recorder that stands in for P-F04's server writes.
        final activity = LocalAccessEventStore(
          storage: preferences,
          clock: clock,
          currentUser: () => session.session?.user,
        );
        return AppDependencies(
          config: appConfig,
          isDemoMode: true,
          debugCredentials: flavor.allowsDebugSignInBypass
              ? (email: resident.email, password: resident.password)
              : null,
          authRepository: auth,
          gateRepository: gateRepository,
          session: session,
          clock: clock,
          // No remote engine: the local parser drafts and no network call is
          // made (AC-13.28). A free AI engine is added here later (D-50).
          aiDraftService: FallbackDraftService(
            local: const LocalRuleBasedDraftService(),
            sanitize: sanitizeDraft,
          ),
          draftRepository: LocalDraftRepository(
            storage: preferences,
            clock: clock,
          ),
          permissionRepository: permissions,
          communityContext: LocalCommunityContext(seed: seed),
          // P-F03 local slice (demo-only, PD-F03-4): the stand-in for the
          // server's create_invitation, and the device's share sheet.
          invitationRepository: LocalInvitationRepository(
            storage: preferences,
            clock: clock,
            currentUser: () => session.session?.user,
            permissions: permissions,
          ),
          shareService: const PlatformShareService(),
          accessEventRepository: activity,
          demoAccessEventRecorder: activity,
          notificationSettings: LocalNotificationSettings(
            storage: preferences,
            currentUser: () => session.session?.user,
          ),
          draftConversionLauncher: openDraftConversion,
          draftContext: await sessionDraftContext(
            session: session,
            gateRepository: gateRepository,
            community: seed.community,
          ),
          onDispose: () => unawaited(auth.dispose()),
        );
    }
  }

  /// Build-time configuration.
  final AppConfig config;

  /// Registers, signs in and out, and restores users.
  final AuthRepository authRepository;

  /// Reads the gates of a community.
  final GateRepository gateRepository;

  /// Who is signed in; the router's redirect listens to it.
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

  /// Creates and changes permissions (P-F02), or null when the app is built
  /// without P-F02. Home then keeps its empty state and S-03 its
  /// placeholder, so P-F06 works on its own (AC-13.23).
  final PermissionRepository? permissionRepository;

  /// The community and its time zone (PD-F02-20), or null when no feature
  /// needs it.
  final CommunityContext? communityContext;

  /// Opens S-03 for a saved draft (P-F02 §8.3), or null when P-F02 is not
  /// wired; P-F06's editor then shows no "Create permission" button.
  final DraftConversionLauncher? draftConversionLauncher;

  /// Reads a permission's invitation link (P-F03), or null when the app is
  /// built without P-F03. Then S-03 opens S-04 after a save, and S-04 shows
  /// no Share button (P-F02 §8.4).
  final InvitationRepository? invitationRepository;

  /// The native share sheet and the clipboard (P-F03). Set together with
  /// [invitationRepository].
  final ShareService? shareService;

  /// Reads the activity history (P-F05), or null when the app is built
  /// without P-F05; the Activity tab then stays a placeholder.
  final AccessEventRepository? accessEventRepository;

  /// **Demo only.** Simulates gate requests until P-F04 exists (D-53).
  /// Null in any build without the local backend.
  final DemoAccessEventRecorder? demoAccessEventRecorder;

  /// The S-12 switch for all entry notifications (P-F05), or null when the
  /// app is built without P-F05.
  final NotificationSettings? notificationSettings;

  /// Whether the demo-only backend is in use, so S-01 and S-02 show the
  /// "Demo Mode" label (AC-14.18).
  final bool isDemoMode;

  /// The demo resident's credentials for the debug sign-in button, or null.
  /// Set only in a development build (`BuildFlavor.allowsDebugSignInBypass`).
  final ({String email, String password})? debugCredentials;

  /// Releases implementation resources, or null when there are none.
  final void Function()? onDispose;

  /// Releases resources held by the dependencies.
  void dispose() {
    session.dispose();
    onDispose?.call();
  }
}

/// Builds the [DraftContextProvider] for the local backend.
///
/// The owner is **the signed-in user's real ID**, read from the session each
/// time the context is asked for, so a different user gets a different set of
/// drafts (AC-13.21). When nobody is signed in it throws
/// [NoSignedInUser]; there is no placeholder user. The gate names and time
/// zone are those of the user's community.
///
/// The gates are read once here, because [DraftContextProvider] is
/// synchronous. The local backend has a single demo [community]; a backend
/// adapter would look the gates up per community.
Future<DraftContextProvider> sessionDraftContext({
  required SessionController session,
  required GateRepository gateRepository,
  required SeedCommunity community,
}) async {
  List<String> gateNames;
  try {
    final gates = await gateRepository.listActiveGates(
      communityId: community.id,
    );
    gateNames = [for (final gate in gates) gate.name];
  } on Object {
    // Drafting still works without gate names: the resident picks the gate.
    gateNames = const [];
  }
  return () {
    final user = session.session?.user;
    if (user == null) throw const NoSignedInUser();
    final inCommunity = user.communityId == community.id;
    return DraftContext(
      ownerUserId: user.id,
      timeZone: community.timeZone,
      activeGateNames: inCommunity ? gateNames : const [],
    );
  };
}
