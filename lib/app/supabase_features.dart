import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/time/clock.dart';
import '../features/activity/data/supabase/supabase_access_event_list_port.dart';
import '../features/activity/data/supabase/supabase_access_event_repository.dart';
import '../features/activity/data/supabase/supabase_notification_settings.dart';
import '../features/activity/domain/access_event_repository.dart';
import '../features/activity/domain/notification_settings.dart';
import '../features/auth/domain/app_user.dart';
import '../features/auth/presentation/session_controller.dart';
import '../features/community/data/supabase/supabase_community_context.dart';
import '../features/community/data/supabase/supabase_gate_list_port.dart';
import '../features/community/data/supabase/supabase_gate_repository.dart';
import '../features/community/domain/community_context.dart';
import '../features/community/domain/gate_repository.dart';
import '../features/invitations/data/platform_share_service.dart';
import '../features/invitations/data/supabase/supabase_invitation_link_port.dart';
import '../features/invitations/data/supabase/supabase_invitation_repository.dart';
import '../features/invitations/domain/invitation_repository.dart';
import '../features/invitations/domain/share_service.dart';
import '../features/permissions/data/supabase/supabase_permission_repository.dart';
import '../features/permissions/domain/permission_feature_set.dart';
import '../features/permissions/domain/permission_repository.dart';
import 'draft_conversion.dart';

/// What a feature's Supabase adapter may use from the composition root.
///
/// There is exactly **one** [client] in the app (D-60). It carries the
/// signed-in user's token, so an adapter never builds its own client and never
/// holds a key.
class SupabaseFeatureContext {
  /// Creates the context.
  const SupabaseFeatureContext({
    required this.client,
    required this.session,
    required this.clock,
    this.inviteBaseUrl,
  });

  /// The app's one Supabase client.
  final SupabaseClient client;

  /// Who is signed in, for example `session.session?.user.communityId`.
  final SessionController session;

  /// Tells the time.
  final Clock clock;

  /// The checked address of the guest page (`PORTA_INVITE_BASE_URL`), or null
  /// when the build has none.
  final String? inviteBaseUrl;
}

/// The repositories that the Supabase backend wires, one field per feature
/// owner. `null` means "not wired yet": the screen keeps its empty or
/// placeholder state, as it does in a build without that feature.
class SupabaseFeatures {
  /// Creates the set. Only [gateRepository] is required.
  const SupabaseFeatures({
    required this.gateRepository,
    this.permissionRepository,
    this.permissionFeatures = PermissionFeatureSet.all,
    this.communityContext,
    this.draftConversionLauncher,
    this.invitationRepository,
    this.shareService,
    this.accessEventRepository,
    this.notificationSettings,
  });

  /// P-F01.4 (Lior): the active gates, from `list_active_gates()`.
  final GateRepository gateRepository;

  /// P-F02 (Daniel): creates and changes permissions.
  final PermissionRepository? permissionRepository;

  /// P-F02 (Daniel): which of its parts the server supports so far.
  final PermissionFeatureSet permissionFeatures;

  /// P-F02 (Daniel): the community and its time zone.
  final CommunityContext? communityContext;

  /// P-F02 (Daniel): opens S-03 for a saved draft.
  final DraftConversionLauncher? draftConversionLauncher;

  /// P-F03 (Avishag): reads a permission's invitation link.
  final InvitationRepository? invitationRepository;

  /// P-F03 (Avishag): the share sheet. Set together with
  /// [invitationRepository].
  final ShareService? shareService;

  /// P-F05 (Avishag): the activity history.
  final AccessEventRepository? accessEventRepository;

  /// P-F05 (Avishag): the switch for entry notifications.
  final NotificationSettings? notificationSettings;
}

/// **The one place where a feature owner wires their Supabase adapter**
/// (`docs/team/INTEGRATION_GUIDE.md` §4.1a).
///
/// To add yours: build your repository from `context.client` (for example
/// `SupabasePermissionRepository(context.client)`), pass it in the field that
/// carries your name below, and add a test in `test/app/` that the Supabase
/// build sets your field. Edit **only your own line**: the call in
/// `AppDependencies._createSupabase` is not yours to change, so two owners'
/// pull requests no longer touch the same lines.
///
/// Keep each adapter's own code in `lib/features/<feature>/data/supabase/`
/// behind the domain interface (D-34); this function only connects them.
SupabaseFeatures buildSupabaseFeatures(SupabaseFeatureContext context) {
  // The app believed the user approved and the server disagrees: read the
  // session again (CONTRACTS §15.4). A pending user is refused as expected.
  void onRefused() {
    if (context.session.membershipStatus == MembershipStatus.approved) {
      unawaited(context.session.refresh());
    }
  }

  return SupabaseFeatures(
    // P-F01.4 (Lior). The server derives the community from the caller (C5).
    gateRepository: SupabaseGateRepository(
      port: SupabaseGateListPort(context.client),
      currentCommunityId: () => context.session.session?.user.communityId,
      onRefused: onRefused,
    ),
    // P-F02 (Daniel). One-time permissions only until P-F02.3 and P-F02.4.
    permissionRepository: SupabasePermissionRepository(
      context.client,
      currentUser: () => context.session.session?.user,
    ),
    permissionFeatures: PermissionFeatureSet.oneTimeOnly,
    communityContext: SupabaseCommunityContext(
      context.client,
      currentCommunityId: () => context.session.session?.user.communityId,
      onRefused: onRefused,
    ),
    draftConversionLauncher: openDraftConversion,
    // P-F03 (Avishag). S-05 needs both fields, so they are set together.
    invitationRepository: SupabaseInvitationRepository(
      port: SupabaseInvitationLinkPort(context.client),
      inviteBaseUrl: context.inviteBaseUrl,
    ),
    shareService: const PlatformShareService(),
    // P-F05 (Avishag). The Activity tab opens S-06 because permissionRepository
    // is set too; the switch on S-12 (P-F05.4) needs nothing else.
    accessEventRepository: SupabaseAccessEventRepository(
      port: SupabaseAccessEventListPort(context.client),
    ),
    notificationSettings: SupabaseNotificationSettings(context.client),
  );
}
