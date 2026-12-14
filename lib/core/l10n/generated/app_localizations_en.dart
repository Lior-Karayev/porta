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
  String get signInPlaceholderBody =>
      'Sign in, sign up and joining a community are coming soon.';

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
}
