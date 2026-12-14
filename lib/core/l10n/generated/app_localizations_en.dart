// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Porta';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signInDebugBypass => 'Continue without signing in (debug only)';

  @override
  String get homeTitle => 'My permissions';

  @override
  String get signOut => 'Sign out';

  @override
  String get homeEmptyTitle => 'No permissions yet';

  @override
  String get homeEmptyBody =>
      'Create a permission to let a guest open the gate at the times you choose. Fill in the form, or describe it in your own words.';

  @override
  String get newPermission => 'New permission';

  @override
  String get newPermissionFillForm => 'Fill in the form';

  @override
  String get describeInWords => 'Describe in words (AI)';

  @override
  String get navHome => 'Home';

  @override
  String get navActivity => 'Activity';

  @override
  String get navSettings => 'Settings';

  @override
  String get createPermissionTitle => 'New permission';

  @override
  String get describeTitle => 'Describe in words';

  @override
  String get activityTitle => 'Activity';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get comingSoon => 'This screen is coming in a later task.';

  @override
  String get errorUnexpected => 'Something went wrong. Please try again.';

  @override
  String get signInSubtitle => 'Sign in to manage guest access.';

  @override
  String get signInButton => 'Sign in';

  @override
  String get signUpTitle => 'Create account';

  @override
  String get signUpButton => 'Create account';

  @override
  String get goToSignUp => 'New here? Create an account';

  @override
  String get goToSignIn => 'Already have an account? Sign in';

  @override
  String get fullNameLabel => 'Full name';

  @override
  String get emailLabel => 'Email';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordHelper => 'At least 8 characters';

  @override
  String get authBusy => 'Please wait…';

  @override
  String get errorFieldRequired => 'This field is required.';

  @override
  String get errorEmailInvalid => 'Enter a valid email address.';

  @override
  String get errorPasswordTooShort => 'Use at least 8 characters.';

  @override
  String get errorNameInvalid => 'Enter your full name (up to 80 characters).';

  @override
  String get errorInvalidCredentials => 'Email or password is incorrect.';

  @override
  String get errorEmailAlreadyUsed =>
      'This email already has an account. Sign in instead.';

  @override
  String get errorAuthUnavailable =>
      'Sign-in is not available right now. Please try again.';

  @override
  String get demoModeLabel => 'Demo Mode';

  @override
  String get demoModeSemantics =>
      'Demo Mode. This is a demonstration build. Accounts are stored only on this device and are not secure.';

  @override
  String get demoCredentialsHint =>
      'Demo accounts: resident@porta.local or admin@porta.local, password porta-demo';

  @override
  String get adminTitle => 'Community admin';

  @override
  String settingsSignedInAs(String name) {
    return 'Signed in as $name';
  }
}
