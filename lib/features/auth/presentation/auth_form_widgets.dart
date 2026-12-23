import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/auth_failure.dart';
import '../../../core/errors/app_failure.dart';

/// A text field for an email address or a password.
///
/// Both are always laid out left to right, even in the Hebrew UI, because
/// they are typed in Latin letters (Master PRD, S-01).
class AuthTextField extends StatelessWidget {
  /// Creates the field.
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    this.errorText,
    this.helperText,
    this.obscure = false,
    this.keyboardType,
    this.autofillHints,
    this.textInputAction = TextInputAction.next,
    this.leftToRight = true,
    this.enabled = true,
    this.onSubmitted,
  });

  /// Holds the typed text.
  final TextEditingController controller;

  /// The visible label.
  final String label;

  /// An inline error shown under the field, or null.
  final String? errorText;

  /// A hint shown under the field, or null.
  final String? helperText;

  /// Whether the text is hidden (passwords).
  final bool obscure;

  /// The keyboard type.
  final TextInputType? keyboardType;

  /// Autofill hints for the platform.
  final Iterable<String>? autofillHints;

  /// What the keyboard action button does.
  final TextInputAction textInputAction;

  /// Whether the text is forced left to right.
  final bool leftToRight;

  /// Whether the field accepts input.
  final bool enabled;

  /// Called when the user submits from the keyboard.
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      textDirection: leftToRight ? TextDirection.ltr : null,
      autocorrect: false,
      enableSuggestions: !obscure,
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        errorText: errorText,
        border: const OutlineInputBorder(),
      ),
    );
  }
}

/// The form-level error line (not tied to one field), with an icon so the
/// error is not conveyed by colour alone.
class AuthErrorMessage extends StatelessWidget {
  /// Creates the message line for [message].
  const AuthErrorMessage({super.key, required this.message});

  /// The localised message.
  final String message;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The primary button of an auth form: disabled while a request runs, with
/// a progress indicator and a screen-reader label that says it is busy.
class AuthSubmitButton extends StatelessWidget {
  /// Creates the button.
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.isBusy,
    required this.onPressed,
  });

  /// The button text.
  final String label;

  /// Whether a request is running.
  final bool isBusy;

  /// Called when tapped (never while [isBusy]).
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: isBusy ? null : onPressed,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      child: isBusy
          ? Semantics(
              label: context.l10n.authBusy,
              child: const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Text(label),
    );
  }
}

/// Turns a failure into the localised message the user sees, or null when
/// the failure belongs to a single field (shown inline instead).
///
/// The developer-only `detail` is never shown.
String? messageForFailure(BuildContext context, AppFailure? failure) {
  final l10n = context.l10n;
  return switch (failure) {
    null => null,
    InvalidCredentialsFailure() => l10n.errorInvalidCredentials,
    EmailAlreadyUsedFailure() => l10n.errorEmailAlreadyUsed,
    InvalidInputFailure() => null,
    // Not an error: the sign-up screen shows its own notice for it.
    SignUpPendingConfirmation() => null,
    AuthUnavailableFailure() => l10n.errorAuthUnavailable,
    AuthRecoveryLinkFailure() => l10n.recoveryLinkErrorMessage,
    AuthRateLimitedFailure() => l10n.errorRateLimited,
    _ => l10n.errorUnexpected,
  };
}
