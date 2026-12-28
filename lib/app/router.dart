import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/l10n.dart';
import '../features/ai_draft/presentation/describe_screen.dart';
import '../features/ai_draft/presentation/draft_editor_args.dart';
import '../features/ai_draft/presentation/draft_editor_screen.dart';
import '../features/ai_draft/presentation/drafts_list_screen.dart';
import '../features/auth/presentation/no_community_screen.dart';
import '../features/auth/presentation/password_recovery_controller.dart';
import '../features/auth/presentation/session_controller.dart';
import '../features/auth/domain/app_user.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/auth/presentation/sign_up_screen.dart';
import '../features/community/domain/membership_repository.dart';
import '../features/community/presentation/admin_requests_screen.dart';
import '../features/community/presentation/membership_screen.dart';
import '../features/activity/presentation/activity_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/invitations/presentation/share_invitation_screen.dart';
import '../features/permissions/presentation/create_permission_screen.dart';
import '../features/permissions/presentation/permission_details_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../shared/widgets/placeholder_screen.dart';
import 'main_shell.dart';

/// Route names and paths, in one place.
///
/// Navigate by name (`context.goNamed(AppRoutes.home)`) so a path can change
/// without touching every screen. Screen IDs refer to the Master PRD.
abstract final class AppRoutes {
  /// S-01 Sign in · Sign up · Join community.
  static const String signIn = 'sign-in';

  /// Path of [signIn].
  static const String signInPath = '/sign-in';

  /// S-01 Sign up (the sign-up form of S-01).
  static const String signUp = 'sign-up';

  /// Path of [signUp].
  static const String signUpPath = '/sign-up';

  /// Landing state for a signed-in user with status `none` (AC-14.40).
  static const String noCommunity = 'no-community';

  /// Path of [noCommunity].
  static const String noCommunityPath = '/no-community';

  /// S-08 Community admin (administrators only; placeholder in Sprint 01).
  static const String admin = 'admin';

  /// Path of [admin].
  static const String adminPath = '/admin';

  /// S-02 Resident home.
  static const String home = 'home';

  /// Path of [home].
  static const String homePath = '/home';

  /// S-03 Create permission (also reviews AI drafts).
  static const String newPermission = 'new-permission';

  /// Path of [newPermission].
  static const String newPermissionPath = '/permissions/new';

  /// S-04 Permission details (P-F02). The path is singular so it can never
  /// shadow `/permissions/new` or `/permissions/describe`.
  static const String permissionDetails = 'permission-details';

  /// Path of [permissionDetails].
  static const String permissionDetailsPath = '/permission/:permissionId';

  /// S-05 Share invitation (P-F03). P-F02 opens it after a save, with
  /// `?created=1` so "Done" opens S-04 (PD-F02-25), and from S-04 to share
  /// the link again.
  static const String shareInvitation = 'share-invitation';

  /// Path of [shareInvitation].
  static const String shareInvitationPath = '/permission/:permissionId/share';

  /// S-13 Describe in words (AI draft).
  static const String describePermission = 'describe-permission';

  /// Path of [describePermission].
  static const String describePermissionPath = '/permissions/describe';

  /// S-13a Drafts list (P-F06).
  static const String drafts = 'drafts';

  /// Path of [drafts].
  static const String draftsPath = '/drafts';

  /// S-13b Draft editor (P-F06). A saved draft is opened with `?id=...`; a
  /// new one is passed as the route's `extra` ([DraftEditorArgs]).
  static const String draftEditor = 'draft-editor';

  /// Path of [draftEditor].
  static const String draftEditorPath = '/drafts/edit';

  /// S-06 Activity.
  static const String activity = 'activity';

  /// Path of [activity].
  static const String activityPath = '/activity';

  /// Optional query parameter of [activityPath]: the permission whose events
  /// S-06 shows first (P-F05.5).
  static const String activityPermissionParam = 'permissionId';

  /// S-12 Settings.
  static const String settings = 'settings';

  /// Path of [settings].
  static const String settingsPath = '/settings';
}

