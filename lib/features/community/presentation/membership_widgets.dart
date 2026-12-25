import 'package:material_ui/material_ui.dart';

/// The minimum height of a button on the membership and admin screens
/// (NFR-15).
const Size membershipButtonSize = Size(48, 48);

/// An error message with an icon, announced by screen readers. Errors are
/// never shown by colour alone.
class MembershipErrorText extends StatelessWidget {
  /// Creates the message.
  const MembershipErrorText(this.message, {super.key});

  /// The localised message.
  final String message;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ExcludeSemantics(child: Icon(Icons.error_outline, color: color)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(message, style: TextStyle(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks the user to confirm an action; true only when they press [confirm].
Future<bool> confirmMembershipAction(
  BuildContext context, {
  required String question,
  required String confirm,
  required String back,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      content: Text(question),
      actions: [
        TextButton(
          key: const ValueKey('membership-dialog-back'),
          style: TextButton.styleFrom(minimumSize: membershipButtonSize),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(back),
        ),
        FilledButton(
          key: const ValueKey('membership-dialog-confirm'),
          style: FilledButton.styleFrom(minimumSize: membershipButtonSize),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return answer ?? false;
}
