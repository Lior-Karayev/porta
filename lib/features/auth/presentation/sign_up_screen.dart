import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_rules.dart';
import 'auth_form_widgets.dart';
import 'demo_mode_banner.dart';
import 'session_controller.dart';

/// S-01 Sign up: full name, email and password.
///
/// The form checks the three fields first (AC-14.4: a short password or an
/// empty name shows an inline error and no request is made), then asks
/// [SessionController] to create the account. There is no role or community
/// input: in Demo Mode every new user is an approved resident (D-49). A
/// duplicate email shows "This email already has an account" (AC-14.3).
class SignUpScreen extends StatefulWidget {
  /// Creates the sign-up screen.
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  Set<AuthInputField> _invalid = const {};
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) context.read<SessionController>().clearFailure();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// The same checks as `LocalAuthRepository`, for instant feedback.
  Set<AuthInputField> _validate() {
    final name = _name.text.trim();
    return {
      if (name.isEmpty ||
          AuthRules.fullNameLength(name) > AuthRules.fullNameMaxLength)
        AuthInputField.fullName,
      if (!AuthRules.isPlausibleEmail(_email.text)) AuthInputField.email,
      if (_password.text.length < AuthRules.minPasswordLength)
        AuthInputField.password,
    };
  }

  Future<void> _submit() async {
    final session = context.read<SessionController>();
    if (session.isBusy) return;
    final invalid = _validate();
    setState(() {
      _invalid = invalid;
      _checked = true;
    });
    if (invalid.isNotEmpty) return;
    await session.signUp(
      fullName: _name.text,
      email: _email.text,
      password: _password.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<SessionController>();
    // Fields the repository itself rejected (it checks again).
    final failure = session.lastFailure;
    if (failure is SignUpPendingConfirmation) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.signUpTitle)),
        body: Column(
          children: [
            const DemoModeBanner(),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: _ConfirmEmailNotice(
                      onSignIn: () => context.goNamed(AppRoutes.signIn),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final invalid = {
      if (_checked) ..._invalid,
      if (failure is InvalidInputFailure) ...failure.fields,
    };
    final failureMessage = messageForFailure(context, failure);
    String? fieldError(AuthInputField field, String message) =>
        invalid.contains(field) ? message : null;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.signUpTitle)),
      body: Column(
        children: [
          const DemoModeBanner(),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuthTextField(
                        controller: _name,
                        label: l10n.fullNameLabel,
                        leftToRight: false,
                        autofillHints: const [AutofillHints.name],
                        enabled: !session.isBusy,
                        errorText: fieldError(
                          AuthInputField.fullName,
                          l10n.errorNameInvalid,
                        ),
                      ),
                      const SizedBox(height: 16),
                      AuthTextField(
                        controller: _email,
                        label: l10n.emailLabel,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        enabled: !session.isBusy,
                        errorText: fieldError(
                          AuthInputField.email,
                          l10n.errorEmailInvalid,
                        ),
                      ),
                      const SizedBox(height: 16),
                      AuthTextField(
                        controller: _password,
                        label: l10n.passwordLabel,
                        helperText: l10n.passwordHelper,
                        obscure: true,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.done,
                        enabled: !session.isBusy,
                        onSubmitted: _submit,
                        errorText: fieldError(
                          AuthInputField.password,
                          l10n.errorPasswordTooShort,
                        ),
                      ),
                      if (failureMessage != null) ...[
                        const SizedBox(height: 16),
                        AuthErrorMessage(message: failureMessage),
                      ],
                      const SizedBox(height: 24),
                      AuthSubmitButton(
                        label: l10n.signUpButton,
                        isBusy: session.isBusy,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: session.isBusy
                            ? null
                            : () => context.goNamed(AppRoutes.signIn),
                        child: Text(l10n.goToSignIn),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What the user sees after the server accepted the sign-up but wants the
/// email confirmed first (#210). The wording does not say whether the account
/// is new, so a repeated sign-up gets the same text.
class _ConfirmEmailNotice extends StatelessWidget {
  const _ConfirmEmailNotice({required this.onSignIn});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.mark_email_read_outlined, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.signUpConfirmEmailNotice)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: onSignIn,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(l10n.signInButton),
        ),
      ],
    );
  }
}
