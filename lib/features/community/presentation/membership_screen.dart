import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/membership_repository.dart';
import 'membership_controller.dart';
import 'membership_widgets.dart';

/// Which sub-state of S-01 a signed-in user without an approved membership
/// sees.
enum MembershipView {
  /// No request yet: the Join form.
  none,

  /// The request waits for the administrator.
  pending,

  /// The request was rejected: the user may join again.
  rejected,

  /// The user was removed: only Sign out.
  removed,
}

/// The membership states of S-01 (P-F01.3 §10). The community's name is not
/// shown to a user who is not approved.
class MembershipScreen extends StatefulWidget {
  /// Creates the screen for [view].
  const MembershipScreen({
    required this.repository,
    required this.view,
    required this.onRefresh,
    required this.onSignOut,
    super.key,
  });

  /// Where join and cancel are sent.
  final MembershipRepository repository;

  /// The sub-state to show.
  final MembershipView view;

  /// Reads the session again; false when the server could not be asked.
  final Future<bool> Function() onRefresh;

  /// Signs the user out.
  final Future<void> Function() onSignOut;

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  late final MembershipController _controller = MembershipController(
    repository: widget.repository,
    refreshSession: widget.onRefresh,
  );
  final TextEditingController _code = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    final l10n = context.l10n;
    final confirmed = await confirmMembershipAction(
      context,
      question: l10n.membershipCancelQuestion,
      confirm: l10n.membershipCancelRequest,
      back: l10n.membershipKeepRequest,
    );
    if (confirmed && mounted) await _controller.cancel();
  }

  String? _message(MembershipNotice? notice) {
    final l10n = context.l10n;
    return switch (notice) {
      null => null,
      MembershipNotice.emptyCode => l10n.membershipCodeEmpty,
      MembershipNotice.codeNotFound => l10n.membershipCodeNotFound,
      MembershipNotice.tooManyAttempts => l10n.membershipTooManyAttempts,
      MembershipNotice.unreachable => l10n.membershipUnreachable,
      MembershipNotice.refused => l10n.membershipRefused,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = switch (widget.view) {
      MembershipView.none => l10n.membershipJoinTitle,
      MembershipView.pending => l10n.membershipPendingTitle,
      MembershipView.rejected => l10n.membershipRejectedTitle,
      MembershipView.removed => l10n.membershipRemovedTitle,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      key: ValueKey('membership-title-${widget.view.name}'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ..._content(),
                  const SizedBox(height: 16),
                  TextButton(
                    key: const ValueKey('membership-sign-out'),
                    style: TextButton.styleFrom(
                      minimumSize: membershipButtonSize,
                    ),
                    onPressed: widget.onSignOut,
                    child: Text(l10n.signOut),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content() {
    final l10n = context.l10n;
    final busy = _controller.isBusy;
    final message = _message(_controller.notice);
    switch (widget.view) {
      case MembershipView.none:
      case MembershipView.rejected:
        return [
          if (widget.view == MembershipView.rejected) ...[
            Text(l10n.membershipEnterAnotherCode, textAlign: TextAlign.center),
            const SizedBox(height: 16),
          ],
          TextField(
            key: const ValueKey('membership-code'),
            controller: _code,
            // A code is Latin text, also in the Hebrew interface.
            textDirection: TextDirection.ltr,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.membershipCodeLabel,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _controller.join(_code.text),
          ),
          if (message != null) MembershipErrorText(message),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('membership-join'),
            style: FilledButton.styleFrom(minimumSize: membershipButtonSize),
            onPressed: busy ? null : () => _controller.join(_code.text),
            child: Text(l10n.membershipJoin),
          ),
        ];
      case MembershipView.pending:
        return [
          if (message != null) MembershipErrorText(message),
          FilledButton(
            key: const ValueKey('membership-check-again'),
            style: FilledButton.styleFrom(minimumSize: membershipButtonSize),
            onPressed: busy ? null : _controller.checkAgain,
            child: Text(l10n.membershipCheckAgain),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const ValueKey('membership-cancel'),
            style: OutlinedButton.styleFrom(minimumSize: membershipButtonSize),
            onPressed: busy ? null : _cancel,
            child: Text(l10n.membershipCancelRequest),
          ),
        ];
      case MembershipView.removed:
        return [Text(l10n.membershipRemovedBody, textAlign: TextAlign.center)];
    }
  }
}
