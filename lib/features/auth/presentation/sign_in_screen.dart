import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import 'auth_form_widgets.dart';
import 'demo_mode_banner.dart';
import 'password_recovery_controller.dart';
import 'password_recovery_panel.dart';
import 'session_controller.dart';

/// S-01 Sign in.
///
/// Checks the two fields for fast feedback (an empty field shows an inline
/// error and no request is made, AC-14.10), then asks [SessionController] to
/// sign in. On success the router's redirect moves the user to Home; this
/// screen does not navigate by itself. Wrong credentials show one generic
/// message that never says which field was wrong (AC-14.2).
///
/// "Forgot password" and the states of password recovery are sub-states of
/// this screen, not new screens (Q-F012-4): [PasswordRecoveryController]
/// says which one is shown and `PasswordRecoveryPanel` draws all but the
/// sign-in form.
class SignInScreen extends StatefulWidget {
  /// Creates the sign-in screen.
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _emailEmpty = false;
  bool _passwordEmpty = false;

  @override
  void initState() {
    super.initState();
    // Forget an error left over from another screen.
    Future<void>.microtask(() {
      if (mounted) context.read<SessionController>().clearFailure();
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final session = context.read<SessionController>();
    if (session.isBusy) return;
    final emailEmpty = _email.text.trim().isEmpty;
    final passwordEmpty = _password.text.isEmpty;
    setState(() {
      _emailEmpty = emailEmpty;
      _passwordEmpty = passwordEmpty;
    });
    if (emailEmpty || passwordEmpty) return;
    await session.signIn(email: _email.text, password: _password.text);
  }

  /// Signs in as the demo resident. Shown in development builds only.
  Future<void> _debugSignIn() async {
    final demo = context.read<AppDependencies>().debugCredentials;
    if (demo == null) return;
    await context.read<SessionController>().signIn(
      email: demo.email,
      password: demo.password,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<SessionController>();
    final deps = context.read<AppDependencies>();
    final failureMessage = messageForFailure(context, session.lastFailure);
    final recovery = context.watch<PasswordRecoveryController>();
    final inRecovery = recovery.stage != RecoveryStage.signIn;
    return Scaffold(
      appBar: AppBar(title: Text(recoveryTitle(context, recovery.stage))),
      body: Column(
        children: [
          const DemoModeBanner(),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: inRecovery
                      ? const PasswordRecoveryPanel()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (recovery.passwordChanged) ...[
                              Semantics(
                                liveRegion: true,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.check_circle_outline,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(l10n.recoveryPasswordChanged),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            Text(
                              l10n.signInSubtitle,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                            const SizedBox(height: 24),
                            AuthTextField(
                              controller: _email,
                              label: l10n.emailLabel,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              enabled: !session.isBusy,
                              errorText: _emailEmpty
                                  ? l10n.errorFieldRequired
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            AuthTextField(
                              controller: _password,
                              label: l10n.passwordLabel,
                              obscure: true,
                              autofillHints: const [AutofillHints.password],
                              textInputAction: TextInputAction.done,
                              enabled: !session.isBusy,
                              onSubmitted: _submit,
                              errorText: _passwordEmpty
                                  ? l10n.errorFieldRequired
                                  : null,
                            ),
                            if (failureMessage != null) ...[
                              const SizedBox(height: 16),
                              AuthErrorMessage(message: failureMessage),
                            ],
                            const SizedBox(height: 24),
                            AuthSubmitButton(
                              label: l10n.signInButton,
                              isBusy: session.isBusy,
                              onPressed: _submit,
                            ),
                            const SizedBox(height: 8),
                            // Demo Mode has no mail server, so no recovery there.
                            if (!deps.isDemoMode)
                              TextButton(
                                onPressed: session.isBusy
                                    ? null
                                    : recovery.showRequestForm,
                                child: Text(l10n.forgotPasswordLink),
                              ),
                            TextButton(
                              onPressed: session.isBusy
                                  ? null
                                  : () => context.goNamed(AppRoutes.signUp),
                              child: Text(l10n.goToSignUp),
                            ),
                            if (deps.config.debugShortcutsEnabled &&
                                deps.debugCredentials != null) ...[
                              const SizedBox(height: 16),
                              Text(
                                l10n.demoCredentialsHint,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: session.isBusy ? null : _debugSignIn,
                                child: Text(l10n.signInDebugBypass),
                              ),
                            ],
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
