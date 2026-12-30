import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/time/community_time.dart';
import '../domain/guest_invitation.dart';
import '../domain/guest_invitation_repository.dart';
import 'guest_invitation_controller.dart';

/// S-11 In-app invitation (FR-22, P-F03.3 §10): what the browser page W-01
/// shows a guest, inside Porta.
///
/// It needs no account. The texts and the order are those of W-01. "Open gate"
/// comes with slice 3, after P-F04.3.
///
/// [token] is a secret (NFR-05). It is passed to this widget in memory and
/// must never be part of a route's path or query. A new [token] replaces the
/// invitation on the screen.
class GuestInvitationScreen extends StatefulWidget {
  /// Creates the screen for the link with [token].
  const GuestInvitationScreen({
    super.key,
    required this.token,
    required this.repository,
  });

  /// The text after `#` in the link, or empty when there was none.
  final String token;

  /// Where the status comes from.
  final GuestInvitationRepository repository;

  @override
  State<GuestInvitationScreen> createState() => _GuestInvitationScreenState();
}

class _GuestInvitationScreenState extends State<GuestInvitationScreen> {
  late final GuestInvitationController _controller = GuestInvitationController(
    repository: widget.repository,
  );
  late final AppLifecycleListener _lifecycle;
  final _buttonFocus = FocusNode(debugLabel: 'S-11 check again');
  final _messageFocus = FocusNode(
    debugLabel: 'S-11 message',
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    // Timers stand still while the app is in the background, so an old state
    // could otherwise stay on the screen after coming back (FD-04.15). Like the
    // page, it asks only after the app was hidden, not after a dialog of
    // Android that only covered it.
    _lifecycle = AppLifecycleListener(onShow: _controller.check);
    _controller
      ..addListener(_keepFocus)
      ..open(widget.token);
  }

  /// Moves the focus to the message when the button that has it goes away, as
  /// W-01 does. Otherwise a person who uses a screen reader or a keyboard would
  /// be sent back to the top of the screen.
  void _keepFocus() {
    if (_controller.action == null && _buttonFocus.hasFocus) {
      _messageFocus.requestFocus();
    }
  }