/// Decides where a user may go, based on the session.
///
/// Returns the path to redirect to, or `null` to stay on [location]:
/// - a signed-out user is sent to `/sign-in` from every page except the
///   sign-in and sign-up pages (AC-14.8);
/// - while a password-reset link has taken over S-01 ([recoveryActive]), a
///   signed-out user is sent to `/sign-in` from the sign-up page too, where
///   the new-password form or the link error is shown;
/// - a signed-in user on the sign-in or sign-up page is sent to `/home`;
/// - a signed-in user whose membership status is `none` is sent to the
///   landing state `/no-community` from every page (AC-14.40), and nobody else
///   may stay there;
/// - with [withMembership] (P-F01.3), every signed-in user whose status is not
///   `approved` (`none`, `pending`, `rejected`, `removed`) is kept on the
///   landing state, where the screen for that status is shown;
/// - only an **approved administrator** may open the admin page (AC-14.9): the
///   role grants nothing unless the status is `approved`, so a removed or
///   rejected administrator is sent to `/home`. After an offline start the
///   role and status are only the last display copy (`isVerified` is false):
///   the admin page stays closed until the server has confirmed them
///   (QA136-04).
///
/// This is a client-side guard for showing the right screens. The backend
/// checks every operation again (FR-03). It is a plain function so it can
/// be unit-tested without a widget tree.
String? redirectForSession({
  required bool isSignedIn,
  required String location,
  UserRole? role,
  MembershipStatus? membershipStatus,
  bool recoveryActive = false,
  bool isVerified = true,
  bool withMembership = false,
}) {
  final onAuthPage =
      location == AppRoutes.signInPath || location == AppRoutes.signUpPath;
  if (!isSignedIn) {
    if (recoveryActive) {
      return location == AppRoutes.signInPath ? null : AppRoutes.signInPath;
    }
    return onAuthPage ? null : AppRoutes.signInPath;
  }
  final onLanding = location == AppRoutes.noCommunityPath;
  final held = withMembership
      ? membershipStatus != null &&
            membershipStatus != MembershipStatus.approved
      : membershipStatus == MembershipStatus.none;
  if (held) {
    return onLanding ? null : AppRoutes.noCommunityPath;
  }
  if (onLanding || onAuthPage) return AppRoutes.homePath;
  if (location == AppRoutes.adminPath &&
      !(isVerified &&
          role == UserRole.admin &&
          membershipStatus == MembershipStatus.approved)) {
    return AppRoutes.homePath;
  }
  return null;
}

