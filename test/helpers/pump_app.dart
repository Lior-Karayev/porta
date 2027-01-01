import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porta/app/app.dart';
import 'package:porta/app/dependencies.dart';
import 'package:porta/app/draft_conversion.dart';
import 'package:porta/app/router.dart';
import 'package:porta/core/backend/server_status.dart';
import 'package:porta/core/config/app_config.dart';
import 'package:porta/core/connectivity/connectivity_monitor.dart';
import 'package:porta/core/local_seed/local_seed.dart';
import 'package:porta/core/time/clock.dart';
import 'package:porta/features/activity/data/activity_reader.dart';
import 'package:porta/features/activity/data/local/activity_cache.dart';
import 'package:porta/features/activity/data/local/local_access_event_store.dart';
import 'package:porta/features/activity/data/local/local_notification_settings.dart';
import 'package:porta/features/activity/domain/access_event_repository.dart';
import 'package:porta/features/activity/domain/entry_push_consent.dart';
import 'package:porta/features/activity/domain/entry_push_messages.dart';
import 'package:porta/features/activity/domain/notification_settings.dart';
import 'package:porta/features/ai_draft/data/local/local_draft_repository.dart';
import 'package:porta/features/ai_draft/data/local/local_rule_based_draft_service.dart';
import 'package:porta/features/ai_draft/domain/ai_availability.dart';
import 'package:porta/features/ai_draft/domain/ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/data_use_acknowledgement.dart';
import 'package:porta/features/ai_draft/domain/draft_repository.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/fallback_draft_service.dart';
import 'package:porta/features/auth/domain/app_user.dart';
import 'package:porta/features/auth/domain/auth_repository.dart';
import 'package:porta/features/auth/domain/recovery_link.dart';
import 'package:porta/features/auth/presentation/session_controller.dart';
import 'package:porta/features/community/data/local/local_community_context.dart';
import 'package:porta/features/community/data/local/local_gate_repository.dart';
import 'package:porta/features/community/domain/gate.dart';
import 'package:porta/features/community/domain/membership_repository.dart';
import 'package:porta/features/invitations/data/local/local_invitation_repository.dart';
import 'package:porta/features/invitations/domain/invitation_repository.dart';
import 'package:porta/features/invitations/domain/share_service.dart';
import 'package:porta/features/permissions/data/local/local_permission_repository.dart';
import 'package:porta/features/permissions/data/local/permission_cache.dart';
import 'package:porta/features/permissions/domain/permission_feature_set.dart';
import 'package:porta/features/permissions/domain/permission_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_share_service.dart';
import 'test_device.dart';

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

/// The demo seed with the gate renamed "Main", which the draft tests name in
/// their sentences. Users and community are the real demo ones.
const LocalSeed draftTestSeed = LocalSeed(
  community: SeedCommunity(
    id: 'community-demo',
    name: 'Demo community',
    timeZone: 'Asia/Jerusalem',
  ),
  gates: [
    Gate(
      id: 'gate-main',
      communityId: 'community-demo',
      name: 'Main',
      isActive: true,
    ),
  ],
  users: [],
);

/// The demo resident's email.
const residentEmail = 'resident@porta.local';

/// The demo resident's user ID (the owner of drafts in most draft tests).
const residentId = 'user-resident';

/// The demo administrator's email.
const adminEmail = 'admin@porta.local';

/// The demo password.
const demoPassword = LocalSeed.demoPassword;

/// Builds the saved permission list from the storage and the signed-in user.
typedef PermissionCacheBuilder = PermissionCache Function(
  SharedPreferences storage,
  AppUser? Function() currentUser,
);

/// Builds the push consent of P-F05.3 from the storage and the signed-in user.
typedef EntryPushConsentBuilder = EntryPushConsent Function(
  SharedPreferences storage,
  AppUser? Function() currentUser,
);