  @override
  void didUpdateWidget(GuestInvitationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      // The controller notifies at once, which is not allowed during a build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.open(widget.token);
      });
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _controller.dispose();
    _buttonFocus.dispose();
    _messageFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.guestInvitationTitle)),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _controller,
        // Not a lazy list: that would drop the button, and its focus, when it
        // is far below the screen (large text).
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_controller.isLoading)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    // Announced, because the button stays and says nothing new.
                    child: Semantics(
                      liveRegion: true,
                      child: CircularProgressIndicator(
                        semanticsLabel: context.l10n.guestLoading,
                      ),
                    ),
                  ),
                )
              else
                ..._answer(context, _controller.invitation),
              if (_controller.action case final action?) ...[
                const SizedBox(height: 24),
                // The key keeps this the same button, with its focus, while the
                // rest of the screen changes.
                FilledButton.tonal(
                  key: const Key('guest-check-again'),
                  focusNode: _buttonFocus,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  // Not disabled while a question runs: that would drop the
                  // focus.
                  onPressed: () {
                    if (!_controller.isLoading) _controller.check();
                  },
                  child: Text(switch (action) {
                    GuestInvitationAction.checkAgain =>
                      context.l10n.guestCheckAgain,
                    GuestInvitationAction.tryAgain =>
                      context.l10n.guestTryAgain,
                  }),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _answer(BuildContext context, GuestInvitation? invitation) {
    final l10n = context.l10n;
    final details = invitation?.details;
    return [
      if (details != null) ...[
        Text(
          l10n.guestGreeting(_isolated(details.guestName)),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
      ],
      _StateMessage(
        focusNode: _messageFocus,
        state: invitation?.state,
        text: _message(context, invitation),
      ),
      if (details != null) ...[
        const SizedBox(height: 16),
        _Row(
          label: l10n.guestLabelCommunity,
          value: _isolated(details.communityName),
        ),
        _Row(label: l10n.guestLabelGate, value: _isolated(details.gateName)),
        if (details.validFrom case final from?)
          _Row(label: l10n.guestLabelFrom, value: _time(context, from)),
        if (details.validUntil case final until?)
          _Row(label: l10n.guestLabelUntil, value: _time(context, until)),
        _Row(
          label: l10n.guestLabelTimeZone,
          value: _isolated(details.timeZone),
        ),
        if (!invitation!.state.isFinal)
          _Row(
            label: l10n.guestLabelOpenings,
            value: _isolated('${details.remainingOpenings}'),
          ),
      ],
    ];
  }

  String _message(BuildContext context, GuestInvitation? invitation) {
    final l10n = context.l10n;
    final details = invitation?.details;
    return switch (invitation?.state) {
      null => l10n.guestStatusUnavailable,
      GuestInvitationState.ready => l10n.guestReady,
      GuestInvitationState.notStarted => l10n.guestNotStarted(
        _time(context, details!.nextWindowStart!),
      ),
      GuestInvitationState.outsideHours => l10n.guestOutsideHours(
        _time(context, details!.nextWindowStart!),
        _time(context, details.nextWindowEnd!),
      ),
      GuestInvitationState.suspended => l10n.guestNotActive,
      GuestInvitationState.gateInactive => l10n.guestGateUnavailable,
      GuestInvitationState.cancelled => l10n.guestCancelled,
      GuestInvitationState.expired => l10n.guestExpired,
      GuestInvitationState.exhausted => l10n.guestExhausted,
      GuestInvitationState.invalidLink => l10n.guestInvalidLink,
    };
  }

  /// [instant] on the community's wall clock as `ddd dd/MM HH:mm` (NFR-17).
  /// The numbers are kept left to right inside a Hebrew sentence.
  String _time(BuildContext context, DateTime instant) {
    final locale = Localizations.localeOf(context).toString();
    final local = communityWallClock(
      instant,
      zone: _controller.invitation!.details!.timeZone,
    );
    final day = DateFormat('EEE', locale).format(local);
    final numbers = DateFormat('dd/MM HH:mm', locale).format(local);
    return '$day \u2066$numbers\u2069';
  }
}

/// [text] from outside, with its own direction, so it cannot reorder the words
/// around it (Unicode "first strong isolate"). Direction controls inside [text]
/// are removed, because one of them could end the isolate. So could a line
/// break, which becomes a space.
///
/// Not for the app's own texts: [_GuestInvitationScreenState._time] needs its
/// direction marks.
String _isolated(String text) {
  final oneLine = text
      .replaceAll(_directionControls, '')
      .replaceAll(_lineBreaksAndControls, ' ');
  return '\u2068$oneLine\u2069';
}

final _directionControls = RegExp('[\u202A-\u202E\u2066-\u2069]');
final _lineBreaksAndControls = RegExp(
  '[\u0000-\u001F\u007F-\u009F\u2028\u2029]+',
);

/// What the guest can do now, in words and with an icon, never by colour
/// alone. A screen reader announces it when it appears (NFR-15).
class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.focusNode,
    required this.state,
    required this.text,
  });

  /// Takes the focus when the button goes away.
  final FocusNode focusNode;

  /// Null when the invitation could not be checked.
  final GuestInvitationState? state;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, background, foreground) = switch (state) {
      GuestInvitationState.ready => (
        Icons.check_circle_outline,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      GuestInvitationState.notStarted || GuestInvitationState.outsideHours => (
        Icons.schedule,
        scheme.surfaceContainerHighest,
        scheme.onSurface,
      ),
      null ||
      GuestInvitationState.suspended ||
      GuestInvitationState.gateInactive => (
        Icons.info_outline,
        scheme.surfaceContainerHighest,
        scheme.onSurface,
      ),
      GuestInvitationState.cancelled ||
      GuestInvitationState.expired ||
      GuestInvitationState.exhausted ||
      GuestInvitationState.invalidLink => (
        Icons.block,
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return Focus(
      focusNode: focusNode,
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(icon, color: foreground),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  key: const Key('guest-message'),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One detail: its label above its value, read out together.
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;

  /// A text from outside comes here through [_isolated].
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          Text(value, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    ),
  );
}
