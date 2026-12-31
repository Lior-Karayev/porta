import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/backend/server_status.dart';
import '../core/backend/supabase_client_factory.dart';
import '../core/backend/supabase_server_status_service.dart';
import '../core/config/app_config.dart';
import '../core/config/build_flavor.dart';
import '../core/connectivity/connectivity_monitor.dart';
import '../core/local_seed/local_seed.dart';
import '../core/time/clock.dart';
import '../features/activity/data/activity_cache_cleaner.dart';
import '../features/activity/data/activity_reader.dart';
import '../features/activity/data/local/activity_cache.dart';
import '../features/activity/data/local/local_access_event_store.dart';
import '../features/activity/data/local/local_notification_settings.dart';
import '../features/activity/domain/activity_history.dart';
import '../features/activity/domain/demo_access_event_recorder.dart';
import '../features/activity/domain/entry_push_consent.dart';
import '../features/activity/domain/entry_push_messages.dart';
import '../features/activity/domain/notification_settings.dart';
import '../features/ai_draft/data/local/ai_availability_memory.dart';
import '../features/ai_draft/data/local/local_data_use_acknowledgement.dart';
import '../features/ai_draft/data/local/local_draft_repository.dart';
import '../features/ai_draft/data/local/local_rule_based_draft_service.dart';
import '../features/ai_draft/data/remote/ai_draft_policy.dart';
import '../features/ai_draft/data/remote/proxy_ai_draft_service.dart';
import '../features/ai_draft/data/remote/refusal_recording_engine.dart';
import '../features/ai_draft/data/remote/supabase_ai_draft_function_port.dart';
import '../features/ai_draft/domain/ai_availability.dart';
import '../features/ai_draft/domain/ai_draft_service.dart';
import '../features/ai_draft/domain/data_use_acknowledgement.dart';
import '../features/ai_draft/domain/draft_context.dart';
import '../features/ai_draft/domain/draft_repository.dart';
import '../features/ai_draft/domain/draft_sanitizer.dart';
import '../features/ai_draft/domain/fallback_draft_service.dart';
import '../features/auth/data/local/local_auth_repository.dart';
import '../features/auth/data/local/local_session_store.dart';
import '../features/auth/data/local/local_string_storage.dart';
import '../features/auth/data/local/local_user_store.dart';
import '../features/auth/data/supabase/app_links_recovery_source.dart';
import '../features/auth/data/supabase/session_record_store.dart';
import '../features/auth/data/supabase/supabase_auth_repository.dart';
import '../features/auth/data/supabase/supabase_client_auth_port.dart';
import '../features/auth/domain/app_user.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/domain/pre_sign_out_hooks.dart';
import '../features/auth/domain/recovery_link.dart';
import '../features/auth/presentation/session_controller.dart';
import '../features/community/data/local/local_membership_repository.dart';
import '../features/community/data/supabase/supabase_membership_port.dart';
import '../features/community/data/supabase/supabase_membership_repository.dart';
import '../features/community/domain/membership_repository.dart';
import '../features/community/data/local/local_community_context.dart';
import '../features/community/data/local/local_gate_repository.dart';
import '../features/community/domain/active_gate_names.dart';
import '../features/community/domain/community_context.dart';
import '../features/community/domain/gate_repository.dart';
import '../features/invitations/data/local/local_invitation_repository.dart';
import '../features/invitations/data/platform_share_service.dart';
import '../features/invitations/domain/invitation_repository.dart';
import '../features/invitations/domain/share_service.dart';
import '../features/permissions/data/local/local_permission_repository.dart';
import '../features/permissions/data/local/permission_cache.dart';
import '../features/permissions/domain/permission_feature_set.dart';
import '../features/permissions/domain/permission_repository.dart';
import '../features/permissions/domain/saved_permissions.dart';
import 'draft_conversion.dart';
import 'supabase_features.dart';

