import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/entry_push_messages.dart';

/// Brings entry pushes into the app (P-F05.3): a tap on a notification opens
/// its permission (AC-06.48), and a push that arrives while the app is open is
/// a message inside it (AC-06.49).
///
/// It is above every route and shows only [child]. Without [messages], in a
/// build without push, it does nothing.
class EntryPushHost extends StatefulWidget {
  /// Creates the host.
  const EntryPushHost({
    super.key,
    required this.messages,
    required this.mayShow,
    required this.onOpen,
    required this.namesOf,
    required this.child,
  });

  /// The pushes, or null in a build without push.
  final EntryPushMessages? messages;

  /// Whether an approved resident is signed in. Otherwise a push that still
  /// arrives opens and shows nothing, and the app stays on sign-in.
  final bool Function() mayShow;

  /// Opens the permission with this ID.
  final void Function(String permissionId) onOpen;

  /// The guest and the gate of a permission of the signed-in resident, or null
  /// if it is not theirs or cannot be read now.
  final Future<({String guest, String gate})?> Function(String permissionId)
  namesOf;

  /// The app.
  final Widget child;

  @override
  State<EntryPushHost> createState() => _EntryPushHostState();
}

class _EntryPushHostState extends State<EntryPushHost> {
  final _subscriptions = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    final messages = widget.messages;
    if (messages == null) return;
    // An error of the push service costs one message, not the app.
    void ignore(Object _) {}
    _subscriptions
      ..add(messages.opened.listen(_open, onError: ignore))
      ..add(messages.whileOpen.listen(_show, onError: ignore));
    // After the first frame, when the first route exists.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (await messages.openedAtStart() case final id?) _open(id);
      } on Object {
        // The app opens on its usual first screen.
      }
    });
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  void _open(String permissionId) {
    if (mounted && widget.mayShow()) widget.onOpen(permissionId);
  }

  /// Says who entered. Without the names it says nothing: the push can be a
  /// late one for somebody who used this phone before. The entry is in Activity.
  Future<void> _show(String permissionId) async {
    if (!mounted || !widget.mayShow()) return;
    final names = await widget.namesOf(permissionId);
    if (names == null || !mounted || !widget.mayShow()) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.entryNotification(names.guest, names.gate)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
