/// The custom-scheme deep link that the password-reset email opens
/// (P-F01.2, K10/K12). The scheme is the Android `applicationId`; the host
/// is the one callback of this feature.
///
/// The same string must be in the Supabase redirect allow-list: `config.toml`
/// locally (`additional_redirect_urls`) and the dashboard on the hosted
/// project (Lior), and in the Android intent filter. `recovery_link_test`
/// checks the repository files.
const String recoveryRedirectUrl = 'il.ac.kinneret.porta://recovery-callback/';

/// Whether [link] is a reset-link callback of this app.
///
/// Only the scheme and the host are checked: the query and the fragment hold
/// the one-time code or the error that the Auth server added.
bool isRecoveryCallback(Uri link) =>
    link.scheme == 'il.ac.kinneret.porta' && link.host == 'recovery-callback';

/// What happened to a reset link that the app received.
enum RecoveryLinkOutcome {
  /// The link was accepted: the new-password form can be shown.
  passwordFormReady,

  /// The link was not used: it is not a reset link, or a user is signed in
  /// (a recovery link never replaces a running session).
  ignored,
}

/// Where reset links come from: the operating system hands the app a link
/// that the email opened. A port so tests (and Demo Mode) need no plugin.
abstract interface class RecoveryLinkSource {
  /// The reset links that open the app, **including** the one that started it
  /// (cold start): the first listener receives it. Only links for which
  /// [isRecoveryCallback] is true are emitted.
  Stream<Uri> get links;
}