/// The IANA time zone drafts assume until the server's community context
/// (`get_community_context()`) is read by an adapter (CONTRACTS.md K13).
const _communityTimeZone = 'Asia/Jerusalem';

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
    this.dataUseAcknowledgement,
    this.aiAvailability,
    this.permissionRepository,
    this.permissionFeatures = PermissionFeatureSet.all,
    this.savedPermissions,
    this.communityContext,
    this.draftConversionLauncher,
    this.invitationRepository,
    this.shareService,
    this.activityHistory,
    this.demoAccessEventRecorder,
    this.notificationSettings,
    this.entryPushConsent,
    this.entryPushMessages,
    this.serverStatus,
    this.connectivity,
    this.recoveryLinks,
    this.membershipRepository,
    this.isDemoMode = false,
    this.debugCredentials,
    this.onSessionRestored,
    this.onDispose,
    PreSignOutHooks? preSignOutHooks,
  }) : preSignOutHooks = preSignOutHooks ?? PreSignOutHooks();

  /// Creates the dependencies for a real app run, following D-60.
  ///
  /// The backend comes from `PORTA_BACKEND` and the build flavor (see
  /// `AppConfig.fromEnvironment`): development defaults to local and may
  /// select Supabase, demo is local only, production is Supabase only.
  /// `AppConfig` throws `BackendConfigException` for an invalid choice
  /// (`local` in production, `supabase` in demo, an unknown value, or a
  /// missing or non-https `SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY`).
  ///
  /// Throws [UnsupportedError], before touching any storage, when the local
  /// backend is requested in a production build (the demo-only backend must
  /// never run there, AC-14.17).
  ///
  /// With the Supabase backend (INF.1) the one Supabase client is created
  /// here, from the build-time URL and publishable key, through
  /// [supabaseClientFactory] (the real `supabase_flutter` initialisation by
  /// default; tests pass a factory that needs no plugin). No local repository
  /// is created and there is no fallback to the local backend. Start-up makes
  /// no request of its own (INF1-6).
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
    SupabaseClientFactory supabaseClientFactory = initializeSupabaseClient,
  }) async {
    final appConfig = config ?? AppConfig.fromEnvironment(flavor);
    switch (appConfig.backendKind) {
      case BackendKind.supabase:
        return _createSupabase(
          flavor: flavor,
          config: appConfig,
          clock: clock,
          draftStorage: draftStorage,
          sessionStorage: sessionStorage,
          clientFactory: supabaseClientFactory,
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
          membershipRepository: LocalMembershipRepository(seed: seed),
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
          // No saved copy: the demo history is on this device already.
          activityHistory: ActivityReader(
            events: activity,
            currentUser: () => session.session?.user,
            clock: clock,
          ),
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

  /// Builds the dependencies for the Supabase backend (INF.1).
  ///
  /// The client, the connectivity check for S-12, the authentication adapter
  /// (P-F01.2, [SupabaseAuthRepository]) and the on-device drafts of P-F06.
  /// The gate list (P-F01.4, `SupabaseGateRepository`) and the other server
  /// features come from `buildSupabaseFeatures` in `supabase_features.dart`:
  /// a feature without its adapter stays null there, so the app never shows
  /// demo data.
  static Future<AppDependencies> _createSupabase({
    required BuildFlavor flavor,
    required AppConfig config,
    required Clock clock,
    required SharedPreferences? draftStorage,
    required LocalStringStorage? sessionStorage,
    required SupabaseClientFactory clientFactory,
  }) async {
    // AppConfig.resolve validates both values, but [config] may have been
    // passed in by the caller, possibly resolved for another flavor, so they
    // are checked again here against [flavor] (QA133-06). The values never
    // reach a message or a log.
    final url = AppConfig.validateSupabaseUrl(
      config.supabaseUrl ?? '',
      flavor: flavor,
    );
    final key = AppConfig.validatePublishableKey(
      config.supabasePublishableKey ?? '',
    );
    // Nothing listens here yet: `app_links` keeps the link that started the
    // app until the first listener (`PasswordRecoveryController`, created with
    // the first frame) subscribes. `main` awaits the session restore before
    // that, so a link is always handled after the restore and after the
    // background revocation the restore queued.
    final recoveryLinks = AppLinksRecoveryLinkSource();
    final client = await clientFactory(url: url, publishableKey: key);
    final connectivity = ConnectivityMonitor(
      probe: supabaseConnectivityProbe(url: url, publishableKey: key),
      clock: clock,
    );
    final hooks = PreSignOutHooks();
    final auth = SupabaseAuthRepository(
      port: SupabaseClientAuthPort(client),
      clock: clock,
      records: SessionRecordStore(sessionStorage ?? createSecureStorage()),
      hooks: hooks,
    );
    final session = SessionController(authRepository: auth);
    final preferences = draftStorage ?? await SharedPreferences.getInstance();
    final dataUse = LocalDataUseAcknowledgement(storage: preferences);
    // The same client session the function port sends (PR183-02): the notice
    // choice and a remembered refusal belong to the user whose token is used.
    String? aiUserId() => client.auth.currentSession?.user.id;
    final aiMemory = AiAvailabilityMemory(
      policy: AiDraftPolicy(currentUserId: aiUserId, acknowledgement: dataUse),
      storage: preferences,
      clock: clock,
      currentUserId: aiUserId,
    );
    hooks.register(() async {
      final userId = aiUserId();
      if (userId != null) await aiMemory.forget(userId);
    });
    // The saved activity history (P-F05.5) is deleted when its owner signs
    // out, leaves the community, or is not the one who uses the app now.
    final activityCache = ActivityCache(storage: preferences, clock: clock);
    final activityCleaner = ActivityCacheCleaner(
      cache: activityCache,
      currentUser: () => session.session?.user,
      hooks: hooks,
      hookUserId: () => client.auth.currentSession?.user.id,
    );
    session.addListener(activityCleaner.onSessionChanged);
    // The saved permission list (P-F02.2), deleted at the same moments.
    final permissionCache = PermissionCache(
      storage: preferences,
      clock: clock,
      currentUser: () => session.session?.user,
    );
    hooks.register(() async {
      final userId = client.auth.currentSession?.user.id;
      if (userId != null) await permissionCache.forget(userId);
    });
    session.addListener(permissionCache.onSessionChanged);
    // The one place where feature owners wire their Supabase adapter from the
    // one shared client (INTEGRATION_GUIDE §4.1a).
    final features = buildSupabaseFeatures(
      SupabaseFeatureContext(
        client: client,
        session: session,
        clock: clock,
        // Checked again for [flavor], like the two values above.
        inviteBaseUrl: AppConfig.parseInviteBaseUrl(
          config.inviteBaseUrl ?? '',
          flavor: flavor,
        ),
      ),
    );
    // The names of the gates for the drafts: read in the background after
    // sign-in, so the synchronous draft context can use them (P-F06.2).
    final gateNames = ActiveGateNames(
      gates: features.gateRepository,
      userId: () => session.session?.user.id,
      communityId: () => session.session?.user.communityId,
      now: clock.now,
    );
    void warmGateNames() => unawaited(gateNames.refresh());
    session.addListener(warmGateNames);
    return AppDependencies(
      config: config,
      authRepository: auth,
      preSignOutHooks: hooks,
      gateRepository: features.gateRepository,
      // P-F01.3 (Lior). Leaving this out removes the feature from a build.
      membershipRepository: SupabaseMembershipRepository(
        port: SupabaseMembershipPort(client),
      ),
      session: session,
      clock: clock,
      // The remote engine exists only with the Supabase backend (F062-7,
      // AC-13.45): `ai-draft` is called with the signed-in user's session, only
      // after the data-use notice was accepted, and any failure ends in the
      // local engine (FR-42).
      aiDraftService: FallbackDraftService(
        local: const LocalRuleBasedDraftService(),
        sanitize: sanitizeDraft,
        remote: RefusalRecordingEngine(
          engine: ProxyAiDraftService(
            port: SupabaseAiDraftFunctionPort(client),
          ),
          memory: aiMemory,
          currentUserId: aiUserId,
        ),
        remotePolicy: aiMemory,
      ),
      dataUseAcknowledgement: dataUse,
      aiAvailability: aiMemory,
      draftRepository: LocalDraftRepository(storage: preferences, clock: clock),
      draftContext: () {
        final user = session.session?.user;
        if (user == null) throw const NoSignedInUser();
        return DraftContext(
          ownerUserId: user.id,
          timeZone: _communityTimeZone,
          activeGateNames: gateNames.names,
        );
      },
      permissionRepository: features.permissionRepository,
      permissionFeatures: features.permissionFeatures,
      savedPermissions: permissionCache,
      communityContext: features.communityContext,
      draftConversionLauncher: features.draftConversionLauncher,
      invitationRepository: features.invitationRepository,
      shareService: features.shareService,
      activityHistory: switch (features.accessEventRepository) {
        null => null,
        final events => ActivityReader(
          events: events,
          currentUser: () => session.session?.user,
          clock: clock,
          cache: activityCache,
        ),
      },
      notificationSettings: features.notificationSettings,
      connectivity: connectivity,
      recoveryLinks: recoveryLinks,
      serverStatus: SupabaseServerStatusService(
        client: client,
        url: url,
        publishableKey: key,
      ),
      onSessionRestored: () async {
        await activityCleaner.onSessionRestored();
        await permissionCache.keepOnlyCurrent();
      },
      onDispose: () {
        session
          ..removeListener(warmGateNames)
          ..removeListener(activityCleaner.onSessionChanged)
          ..removeListener(permissionCache.onSessionChanged);
        unawaited(auth.dispose());
      },
    );
  }

  /// Build-time configuration.
  final AppConfig config;

  /// Registers, signs in and out, and restores users.
  final AuthRepository authRepository;

  /// Reads the gates of a community.
  final GateRepository gateRepository;

  /// Join, cancel and approval (P-F01.3). Null when the build leaves the
  /// feature out: the app then keeps the landing state of P-F01.2.
  final MembershipRepository? membershipRepository;

  /// Who is signed in; the router's redirect listens to it.
  final SessionController session;

  /// Tells the time. Drafts judge "today" against this, not the device.
  final Clock clock;

  /// Turns the resident's words into a draft (P-F06). Wired to
  /// `FallbackDraftService`; screens only know this interface.
  final AiDraftService aiDraftService;

  /// The data-use notice choice of S-13 (AC-13.29), or null in a build with no
  /// remote engine (the local backend, the demo): S-13 then shows no notice
  /// and no AI claim (AC-13.28).
  final DataUseAcknowledgement? dataUseAcknowledgement;

  /// The last refusal of AI drafts that is still remembered (P-F06.3), or
  /// null in a build with no remote engine.
  final AiAvailability? aiAvailability;

  /// Saves drafts on this device (P-F06).
  final DraftRepository draftRepository;

  /// The signed-in user, time zone and active gates that drafts need.
  final DraftContextProvider draftContext;

  /// Creates and changes permissions (P-F02), or null when the app is built
  /// without P-F02. Home then keeps its empty state and S-03 its
  /// placeholder, so P-F06 works on its own (AC-13.23).
  final PermissionRepository? permissionRepository;

  /// Which parts of P-F02 the backend supports; screens hide the others.
  final PermissionFeatureSet permissionFeatures;

  /// The saved copy of the permission list for the time without a connection
  /// (P-F02.2), or null when the build needs none (local storage).
  final SavedPermissions? savedPermissions;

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
  final ActivityHistory? activityHistory;

  /// **Demo only.** Simulates gate requests until P-F04 exists (D-53).
  /// Null in any build without the local backend.
  final DemoAccessEventRecorder? demoAccessEventRecorder;

  /// The S-12 switch for all entry notifications (P-F05), or null when the
  /// app is built without P-F05.
  final NotificationSettings? notificationSettings;

  /// The question whether this phone may show entry pushes (P-F05.3), or null
  /// in a build without push. No build sets it before the push package exists
  /// (#65).
  final EntryPushConsent? entryPushConsent;

  /// The entry pushes that reach the app itself (P-F05.3), or null in a build
  /// without push, as [entryPushConsent].
  final EntryPushMessages? entryPushMessages;

  /// Checks the connection to the Supabase server for the S-12 status line
  /// (INF1-7), or null when the Supabase backend is not in use.
  final ServerStatusService? serverStatus;

  /// Whether the server can be reached, for the app-wide offline banner
  /// (NFR-14, #155), or null when there is no server (Demo Mode, tests).
  final ConnectivityMonitor? connectivity;

  /// Where password-reset links arrive (P-F01.2, AC-14.36), or null when the
  /// app has none (Demo Mode, tests).
  final RecoveryLinkSource? recoveryLinks;

  /// Whether the demo-only backend is in use, so S-01 and S-02 show the
  /// "Demo Mode" label (AC-14.18).
  final bool isDemoMode;

  /// The demo resident's credentials for the debug sign-in button, or null.
  /// Set only in a development build (`BuildFlavor.allowsDebugSignInBypass`).
  final ({String email, String password})? debugCredentials;

  /// Work to run before the session is revoked on sign-out (NFR-08, K1).
  /// A feature registers its hook once at start-up, for example P-F05.3
  /// removing the device push token. Only the Supabase adapter runs it: the
  /// demo-only local backend has no server session to protect.
  final PreSignOutHooks preSignOutHooks;

  /// Work that must run once at app start, after the saved session was
  /// restored and before the first screen, or null when there is none.
  /// `main` awaits it. Today: deleting saved activity and permissions that do
  /// not belong to the restored user (P-F05.5, AC-06.66; P-F02.2, AC-01.36).
  final Future<void> Function()? onSessionRestored;

  /// Releases implementation resources, or null when there are none.
  final void Function()? onDispose;

  /// Releases resources held by the dependencies.
  void dispose() {
    connectivity?.dispose();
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
