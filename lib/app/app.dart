import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/connectivity/offline_banner.dart';
import '../core/l10n/l10n.dart';
import '../core/theme/app_theme.dart';
import '../features/activity/presentation/entry_push_host.dart';
import '../features/ai_draft/presentation/drafts_controller.dart';
import '../features/auth/domain/app_user.dart';
import '../features/auth/presentation/password_recovery_controller.dart';
import '../features/auth/presentation/session_controller.dart';
import '../features/permissions/presentation/permissions_controller.dart';
import 'dependencies.dart';
import 'router.dart';

/// The root widget of Porta.
///
/// It registers the [AppDependencies] with `provider`, so every screen can
/// read them, and configures the theme, the localisation (Hebrew default,
/// right to left) and the router.
class PortaApp extends StatefulWidget {
  /// Creates the app from [dependencies].
  ///
  /// [locale] forces one language (used by tests). When it is null, the
  /// device language decides, with Hebrew as the fallback.
  /// [initialLocation] is the first route to open.
  const PortaApp({
    super.key,
    required this.dependencies,
    this.locale,
    this.initialLocation = AppRoutes.homePath,
  });

  /// The objects created by the composition root.
  final AppDependencies dependencies;

  /// A forced locale, or null to follow the device.
  final Locale? locale;

  /// The first location the router opens.
  final String initialLocation;

  @override
  State<PortaApp> createState() => _PortaAppState();
}

class _PortaAppState extends State<PortaApp> {
  // The reset-link listener starts here, before the first frame, so the link
  // that started the app (cold start) is not missed.
  late final PasswordRecoveryController _recovery = PasswordRecoveryController(
    authRepository: widget.dependencies.authRepository,
    links: widget.dependencies.recoveryLinks?.links,
  );

  // Created once, so hot reload and rebuilds keep the navigation stack.
  late final GoRouter _router = createRouter(
    session: widget.dependencies.session,
    recovery: _recovery,
    initialLocation: widget.initialLocation,
    withPermissions: widget.dependencies.permissionRepository != null,
    withInvitations: widget.dependencies.invitationRepository != null,
    withActivity: widget.dependencies.activityHistory != null,
    membershipRepository: widget.dependencies.membershipRepository,
  );

  /// Reads the session again when the app returns to the foreground, so an
  /// approval or removal shows without a restart (P-F01.3, AC-10.20). Only
  /// with P-F01.3; nothing polls.
  AppLifecycleListener? _resume;

  @override
  void initState() {
    super.initState();
    // Checks start with the first frame; the monitor reports, never blocks.
    widget.dependencies.connectivity?.start();
    if (widget.dependencies.membershipRepository != null) {
      _resume = AppLifecycleListener(
        onResume: () => unawaited(widget.dependencies.session.refresh()),
      );
    }
  }

  @override
  void dispose() {
    _resume?.dispose();
    _router.dispose();
    _recovery.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppDependencies>.value(value: widget.dependencies),
        ChangeNotifierProvider<SessionController>.value(
          value: widget.dependencies.session,
        ),
        ChangeNotifierProvider<PasswordRecoveryController>.value(
          value: _recovery,
        ),
        // Shared by Home ("My drafts") and the drafts list (S-13a).
        ChangeNotifierProvider<DraftsController>(
          create: (_) => DraftsController(
            repository: widget.dependencies.draftRepository,
            context: widget.dependencies.draftContext,
            refreshOn: widget.dependencies.session,
          ),
        ),
        // Shared by Home (S-02), S-03 and S-04 (P-F02). Only registered
        // when the app is built with P-F02.
        if (widget.dependencies.permissionRepository case final repository?)
          ChangeNotifierProvider<PermissionsController>(
            create: (_) => PermissionsController(
              repository: repository,
              community: widget.dependencies.communityContext!,
              gates: widget.dependencies.gateRepository,
              refreshOn: widget.dependencies.session,
              saved: widget.dependencies.savedPermissions,
              currentUser: () => widget.dependencies.session.session?.user,
            ),
          ),
      ],
      child: MaterialApp.router(
        onGenerateTitle: (context) => context.l10n.appTitle,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        locale: widget.locale,
        supportedLocales: AppLocales.supported,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routerConfig: _router,
        // The offline banner is above every route (NFR-14, #155).
        builder: (context, child) => OfflineBannerHost(
          monitor: widget.dependencies.connectivity,
          // Entry pushes (P-F05.3); without them it only shows its child.
          child: EntryPushHost(
            messages: widget.dependencies.entryPushMessages,
            mayShow: () =>
                widget.dependencies.session.membershipStatus ==
                MembershipStatus.approved,
            onOpen: _openPermission,
            namesOf: (id) => _entryNames(context, id),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }

  /// Who may enter with a permission, and where, from the signed-in resident's
  /// own list. A permission that is not in it may be new, so the list is read
  /// once more.
  Future<({String guest, String gate})?> _entryNames(
    BuildContext context,
    String permissionId,
  ) async {
    if (widget.dependencies.permissionRepository == null) return null;
    final permissions = context.read<PermissionsController>();
    ({String guest, String gate})? find() {
      for (final view in permissions.all) {
        if (view.id != permissionId) continue;
        final permission = view.permission;
        return (
          guest: permission.guestName,
          gate: permissions.gateName(permission.gateId),
        );
      }
      return null;
    }

    if (find() case final names?) return names;
    await permissions.load();
    // A newer load took over: its answer is the one that counts.
    if (permissions.isLoading) {
      final loaded = Completer<void>();
      void check() {
        if (!permissions.isLoading && !loaded.isCompleted) loaded.complete();
      }

      permissions.addListener(check);
      await loaded.future;
      permissions.removeListener(check);
    }
    return find();
  }

  /// Opens S-04 on top of the current screen. If the same permission is already
  /// open, it is replaced, so that it shows the new entry.
  void _openPermission(String permissionId) {
    const name = AppRoutes.permissionDetails;
    final parameters = {'permissionId': permissionId};
    final target = _router.namedLocation(name, pathParameters: parameters);
    if (_router.state.matchedLocation == target) {
      _router.pushReplacementNamed(name, pathParameters: parameters);
    } else {
      _router.pushNamed(name, pathParameters: parameters);
    }
  }
}
