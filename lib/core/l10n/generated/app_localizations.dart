import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_he.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('he'),
  ];

  /// Application name shown in the task switcher and app bars.
  ///
  /// In en, this message translates to:
  /// **'Porta'**
  String get appTitle;

  /// Title of the sign-in screen (S-01).
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInTitle;

  /// Debug-build-only button that marks the session as signed in.
  ///
  /// In en, this message translates to:
  /// **'Continue without signing in (debug only)'**
  String get signInDebugBypass;

  /// App bar title of the resident home screen (S-02).
  ///
  /// In en, this message translates to:
  /// **'My permissions'**
  String get homeTitle;

  /// Sign-out action (app bar on S-02, settings on S-12).
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// Empty-state title on S-02.
  ///
  /// In en, this message translates to:
  /// **'No permissions yet'**
  String get homeEmptyTitle;

  /// Empty-state explanation on S-02.
  ///
  /// In en, this message translates to:
  /// **'Create a permission to let a guest open the gate at the times you choose. Fill in the form, or describe it in your own words.'**
  String get homeEmptyBody;

  /// Primary action that starts creating a permission.
  ///
  /// In en, this message translates to:
  /// **'New permission'**
  String get newPermission;

  /// Chooser option that opens the creation form (S-03).
  ///
  /// In en, this message translates to:
  /// **'Fill in the form'**
  String get newPermissionFillForm;

  /// Action that opens the AI description screen (S-13).
  ///
  /// In en, this message translates to:
  /// **'Describe in words (AI)'**
  String get describeInWords;

  /// Bottom navigation label for S-02.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// Bottom navigation label for S-06.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get navActivity;

  /// Bottom navigation label for S-12.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// Title of the creation form (S-03).
  ///
  /// In en, this message translates to:
  /// **'New permission'**
  String get createPermissionTitle;

  /// Title of the AI description screen (S-13).
  ///
  /// In en, this message translates to:
  /// **'Describe in words'**
  String get describeTitle;

  /// Title of the activity screen (S-06).
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activityTitle;

  /// Title of the settings screen (S-12).
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Body text of placeholder screens.
  ///
  /// In en, this message translates to:
  /// **'This screen is coming in a later task.'**
  String get comingSoon;

  /// Generic error message for an unexpected failure.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorUnexpected;

  /// Subtitle under the S-01 title.
  ///
  /// In en, this message translates to:
  /// **'Sign in to manage guest access.'**
  String get signInSubtitle;

  /// Primary button on the sign-in form.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInButton;

  /// Title of the sign-up screen and its primary button.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signUpTitle;

  /// Primary button on the sign-up form.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signUpButton;

  /// Link from sign-in to sign-up.
  ///
  /// In en, this message translates to:
  /// **'New here? Create an account'**
  String get goToSignUp;

  /// Link from sign-up to sign-in.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get goToSignIn;

  /// Label of the full-name field.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get fullNameLabel;

  /// Label of the email field.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// Label of the password field.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// Hint under the sign-up password field.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters'**
  String get passwordHelper;

  /// Screen-reader announcement and progress label while a sign-in or sign-up request runs.
  ///
  /// In en, this message translates to:
  /// **'Please wait…'**
  String get authBusy;

  /// Inline error for an empty field.
  ///
  /// In en, this message translates to:
  /// **'This field is required.'**
  String get errorFieldRequired;

  /// Inline error for an email that is not shaped like an address.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get errorEmailInvalid;

  /// Inline error for a password shorter than 8 characters.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters.'**
  String get errorPasswordTooShort;

  /// Inline error for an empty or too long name.
  ///
  /// In en, this message translates to:
  /// **'Enter your full name (up to 80 characters).'**
  String get errorNameInvalid;

  /// Shown when sign-in fails. It never says which of the two was wrong.
  ///
  /// In en, this message translates to:
  /// **'Email or password is incorrect.'**
  String get errorInvalidCredentials;

  /// Shown when sign-up uses an existing email.
  ///
  /// In en, this message translates to:
  /// **'This email already has an account. Sign in instead.'**
  String get errorEmailAlreadyUsed;

  /// Shown when the authentication service or device storage fails.
  ///
  /// In en, this message translates to:
  /// **'Sign-in is not available right now. Please try again.'**
  String get errorAuthUnavailable;

  /// Visible label on S-01 and S-02 in the demo build (AC-14.18).
  ///
  /// In en, this message translates to:
  /// **'Demo Mode'**
  String get demoModeLabel;

  /// Screen-reader label of the Demo Mode label.
  ///
  /// In en, this message translates to:
  /// **'Demo Mode. This is a demonstration build. Accounts are stored only on this device and are not secure.'**
  String get demoModeSemantics;

  /// Developer hint on S-01 in debug builds only. Fake credentials.
  ///
  /// In en, this message translates to:
  /// **'Demo accounts: resident@porta.local or admin@porta.local, password porta-demo'**
  String get demoCredentialsHint;

  /// Title of the administrator-only screen (S-08 placeholder).
  ///
  /// In en, this message translates to:
  /// **'Community admin'**
  String get adminTitle;

  /// Settings line that shows who is signed in.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String settingsSignedInAs(String name);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'he'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'he':
      return AppLocalizationsHe();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