/// Builds [AppDependencies] for a test, the way the composition root does.
///
/// By default it uses a `LocalAuthRepository` over [device] (a new device if
/// none is given). Pass [authRepository] to swap the implementation
/// (AC-14.20). [signedIn] signs in the demo resident first, then restores
/// the session like `main()` does.
///
/// Drafts (P-F06) use the real local parser over in-memory
/// `shared_preferences`, a fixed clock ([testNow]) and the **signed-in
/// user's real ID** from the session, exactly as `AppDependencies.create`
/// does. There is no P-F02 provider (AC-13.23). Pass [aiDraftService] or
/// [draftRepository] to replace a part; share one [draftRepository] between
/// two calls to model two users on the same phone.
///
/// [withPermissions] builds the app **with** P-F02, the way the composition
/// root does: a `LocalPermissionRepository` (or [permissionRepository]) and
/// the demo community context. [clock] replaces the fixed clock.
///
/// [permissionFeatures] and [savedPermissions] (built from the storage and the
/// signed-in user) model the Supabase build (P-F02.2).
///
/// [withInvitations] adds P-F03 (a `LocalInvitationRepository` or
/// [invitationRepository], and [shareService] or a [FakeShareService]);
/// [withActivity] adds P-F05 (a `LocalAccessEventStore` as history and demo
/// recorder, and `LocalNotificationSettings`); pass [accessEventRepository]
/// to read the history from a fake instead, and [activityCache] to keep a
/// saved copy of it (P-F05.5). [notificationSettings] replaces the switch of
/// S-12. Both also add P-F02. [entryPushConsent] adds the question about entry
/// pushes, and [entryPushMessages] the pushes themselves (P-F05.3).
Future<AppDependencies> buildDependencies({
  AuthRepository? authRepository,
  TestDevice? device,
  bool signedIn = false,
  bool isDemoMode = true,
  AppConfig config = const AppConfig(),
  ({String email, String password})? debugCredentials,
  AiDraftService? aiDraftService,
  DataUseAcknowledgement? dataUseAcknowledgement,
  AiAvailability? aiAvailability,
  DraftRepository? draftRepository,
  bool withPermissions = false,
  PermissionRepository? permissionRepository,
  PermissionFeatureSet permissionFeatures = PermissionFeatureSet.all,
  PermissionCacheBuilder? savedPermissions,
  Clock? clock,
  bool withInvitations = false,
  InvitationRepository? invitationRepository,
  ShareService? shareService,
  bool withActivity = false,
  AccessEventRepository? accessEventRepository,
  ActivityCache? activityCache,
  NotificationSettings? notificationSettings,
  EntryPushConsentBuilder? entryPushConsent,
  EntryPushMessages? entryPushMessages,
  ServerStatusService? serverStatus,
  ConnectivityMonitor? connectivity,
  RecoveryLinkSource? recoveryLinks,
  MembershipRepository? membershipRepository,
}) async {
  final repository = authRepository ?? (device ?? TestDevice()).openApp();
  if (signedIn) {
    await repository.signIn(email: residentEmail, password: demoPassword);
  }
  final session = SessionController(authRepository: repository);
  await session.restore();
  const gateRepository = LocalGateRepository(seed: draftTestSeed);
  final effectiveClock = clock ?? FixedClock(testNow);
  if (draftRepository == null) SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final wantsPermissions =
      withPermissions ||
      permissionRepository != null ||
      withInvitations ||
      invitationRepository != null ||
      withActivity ||
      accessEventRepository != null;
  final permissions = wantsPermissions
      ? permissionRepository ??
            LocalPermissionRepository(
              storage: preferences,
              clock: effectiveClock,
              currentUser: () => session.session?.user,
              gates: gateRepository,
              community: const LocalCommunityContext(seed: draftTestSeed),
            )
      : null;
  final wantsInvitations = withInvitations || invitationRepository != null;
  final activity = withActivity || accessEventRepository != null
      ? LocalAccessEventStore(
          storage: preferences,
          clock: effectiveClock,
          currentUser: () => session.session?.user,
        )
      : null;
  return AppDependencies(
    config: config,
    authRepository: repository,
    gateRepository: gateRepository,
    session: session,
    clock: effectiveClock,
    aiDraftService:
        aiDraftService ??
        FallbackDraftService(
          local: const LocalRuleBasedDraftService(),
          sanitize: sanitizeDraft,
        ),
    dataUseAcknowledgement: dataUseAcknowledgement,
    aiAvailability: aiAvailability,
    draftRepository:
        draftRepository ??
        LocalDraftRepository(storage: preferences, clock: effectiveClock),
    draftContext: await sessionDraftContext(
      session: session,
      gateRepository: gateRepository,
      community: draftTestSeed.community,
    ),
    isDemoMode: isDemoMode,
    debugCredentials: debugCredentials,
    permissionRepository: permissions,
    permissionFeatures: permissionFeatures,
    savedPermissions: savedPermissions?.call(
      preferences,
      () => session.session?.user,
    ),
    communityContext: permissions == null
        ? null
        : const LocalCommunityContext(seed: draftTestSeed),
    draftConversionLauncher: permissions == null ? null : openDraftConversion,
    invitationRepository: wantsInvitations && permissions != null
        ? invitationRepository ??
              LocalInvitationRepository(
                storage: preferences,
                clock: effectiveClock,
                currentUser: () => session.session?.user,
                permissions: permissions,
              )
        : null,
    shareService: wantsInvitations ? shareService ?? FakeShareService() : null,
    serverStatus: serverStatus,
    connectivity: connectivity,
    recoveryLinks: recoveryLinks,
    membershipRepository: membershipRepository,
    activityHistory: activity == null
        ? null
        : ActivityReader(
            events: accessEventRepository ?? activity,
            currentUser: () => session.session?.user,
            clock: effectiveClock,
            cache: activityCache,
          ),
    demoAccessEventRecorder: activity,
    entryPushMessages: entryPushMessages,
    entryPushConsent: entryPushConsent?.call(
      preferences,
      () => session.session?.user,
    ),
    notificationSettings: activity == null
        ? null
        : notificationSettings ??
              LocalNotificationSettings(
                storage: preferences,
                currentUser: () => session.session?.user,
              ),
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
  AiDraftService? aiDraftService,
  DataUseAcknowledgement? dataUseAcknowledgement,
  AiAvailability? aiAvailability,
  DraftRepository? draftRepository,
  bool withPermissions = false,
  PermissionRepository? permissionRepository,
  Clock? clock,
  bool withInvitations = false,
  InvitationRepository? invitationRepository,
  ShareService? shareService,
  bool withActivity = false,
  AccessEventRepository? accessEventRepository,
  ServerStatusService? serverStatus,
  ConnectivityMonitor? connectivity,
  RecoveryLinkSource? recoveryLinks,
  MembershipRepository? membershipRepository,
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
    aiDraftService: aiDraftService,
    dataUseAcknowledgement: dataUseAcknowledgement,
    aiAvailability: aiAvailability,
    draftRepository: draftRepository,
    withPermissions: withPermissions,
    permissionRepository: permissionRepository,
    clock: clock,
    withInvitations: withInvitations,
    invitationRepository: invitationRepository,
    shareService: shareService,
    withActivity: withActivity,
    accessEventRepository: accessEventRepository,
    serverStatus: serverStatus,
    connectivity: connectivity,
    recoveryLinks: recoveryLinks,
    membershipRepository: membershipRepository,
  );
  await pumpAppWith(
    tester,
    dependencies,
    locale: locale,
    initialLocation: initialLocation,
  );
  return dependencies;
}