/// Builds the app's [GoRouter].
///
/// [session] is passed as `refreshListenable`: every time it notifies, the
/// router re-runs [redirectForSession], so signing in or out moves the user
/// automatically. The optional [recovery] controller does the same for a
/// password-reset link.
///
/// Home, Activity and Settings are tabs inside [MainShell] (bottom
/// navigation). The creation screens open full screen above the shell.
///
/// [withPermissions] is true when the app is built with P-F02: S-03 is then
/// the real form and S-04 exists. Without it, S-03 stays a placeholder
/// (AC-13.23).
///
/// [withInvitations] adds S-05 Share invitation (P-F03) and
/// [withActivity] replaces the Activity placeholder with S-06 (P-F05). Both
/// need [withPermissions].
///
/// [membershipRepository] adds P-F01.3: the Join, Pending, Rejected and
/// Removed states of S-01 and the real S-08. Without it the app keeps the
/// landing state and the S-08 placeholder, so a release can leave the feature
/// out.
GoRouter createRouter({
  required SessionController session,
  PasswordRecoveryController? recovery,
  String initialLocation = AppRoutes.homePath,
  bool withPermissions = false,
  bool withInvitations = false,
  bool withActivity = false,
  MembershipRepository? membershipRepository,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: recovery == null
        ? session
        : Listenable.merge([session, recovery]),
    redirect: (context, state) => redirectForSession(
      isSignedIn: session.isSignedIn,
      recoveryActive: recovery?.isLinkFlow ?? false,
      role: session.role,
      membershipStatus: session.membershipStatus,
      isVerified: session.isVerified,
      location: state.matchedLocation,
      withMembership: membershipRepository != null,
    ),
    routes: [
      GoRoute(
        name: AppRoutes.signIn,
        path: AppRoutes.signInPath,
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        name: AppRoutes.signUp,
        path: AppRoutes.signUpPath,
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        name: AppRoutes.noCommunity,
        path: AppRoutes.noCommunityPath,
        builder: (context, state) => membershipRepository == null
            ? const NoCommunityScreen()
            // The sub-state follows the session while the page stays open.
            : ListenableBuilder(
                listenable: session,
                builder: (context, _) => MembershipScreen(
                  repository: membershipRepository,
                  view: _membershipView(session.membershipStatus),
                  onRefresh: session.refresh,
                  onSignOut: session.signOut,
                ),
              ),
      ),
      GoRoute(
        name: AppRoutes.admin,
        path: AppRoutes.adminPath,
        builder: (context, state) => membershipRepository == null
            ? PlaceholderScreen(title: context.l10n.adminTitle)
            : _AdminOnly(
                session: session,
                child: AdminRequestsScreen(
                  repository: membershipRepository,
                  onSessionChanged: session.refresh,
                ),
              ),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            MainShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            name: AppRoutes.home,
            path: AppRoutes.homePath,
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            name: AppRoutes.activity,
            path: AppRoutes.activityPath,
            builder: (context, state) => withActivity && withPermissions
                ? ActivityScreen(
                    permissionId: state
                        .uri
                        .queryParameters[AppRoutes.activityPermissionParam],
                  )
                : PlaceholderScreen(title: context.l10n.activityTitle),
          ),
          GoRoute(
            name: AppRoutes.settings,
            path: AppRoutes.settingsPath,
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
      GoRoute(
        name: AppRoutes.newPermission,
        path: AppRoutes.newPermissionPath,
        builder: (context, state) => withPermissions
            ? CreatePermissionScreen(
                draftId: state.uri.queryParameters['draftId'],
              )
            : PlaceholderScreen(title: context.l10n.createPermissionTitle),
      ),
      if (withPermissions)
        GoRoute(
          name: AppRoutes.permissionDetails,
          path: AppRoutes.permissionDetailsPath,
          builder: (context, state) => PermissionDetailsScreen(
            permissionId: state.pathParameters['permissionId']!,
          ),
        ),
      if (withPermissions && withInvitations)
        GoRoute(
          name: AppRoutes.shareInvitation,
          path: AppRoutes.shareInvitationPath,
          builder: (context, state) => ShareInvitationScreen(
            permissionId: state.pathParameters['permissionId']!,
            afterCreate: state.uri.queryParameters['created'] == '1',
          ),
        ),
      GoRoute(
        name: AppRoutes.describePermission,
        path: AppRoutes.describePermissionPath,
        builder: (context, state) => const DescribeScreen(),
      ),
      GoRoute(
        name: AppRoutes.drafts,
        path: AppRoutes.draftsPath,
        builder: (context, state) => const DraftsListScreen(),
      ),
      GoRoute(
        name: AppRoutes.draftEditor,
        path: AppRoutes.draftEditorPath,
        builder: (context, state) => DraftEditorScreen(
          args: state.extra is DraftEditorArgs
              ? state.extra! as DraftEditorArgs
              : null,
          savedDraftId: state.uri.queryParameters['id'],
        ),
      ),
    ],
  );
}

/// Closes S-08 when the signed-in user stops being an approved administrator.
///
/// [redirectForSession] cannot do this alone: Settings opens S-08 on top of
/// its own page, and on a session change the router checks that page, not the
/// one opened over it.
class _AdminOnly extends StatelessWidget {
  const _AdminOnly({required this.session, required this.child});

  final SessionController session;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (session.isApprovedAdmin) return child;
      // Navigation is not allowed while building, so it waits one frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.goNamed(AppRoutes.home);
      });
      return const SizedBox.shrink();
    },
  );
}

/// The sub-state of S-01 for [status]. `approved` is redirected away before
/// the screen is built, so it shares the Join form with `none`.
MembershipView _membershipView(MembershipStatus? status) => switch (status) {
  MembershipStatus.pending => MembershipView.pending,
  MembershipStatus.rejected => MembershipView.rejected,
  MembershipStatus.removed => MembershipView.removed,
  MembershipStatus.none ||
  MembershipStatus.approved ||
  null => MembershipView.none,
};
