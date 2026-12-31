import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../activity/presentation/entry_push_explanation.dart';
import '../../permissions/domain/permission_view.dart';
import '../../permissions/presentation/permissions_controller.dart';
import 'invitation_qr_code.dart';
import 'share_invitation_controller.dart';
import 'share_message.dart';

/// S-05 Share invitation (FR-16, FR-18, P-F03 §10).
///
/// It opens by itself right after a permission is saved ([afterCreate]), and
/// from S-04 for an active or scheduled permission. The resident can send the
/// guest-facing message through any app (Share), copy the exact link, or
/// show a QR code. "Done" goes to the permission's details (S-04).
///
/// The message preview shows exactly what will be sent, so the resident
/// sees that it holds no private details (AC-05.8).
class ShareInvitationScreen extends StatefulWidget {
  /// Creates the screen for [permissionId]. Tests may pass a [controller].
  const ShareInvitationScreen({
    super.key,
    required this.permissionId,
    this.afterCreate = false,
    this.controller,
  });

  /// The permission whose invitation is shared.
  final String permissionId;

  /// True when S-05 replaced S-03 after a save: "Done" then opens S-04.
  /// Otherwise "Done" goes back to where the resident came from.
  final bool afterCreate;

  /// A controller to use instead of building one.
  final ShareInvitationController? controller;

  @override
  State<ShareInvitationScreen> createState() => _ShareInvitationScreenState();
}

class _ShareInvitationScreenState extends State<ShareInvitationScreen> {
  late final ShareInvitationController _controller =
      widget.controller ?? _build(context.read<AppDependencies>());

  ShareInvitationController _build(AppDependencies deps) =>
      ShareInvitationController(
        invitations: deps.invitationRepository!,
        permissions: deps.permissionRepository!,
        shareService: deps.shareService!,
        permissionId: widget.permissionId,
      );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _done() {
    if (!widget.afterCreate && context.canPop()) {
      context.pop();
      return;
    }
    context.pushReplacementNamed(
      AppRoutes.permissionDetails,
      pathParameters: {'permissionId': widget.permissionId},
    );
  }

  Future<void> _showQr(String guestName) async {
    final link = _controller.link;
    if (link == null || !await _controller.prepareQr() || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        child: _QrPage(
          link: link,
          guestName: guestName,
          onClose: () => Navigator.of(dialogContext).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final list = context.watch<PermissionsController>();
    final isDemo = context.read<AppDependencies>().isDemoMode;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.shareInvitationTitle),
        automaticallyImplyLeading: false,
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final c = _controller;
          final view = c.view;
          final link = c.link;
          final message = view == null || link == null
              ? null
              : _message(context, view, link, list);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (view != null)
                Text(
                  l10n.shareInvitationIntro(view.permission.guestName),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              const SizedBox(height: 12),
              ..._stateMessage(context, c),
              if (message != null && c.state == ShareInvitationState.ready) ...[
                Text(
                  l10n.shareMessagePreviewLabel,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(message),
                  ),
                ),
                if (isDemo)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      l10n.shareDemoNote,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('share-invitation'),
                icon: const Icon(Icons.share),
                label: Text(l10n.shareButton),
                onPressed: c.canAct && message != null
                    ? () => c.share(message)
                    : null,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('copy-link'),
                icon: const Icon(Icons.copy),
                label: Text(l10n.copyLinkButton),
                onPressed: c.canAct ? c.copyLink : null,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('show-qr'),
                icon: const Icon(Icons.qr_code_2),
                label: Text(l10n.showQrButton),
                onPressed: c.canAct && view != null
                    ? () => _showQr(view.permission.guestName)
                    : null,
              ),
              if (c.notice case final notice?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _NoticeText(notice: notice),
                ),
              // After a save only: the moment a guest is on the way
              // (P-F05.3 §8 rule 6).
              if (widget.afterCreate) const EntryPushExplanation(),
              const SizedBox(height: 16),
              TextButton(
                key: const Key('share-done'),
                onPressed: _done,
                child: Text(l10n.shareDone),
              ),
            ],
          );
        },
      ),
    );
  }

  String _message(
    BuildContext context,
    PermissionView view,
    String link,
    PermissionsController list,
  ) => buildShareMessage(
    l10n: context.l10n,
    view: view,
    gateName: list.gateName(view.permission.gateId),
    link: link,
    location: list.location,
    localeName: Localizations.localeOf(context).toLanguageTag(),
    firstDayOfWeekIndex: MaterialLocalizations.of(context).firstDayOfWeekIndex,
  );

  /// The loading, error and "cannot share" states (AC-05.9, AC-05.13).
  List<Widget> _stateMessage(
    BuildContext context,
    ShareInvitationController c,
  ) {
    final l10n = context.l10n;
    return switch (c.state) {
      ShareInvitationState.loading => [
        Row(
          children: [
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(l10n.shareLinkPreparing)),
          ],
        ),
      ],
      ShareInvitationState.failed => [
        _ErrorBox(text: l10n.shareLinkFailed),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonal(
            key: const Key('share-retry'),
            onPressed: c.load,
            child: Text(l10n.retry),
          ),
        ),
      ],
      ShareInvitationState.notAvailable => [
        _ErrorBox(text: l10n.shareNotAvailable),
      ],
      ShareInvitationState.cancelled => [_ErrorBox(text: l10n.shareCancelled)],
      ShareInvitationState.notShareable => [
        _ErrorBox(text: l10n.shareNotShareable),
      ],
      ShareInvitationState.ready => const [],
    };
  }
}

/// The result of the last action as text, never by colour alone (NFR-15).
class _NoticeText extends StatelessWidget {
  const _NoticeText({required this.notice});

  final ShareNotice notice;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (notice == ShareNotice.copied) {
      return Row(
        children: [
          const Icon(Icons.check_circle_outline),
          const SizedBox(width: 8),
          Expanded(child: Text(l10n.shareLinkCopied)),
        ],
      );
    }
    final text = switch (notice) {
      ShareNotice.copyFailed => l10n.shareCopyFailed,
      ShareNotice.shareUnavailable => l10n.shareUnavailable,
      ShareNotice.checkFailed => l10n.shareCheckFailed,
      ShareNotice.copied => l10n.shareLinkCopied,
    };
    return _ErrorBox(text: text);
  }
}

/// A message in the error colours, with its text always visible.
class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
    );
  }
}

/// The full-screen QR code (FR-18).
class _QrPage extends StatelessWidget {
  const _QrPage({
    required this.link,
    required this.guestName,
    required this.onClose,
  });

  final String link;
  final String guestName;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.qrTitle),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            key: const Key('qr-close'),
            tooltip: l10n.qrClose,
            icon: const Icon(Icons.close),
            onPressed: onClose,
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InvitationQrCode(
                key: const Key('invitation-qr'),
                data: link,
                semanticLabel: l10n.qrSemanticLabel,
              ),
              const SizedBox(height: 16),
              Text(l10n.qrHint(guestName), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
