import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/time/community_time.dart';
import '../domain/membership_repository.dart';
import 'admin_requests_controller.dart';
import 'membership_widgets.dart';

/// S-08 Community admin: the pending join requests of the administrator's
/// community, with Approve and Reject (US-10, FR-05).
class AdminRequestsScreen extends StatefulWidget {
  /// Creates the screen.
  const AdminRequestsScreen({
    required this.repository,
    required this.onSessionChanged,
    super.key,
  });

  /// Where the list is read and decisions are sent.
  final MembershipRepository repository;

  /// Reads the session again.
  final Future<bool> Function() onSessionChanged;

  @override
  State<AdminRequestsScreen> createState() => _AdminRequestsScreenState();
}

class _AdminRequestsScreenState extends State<AdminRequestsScreen> {
  late final AdminRequestsController _controller = AdminRequestsController(
    repository: widget.repository,
    refreshSession: widget.onSessionChanged,
  );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _ask(PendingMember member, MembershipDecision decision) async {
    final approve = decision == MembershipDecision.approve;
    final community = approve ? await _controller.communityName() : null;
    if (!mounted) return;
    final l10n = context.l10n;
    final confirmed = await confirmMembershipAction(
      context,
      question: !approve
          ? l10n.adminRejectQuestion(member.fullName)
          : community == null
          ? l10n.adminApproveQuestionNoName(member.fullName)
          : l10n.adminApproveQuestion(member.fullName, community),
      confirm: approve ? l10n.adminApprove : l10n.adminReject,
      back: l10n.cancel,
    );
    if (confirmed && mounted) await _controller.decide(member, decision);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminTitle)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => RefreshIndicator(
            onRefresh: _controller.load,
            child: _list(context),
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final l10n = context.l10n;
    final requests = _controller.requests;
    final message = switch (_controller.notice) {
      null => null,
      AdminNotice.alreadyHandled => l10n.adminAlreadyHandled,
      AdminNotice.unreachable => l10n.membershipUnreachable,
      AdminNotice.refused => l10n.membershipRefused,
    };
    return ListView(
      // Pull to refresh must work on a short list too.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (message != null) MembershipErrorText(message),
        if (requests == null && _controller.isLoading)
          Center(
            child: CircularProgressIndicator(semanticsLabel: l10n.adminLoading),
          ),
        if (requests == null && !_controller.isLoading)
          Center(
            child: FilledButton(
              key: const ValueKey('admin-try-again'),
              style: FilledButton.styleFrom(minimumSize: membershipButtonSize),
              onPressed: _controller.load,
              child: Text(l10n.membershipTryAgain),
            ),
          ),
        if (requests != null && requests.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: Text(l10n.adminNoRequests, textAlign: TextAlign.center),
          ),
        for (final member in requests ?? const <PendingMember>[])
          _card(context, member),
      ],
    );
  }

  Widget _card(BuildContext context, PendingMember member) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final requested = DateFormat(
      'dd/MM/yyyy HH:mm',
      locale,
    ).format(communityWallClock(member.requestedAt));
    final busy = _controller.isDeciding;
    return Card(
      key: ValueKey('admin-request-${member.userId}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              member.fullName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(member.email, textDirection: TextDirection.ltr),
            Text(l10n.adminRequestedAt(requested)),
            const SizedBox(height: 12),
            // Side by side, or stacked when the text is large.
            OverflowBar(
              spacing: 12,
              overflowSpacing: 8,
              children: [
                FilledButton(
                  key: ValueKey('admin-approve-${member.userId}'),
                  style: FilledButton.styleFrom(
                    minimumSize: membershipButtonSize,
                  ),
                  onPressed: busy
                      ? null
                      : () => _ask(member, MembershipDecision.approve),
                  child: Text(
                    l10n.adminApprove,
                    semanticsLabel: l10n.adminApproveFor(member.fullName),
                  ),
                ),
                OutlinedButton(
                  key: ValueKey('admin-reject-${member.userId}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: membershipButtonSize,
                  ),
                  onPressed: busy
                      ? null
                      : () => _ask(member, MembershipDecision.reject),
                  child: Text(
                    l10n.adminReject,
                    semanticsLabel: l10n.adminRejectFor(member.fullName),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
