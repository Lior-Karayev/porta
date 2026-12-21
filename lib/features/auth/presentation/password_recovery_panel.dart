import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_rules.dart';
import 'auth_form_widgets.dart';
import 'password_recovery_controller.dart';

/// The title of the S-01 app bar for a recovery [stage].
String recoveryTitle(BuildContext context, RecoveryStage stage) {
  final l10n = context.l10n;
  return switch (stage) {
    RecoveryStage.signIn => l10n.signInTitle,
    RecoveryStage.requestForm ||
    RecoveryStage.requestSent => l10n.recoveryRequestTitle,
    RecoveryStage.newPassword => l10n.recoveryNewPasswordTitle,
    RecoveryStage.linkError => l10n.recoveryLinkErrorTitle,
  };
}

/// The body of S-01 for every stage except the plain sign-in form: request,
/// neutral confirmation, new-password form and link error (AC-14.34 to
/// AC-14.38). Each state has loading, error and success; errors carry an
/// icon, not colour alone.
class PasswordRecoveryPanel extends StatelessWidget {
  /// Creates the panel for the controller's current stage.
  const PasswordRecoveryPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final stage = context.select<PasswordRecoveryController, RecoveryStage>(
      (c) => c.stage,
    );
    return switch (stage) {
      RecoveryStage.requestForm => const _RequestForm(),
      RecoveryStage.requestSent => const _RequestSent(),
      RecoveryStage.newPassword => const _NewPasswordForm(),
      RecoveryStage.linkError => const _LinkError(),
      RecoveryStage.signIn => const SizedBox.shrink(),
    };
  }
}

class _RequestForm extends StatefulWidget {
  const _RequestForm();

  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  final _email = TextEditingController();
  bool _emailInvalid = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final recovery = context.read<PasswordRecoveryController>();
    if (recovery.isBusy) return;
    // A malformed address makes no request (fast feedback, as on sign-up).
    final invalid = !AuthRules.isPlausibleEmail(_email.text);
    setState(() => _emailInvalid = invalid);
    if (invalid) return;
    await recovery.requestReset(_email.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final recovery = context.watch<PasswordRecoveryController>();
    final failure = recovery.failure;
    final emailError = _emailInvalid || failure is InvalidInputFailure
        ? l10n.errorEmailInvalid
        : null;
    final message = messageForFailure(context, failure);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.recoveryRequestIntro,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        AuthTextField(
          controller: _email,
          label: l10n.emailLabel,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.done,
          enabled: !recovery.isBusy,
          onSubmitted: _submit,
          errorText: emailError,
        ),
        if (message != null) ...[
          const SizedBox(height: 16),
          AuthErrorMessage(message: message),
        ],
        const SizedBox(height: 24),
        AuthSubmitButton(
          label: l10n.recoverySendLink,
          isBusy: recovery.isBusy,
          onPressed: _submit,
        ),
        const SizedBox(height: 8),
        const _BackToSignInButton(),
      ],
    );
  }
}

class _RequestSent extends StatelessWidget {
  const _RequestSent();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final recovery = context.watch<PasswordRecoveryController>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.mark_email_read_outlined, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.recoverySentMessage(recovery.requestedEmail ?? ''),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: recovery.showRequestForm,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
          child: Text(l10n.recoveryUseAnotherAddress),
        ),
        const SizedBox(height: 8),
        const _BackToSignInButton(),
      ],
    );
  }
}

class _NewPasswordForm extends StatefulWidget {
  const _NewPasswordForm();

  @override
  State<_NewPasswordForm> createState() => _NewPasswordFormState();
}

class _NewPasswordFormState extends State<_NewPasswordForm> {
  final _password = TextEditingController();
  bool _tooShort = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final recovery = context.read<PasswordRecoveryController>();
    if (recovery.isBusy) return;
    // A short password makes no request (AC-14.38).
    final tooShort = _password.text.length < AuthRules.minPasswordLength;
    setState(() => _tooShort = tooShort);
    if (tooShort) return;
    await recovery.saveNewPassword(_password.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final recovery = context.watch<PasswordRecoveryController>();
    final failure = recovery.failure;
    final passwordError = _tooShort || failure is InvalidInputFailure
        ? l10n.errorPasswordTooShort
        : null;
    final message = messageForFailure(context, failure);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthTextField(
          controller: _password,
          label: l10n.recoveryNewPasswordLabel,
          obscure: true,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.done,
          enabled: !recovery.isBusy,
          onSubmitted: _submit,
          helperText: l10n.errorPasswordTooShort,
          errorText: passwordError,
        ),
        if (message != null) ...[
          const SizedBox(height: 16),
          AuthErrorMessage(message: message),
        ],
        const SizedBox(height: 24),
        AuthSubmitButton(
          label: l10n.recoverySavePassword,
          isBusy: recovery.isBusy,
          onPressed: _submit,
        ),
        const SizedBox(height: 8),
        const _BackToSignInButton(),
      ],
    );
  }
}

class _LinkError extends StatelessWidget {
  const _LinkError();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final recovery = context.watch<PasswordRecoveryController>();
    final message =
        messageForFailure(context, recovery.failure) ??
        l10n.recoveryLinkErrorMessage;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthErrorMessage(message: message),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: recovery.isBusy ? null : recovery.showRequestForm,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(l10n.recoveryRequestNewLink),
        ),
        const SizedBox(height: 8),
        const _BackToSignInButton(),
      ],
    );
  }
}

class _BackToSignInButton extends StatelessWidget {
  const _BackToSignInButton();

  @override
  Widget build(BuildContext context) {
    final recovery = context.watch<PasswordRecoveryController>();
    return TextButton(
      onPressed: recovery.isBusy ? null : recovery.backToSignIn,
      child: Text(context.l10n.recoveryBackToSignIn),
    );
  }
}
