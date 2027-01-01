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

  /// Placeholder text on S-01 until authentication is built.
  ///
  /// In en, this message translates to:
  /// **'Sign in, sign up and joining a community are coming soon.'**
  String get signInPlaceholderBody;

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

  /// Action that opens the describe-in-words screen (S-13).
  ///
  /// In en, this message translates to:
  /// **'Describe in words'**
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

  /// Explanation above the text field on S-13.
  ///
  /// In en, this message translates to:
  /// **'Write who the guest is, when they may enter and how many times. For example: “Grant Dana access tomorrow from 16:00 to 18:00, 2 times”.'**
  String get describeIntro;

  /// Label of the text field on S-13.
  ///
  /// In en, this message translates to:
  /// **'Describe the permission'**
  String get describeFieldLabel;

  /// Honest label under the text field on S-13 (AC-13.28, AC-13.30).
  ///
  /// In en, this message translates to:
  /// **'Drafts are made by a basic offline parser that reads simple Hebrew and English sentences. It is not AI, and your text never leaves this device.'**
  String get describeOfflineNotice;

  /// Label under the text field on S-13 when the remote engine is active (replaces describeOfflineNotice).
  ///
  /// In en, this message translates to:
  /// **'Drafts are made by AI (Gemini) when it is available, and by a basic offline parser when it is not. Check every field before you save.'**
  String get describeAiNotice;

  /// Title of the one-time data-use notice on S-13 (AC-13.29, AC-13.34).
  ///
  /// In en, this message translates to:
  /// **'Before AI drafts your sentence'**
  String get aiNoticeTitle;

  /// What is sent, in the data-use notice (AC-13.34).
  ///
  /// In en, this message translates to:
  /// **'When you tap “Create draft”, your sentence is sent to Google’s Gemini through Porta’s server. The server also adds the names of your community’s active gates. E-mail addresses and phone-like numbers are removed first.'**
  String get aiNoticeSent;

  /// The free-tier data-use risk, in the data-use notice (R-19).
  ///
  /// In en, this message translates to:
  /// **'On Gemini’s free tier, Google may use what is sent to improve its products, and human reviewers may read it.'**
  String get aiNoticeFreeTier;

  /// The personal-data guidance, in the data-use notice.
  ///
  /// In en, this message translates to:
  /// **'Please don’t enter phone numbers, addresses or other personal data. Use a role or a first name for the guest.'**
  String get aiNoticePersonalData;

  /// Accepts the data-use notice and sends the request.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get aiNoticeAccept;

  /// Declines the data-use notice for now: the offline parser drafts and nothing is sent.
  ///
  /// In en, this message translates to:
  /// **'Use basic draft'**
  String get aiNoticeUseBasic;

  /// Privacy hint on S-13.
  ///
  /// In en, this message translates to:
  /// **'Please don\'t type phone numbers, addresses or other personal data.'**
  String get describePrivacyHint;

  /// Primary button on S-13.
  ///
  /// In en, this message translates to:
  /// **'Create draft'**
  String get createDraft;

  /// Secondary button on S-13; always available.
  ///
  /// In en, this message translates to:
  /// **'Start a blank draft'**
  String get startBlankDraft;

  /// Progress text on S-13, announced to screen readers.
  ///
  /// In en, this message translates to:
  /// **'Preparing your draft…'**
  String get preparingDraft;

  /// Shown when the engine understood nothing (AC-13.2).
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t understand the text. Please fill in the form.'**
  String get describeNotUnderstood;

  /// Shown when the engine is unavailable (FR-42).
  ///
  /// In en, this message translates to:
  /// **'Drafting isn\'t available right now. Please fill in the form; your text is kept.'**
  String get describeUnavailable;

  /// Shown for invalid input (too long).
  ///
  /// In en, this message translates to:
  /// **'The text is longer than 300 characters.'**
  String get describeTooLong;

  /// Title of the drafts list (S-13a) and the Home section.
  ///
  /// In en, this message translates to:
  /// **'My drafts'**
  String get draftsTitle;

  /// Empty state of S-13a.
  ///
  /// In en, this message translates to:
  /// **'No drafts yet'**
  String get draftsEmptyTitle;

  /// Empty state explanation of S-13a.
  ///
  /// In en, this message translates to:
  /// **'Describe a permission in words, or start a blank draft. Drafts are saved on this device only.'**
  String get draftsEmptyBody;

  /// Shown when stored drafts are damaged (AC-13.24).
  ///
  /// In en, this message translates to:
  /// **'Some drafts couldn\'t be read.'**
  String get draftsUnreadable;

  /// Error on S-13a.
  ///
  /// In en, this message translates to:
  /// **'Drafts couldn\'t be loaded.'**
  String get draftsLoadFailed;

  /// Link on Home to S-13a.
  ///
  /// In en, this message translates to:
  /// **'See all drafts'**
  String get draftsSeeAll;

  /// Title of a draft without guest name.
  ///
  /// In en, this message translates to:
  /// **'Untitled draft'**
  String get draftUntitled;

  /// Chip on an incomplete draft (AC-13.22).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Incomplete: 1 field to choose} other{Incomplete: {count} fields to choose}}'**
  String draftIncomplete(int count);

  /// Chip on a complete draft.
  ///
  /// In en, this message translates to:
  /// **'Ready: nothing left to choose'**
  String get draftComplete;

  /// Engine label (AC-13.30).
  ///
  /// In en, this message translates to:
  /// **'Basic offline parser'**
  String get draftSourceLocal;

  /// Engine label (AC-13.30).
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get draftSourceManual;

  /// Engine label (AC-13.30); not used in the demo.
  ///
  /// In en, this message translates to:
  /// **'AI (Gemini)'**
  String get draftSourceGemini;

  /// Dialog title.
  ///
  /// In en, this message translates to:
  /// **'Delete this draft?'**
  String get draftDeleteTitle;

  /// Dialog body.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be undone.'**
  String get draftDeleteBody;

  /// Button.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Button.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Snackbar.
  ///
  /// In en, this message translates to:
  /// **'Draft deleted.'**
  String get draftDeleted;

  /// Dialog title when leaving the editor with unsaved changes (AC-13.14).
  ///
  /// In en, this message translates to:
  /// **'Discard this draft?'**
  String get draftDiscardTitle;

  /// Dialog body.
  ///
  /// In en, this message translates to:
  /// **'Your changes have not been saved.'**
  String get draftDiscardBody;

  /// Button.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// Button.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get keepEditing;

  /// Title of the draft editor (S-13b).
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get draftEditorTitle;

  /// Button on S-13b.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get saveDraft;

  /// Snackbar.
  ///
  /// In en, this message translates to:
  /// **'Draft saved on this device.'**
  String get draftSaved;

  /// Error on S-13b.
  ///
  /// In en, this message translates to:
  /// **'The draft couldn\'t be saved. Please try again.'**
  String get draftSaveFailed;

  /// Heading in the editor banner.
  ///
  /// In en, this message translates to:
  /// **'Your words'**
  String get draftEditorYourWords;

  /// Engine line in the editor banner.
  ///
  /// In en, this message translates to:
  /// **'Drafted by: {engine}'**
  String draftEditorEngine(String engine);

  /// Banner when a remote AI engine drafted (not used in the demo).
  ///
  /// In en, this message translates to:
  /// **'Drafted by an AI engine. Please check every field.'**
  String get draftEditorRemoteBanner;

  /// Banner when the local engine drafted (AC-13.5).
  ///
  /// In en, this message translates to:
  /// **'Drafted by the basic offline parser. Please check every field.'**
  String get draftEditorOfflineBanner;

  /// Banner after a fallback (AC-13.2).
  ///
  /// In en, this message translates to:
  /// **'AI is unavailable right now. A basic offline draft was used. Please check every field.'**
  String get draftEditorFellBackBanner;

  /// Reason line when the resident reached the daily AI cap (P-F06.3 AC-13.54).
  ///
  /// In en, this message translates to:
  /// **'You used today\'s AI drafts. Try again tomorrow.'**
  String get aiRefusedUserLimit;

  /// Reason line when the project reached the daily AI cap (P-F06.3 AC-13.54).
  ///
  /// In en, this message translates to:
  /// **'AI drafts are used up for today.'**
  String get aiRefusedGlobalLimit;

  /// Reason line when AI drafts are switched off (P-F06.3 AC-13.54).
  ///
  /// In en, this message translates to:
  /// **'AI drafts are switched off right now.'**
  String get aiRefusedSwitchedOff;

  /// Screen-reader label of the icon on the AI reason line.
  ///
  /// In en, this message translates to:
  /// **'AI drafts unavailable'**
  String get aiUnavailableLabel;

  /// Banner for a blank draft.
  ///
  /// In en, this message translates to:
  /// **'Blank draft. Fill in the fields by hand.'**
  String get draftEditorBlankBanner;

  /// Legend in the editor.
  ///
  /// In en, this message translates to:
  /// **'✦ means the parser filled this field. Please check it.'**
  String get draftEditorFilledLegend;

  /// Screen-reader label of the ✦ marker.
  ///
  /// In en, this message translates to:
  /// **'Filled by the parser'**
  String get filledByParser;

  /// Placeholder of an empty draft field.
  ///
  /// In en, this message translates to:
  /// **'Please choose'**
  String get pleaseChoose;

  /// Reason a field is empty.
  ///
  /// In en, this message translates to:
  /// **'Not in your text. Please choose.'**
  String get reasonUndetermined;

  /// Reason a field is empty.
  ///
  /// In en, this message translates to:
  /// **'The value was out of range. Please choose.'**
  String get reasonOutOfRange;

  /// Reason the opening limit is empty (AC-13.13).
  ///
  /// In en, this message translates to:
  /// **'Out of range (1–20 one-time, 1–500 recurring)'**
  String get reasonOpeningsOutOfRange;

  /// Reason a field is empty (AC-13.16).
  ///
  /// In en, this message translates to:
  /// **'End must be in the future. Please choose.'**
  String get reasonEndNotInFuture;

  /// Reason a field is empty (AC-13.10).
  ///
  /// In en, this message translates to:
  /// **'Gate not found. Please choose.'**
  String get reasonGateNotMatched;

  /// Field label.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get fieldType;

  /// Permission type.
  ///
  /// In en, this message translates to:
  /// **'One-time'**
  String get typeOneTime;

  /// Permission type.
  ///
  /// In en, this message translates to:
  /// **'Recurring'**
  String get typeRecurring;

  /// Field label.
  ///
  /// In en, this message translates to:
  /// **'Guest name'**
  String get fieldGuestName;

  /// Field label.
  ///
  /// In en, this message translates to:
  /// **'Gate'**
  String get fieldGate;

  /// Field label (one-time).
  ///
  /// In en, this message translates to:
  /// **'Starts'**
  String get fieldValidFrom;

  /// Field label (one-time).
  ///
  /// In en, this message translates to:
  /// **'Ends'**
  String get fieldValidUntil;

  /// Field label (recurring).
  ///
  /// In en, this message translates to:
  /// **'First day'**
  String get fieldStartDate;

  /// Field label (recurring).
  ///
  /// In en, this message translates to:
  /// **'Last day'**
  String get fieldEndDate;

  /// Field label (recurring).
  ///
  /// In en, this message translates to:
  /// **'Days of the week'**
  String get fieldDays;

  /// Field label (recurring).
  ///
  /// In en, this message translates to:
  /// **'Every day from'**
  String get fieldStartTime;

  /// Field label (recurring).
  ///
  /// In en, this message translates to:
  /// **'Every day until'**
  String get fieldEndTime;

  /// Field label.
  ///
  /// In en, this message translates to:
  /// **'Number of openings'**
  String get fieldMaxOpenings;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'At most 60 characters.'**
  String get errGuestTooLong;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number.'**
  String get errOpeningsNumber;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'Choose 1 to 20 openings.'**
  String get errOpeningsOneTime;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'Choose 1 to 500 openings.'**
  String get errOpeningsRecurring;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'The end must be after the start.'**
  String get errEndAfterStart;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'At most 7 days between start and end.'**
  String get errWindowTooLong;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'The end must be in the future.'**
  String get errEndNotFuture;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'At most 365 days.'**
  String get errRangeTooLong;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'The last day must not be before the first day.'**
  String get errRangeEndBeforeStart;

  /// Inline error.
  ///
  /// In en, this message translates to:
  /// **'The end time must be after the start time.'**
  String get errDailyEndAfterStart;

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

  /// Shown after sign-up when the server wants the email confirmed first (#210). Shown for a new or not yet confirmed address; a confirmed existing address gets the "already has an account" message instead.
  ///
  /// In en, this message translates to:
  /// **'Check your email to confirm your address, then sign in.'**
  String get signUpConfirmEmailNotice;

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

  /// S-12 status line while the server connection is being checked (INF.1).
  ///
  /// In en, this message translates to:
  /// **'Server: checking…'**
  String get settingsServerChecking;

  /// S-12 status line when the server answered but there is no community to show (INF.1).
  ///
  /// In en, this message translates to:
  /// **'Server: connected'**
  String get settingsServerConnected;

  /// S-12 status line when the server answered; the community name is shown as stored (INF.1).
  ///
  /// In en, this message translates to:
  /// **'Server: connected · {community}'**
  String settingsServerConnectedCommunity(String community);

  /// S-12 status line when the server did not answer in time (INF.1).
  ///
  /// In en, this message translates to:
  /// **'Server: not reachable'**
  String get settingsServerNotReachable;

  /// S-02 filter: active and scheduled permissions (FR-14).
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get permissionsFilterActive;

  /// S-02 filter: suspended permissions.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get permissionsFilterSuspended;

  /// S-02 filter: expired, exhausted and cancelled permissions.
  ///
  /// In en, this message translates to:
  /// **'Ended'**
  String get permissionsFilterEnded;

  /// S-02 when the chosen filter has no permissions.
  ///
  /// In en, this message translates to:
  /// **'No permission has this status.'**
  String get permissionsEmptyFilter;

  /// S-02 when the list cannot be read.
  ///
  /// In en, this message translates to:
  /// **'Your permissions could not be loaded.'**
  String get permissionsLoadFailed;

  /// S-02 above the saved list while the server is asked and nothing has failed; {time} is when the list was saved, for example Tue 15/12 11:00.
  ///
  /// In en, this message translates to:
  /// **'Updating. Last updated: {time}'**
  String permissionsUpdating(String time);

  /// Action that repeats a failed operation.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// Status label (FR-13).
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get permissionStatusActive;

  /// Status label: not started yet.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get permissionStatusScheduled;

  /// Status label: suspended by the resident.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get permissionStatusSuspended;

  /// Status label: the end has passed.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get permissionStatusExpired;

  /// Status label: every opening was used.
  ///
  /// In en, this message translates to:
  /// **'No openings left'**
  String get permissionStatusExhausted;

  /// Status label: cancelled for good.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get permissionStatusCancelled;

  /// Remaining openings on S-02 and S-04 (FR-14).
  ///
  /// In en, this message translates to:
  /// **'{remaining} of {total} openings left'**
  String permissionOpeningsLeft(int remaining, int total);

  /// A validity window; start and end are formatted dates.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String permissionWindow(String start, String end);

  /// S-03/S-04: the community time zone label (NFR-17).
  ///
  /// In en, this message translates to:
  /// **'Times are in the {zone} time zone.'**
  String permissionTimeZoneNote(String zone);

  /// S-03 save button.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get savePermission;

  /// Label of a date field.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get pickDate;

  /// Label of a time field.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get pickTime;

  /// S-03: the chosen gate is not active.
  ///
  /// In en, this message translates to:
  /// **'This gate is not available. Choose another one.'**
  String get errGateInactive;

  /// S-03: one-time window longer than 168 hours (PD-F02-4).
  ///
  /// In en, this message translates to:
  /// **'At most 7 days (168 hours) between start and end.'**
  String get errWindowTooLong168;

  /// S-03: a local time skipped by a clock change (FD-02.06).
  ///
  /// In en, this message translates to:
  /// **'This time does not exist on that day because the clocks change. Choose another time.'**
  String get errTimeDoesNotExist;

  /// S-03: the community time zone is unknown (FD-02.06).
  ///
  /// In en, this message translates to:
  /// **'Time zone not available. The permission cannot be saved.'**
  String get errTimeZoneUnavailable;

  /// S-03: the end is more than 1096 days away, probably a mistyped year (FD-02.04).
  ///
  /// In en, this message translates to:
  /// **'Choose an end within the next 3 years.'**
  String get errEndTooFar;

  /// S-03: the server refused without naming a field, for example the gate was turned off (Q-F022-1).
  ///
  /// In en, this message translates to:
  /// **'The server did not accept these details. Check them, and the gate, and save again.'**
  String get permissionRefused;

  /// S-03: the community or its gates could not be read, so nothing can be saved.
  ///
  /// In en, this message translates to:
  /// **'No connection. The gates could not be loaded.'**
  String get permissionFormLoadFailed;

  /// S-03: a recurring draft in a build without P-F02.4.
  ///
  /// In en, this message translates to:
  /// **'Recurring permissions cannot be saved yet. Your draft is kept.'**
  String get permissionRecurringNotYet;

  /// S-03 save failed because storage or network is unavailable (AC-01.4).
  ///
  /// In en, this message translates to:
  /// **'No connection. Your permission was not saved.'**
  String get permissionSaveOffline;

  /// Shown when the user may not use P-F02 (FD-02.01).
  ///
  /// In en, this message translates to:
  /// **'Only approved residents can manage permissions.'**
  String get permissionNotAllowed;

  /// S-03: same request ID with different input (FD-02.16).
  ///
  /// In en, this message translates to:
  /// **'This request was already used with other details. Please save again.'**
  String get permissionRequestReused;

  /// Title of S-04.
  ///
  /// In en, this message translates to:
  /// **'Permission'**
  String get permissionDetailsTitle;

  /// S-04 when the permission is unknown.
  ///
  /// In en, this message translates to:
  /// **'This permission no longer exists.'**
  String get permissionNotFound;

  /// S-04 label.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get permissionFieldStatus;

  /// S-04 label of the validity window.
  ///
  /// In en, this message translates to:
  /// **'Valid'**
  String get permissionFieldValidity;

  /// S-04 label of the remaining openings.
  ///
  /// In en, this message translates to:
  /// **'Openings'**
  String get permissionFieldOpenings;

  /// S-04 label of the next valid window (FR-14).
  ///
  /// In en, this message translates to:
  /// **'Next window'**
  String get permissionFieldNextWindow;

  /// S-04 action (FR-10).
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get permissionSuspend;

  /// S-04 action (FR-10).
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get permissionResume;

  /// S-04 action and dialog confirm (FR-11).
  ///
  /// In en, this message translates to:
  /// **'Cancel permission'**
  String get permissionCancel;

  /// Title of the cancel dialog.
  ///
  /// In en, this message translates to:
  /// **'Cancel this permission?'**
  String get permissionCancelTitle;

  /// Body of the cancel dialog (FR-11).
  ///
  /// In en, this message translates to:
  /// **'Cancelling is permanent. To change details or replace a shared link, cancel and create a new permission.'**
  String get permissionCancelBody;

  /// Cancel dialog: keep the permission (AC-04.3).
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get permissionKeep;

  /// S-04 suspend failed (AC-03.2).
  ///
  /// In en, this message translates to:
  /// **'Not suspended: no connection.'**
  String get permissionSuspendFailed;

  /// S-04 resume failed.
  ///
  /// In en, this message translates to:
  /// **'Not resumed: no connection.'**
  String get permissionResumeFailed;

  /// S-04 cancel failed.
  ///
  /// In en, this message translates to:
  /// **'Not cancelled: no connection.'**
  String get permissionCancelFailed;

  /// S-04: the status changed in the meantime (FD-02.10).
  ///
  /// In en, this message translates to:
  /// **'This action is no longer possible. The permission was refreshed.'**
  String get permissionInvalidTransition;

  /// S-03: recurring daily window crosses midnight (AC-02.3)
  ///
  /// In en, this message translates to:
  /// **'The window must start and end on the same day. Overnight windows are not supported yet.'**
  String get errWindowCrossesMidnight;

  /// S-03: recurring range already over (AC-02.7)
  ///
  /// In en, this message translates to:
  /// **'The last window has already ended.'**
  String get errRangeEnded;

  /// S-03: no selected weekday in the range (AC-02.7)
  ///
  /// In en, this message translates to:
  /// **'None of the chosen days falls between these dates.'**
  String get errNoWindowInRange;

  /// S-03: no weekday chosen (AC-02.3)
  ///
  /// In en, this message translates to:
  /// **'Choose at least one day.'**
  String get errDaysRequired;

  /// S-03: start time 24:00 (AC-02.12)
  ///
  /// In en, this message translates to:
  /// **'Choose a start time before 24:00.'**
  String get errStartTimeInvalid;

  /// S-03: daily window ends at 24:00
  ///
  /// In en, this message translates to:
  /// **'Until the end of the day (24:00)'**
  String get fieldEndOfDay;

  /// S-03 and S-04: per-permission entry notification (FR-29)
  ///
  /// In en, this message translates to:
  /// **'Notify me when the guest enters'**
  String get fieldNotifyOnEntry;

  /// S-04: the notification switch failed
  ///
  /// In en, this message translates to:
  /// **'Not changed: no connection.'**
  String get permissionNotifyFailed;

  /// S-04: the server refused a change and the permission could not be read again
  ///
  /// In en, this message translates to:
  /// **'Not changed: the permission has changed in the meantime.'**
  String get permissionChangeRefused;

  /// S-04: label of the recurring schedule
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get permissionFieldSchedule;

  /// Recurring schedule: weekdays and daily hours
  ///
  /// In en, this message translates to:
  /// **'{days} · {start}–{end}'**
  String permissionSchedule(String days, String start, String end);

  /// Recurring date range
  ///
  /// In en, this message translates to:
  /// **'{first} – {last}'**
  String permissionDateRange(String first, String last);

  /// P-F06 editor: convert a complete draft (P-F02 §8.3)
  ///
  /// In en, this message translates to:
  /// **'Create permission'**
  String get draftCreatePermission;

  /// S-03: the draft to convert is missing or not the user's
  ///
  /// In en, this message translates to:
  /// **'This draft no longer exists.'**
  String get draftNoLongerExists;

  /// S-03: converting a draft a second time (AC-01.17)
  ///
  /// In en, this message translates to:
  /// **'This draft was already turned into a permission.'**
  String get draftAlreadyConverted;

  /// S-03: the draft delete failed after converting
  ///
  /// In en, this message translates to:
  /// **'Permission created; the draft could not be removed.'**
  String get draftNotRemoved;

  /// S-05 title and the S-04 button that opens it (P-F03).
  ///
  /// In en, this message translates to:
  /// **'Share invitation'**
  String get shareInvitationTitle;

  /// S-05: the line above the message preview.
  ///
  /// In en, this message translates to:
  /// **'Send the invitation to {guest}.'**
  String shareInvitationIntro(String guest);

  /// S-05: label of the message preview.
  ///
  /// In en, this message translates to:
  /// **'Message to send'**
  String get shareMessagePreviewLabel;

  /// Share message, line 1 (FR-16). Guest-facing; no resident details.
  ///
  /// In en, this message translates to:
  /// **'Hi {guest}, you have a Porta invitation.'**
  String shareMessageGreeting(String guest);

  /// Share message: the gate name.
  ///
  /// In en, this message translates to:
  /// **'Gate: {gate}'**
  String shareMessageGate(String gate);

  /// Share message: when the permission is valid.
  ///
  /// In en, this message translates to:
  /// **'Valid: {validity}'**
  String shareMessageValidity(String validity);

  /// Share message: openings left.
  ///
  /// In en, this message translates to:
  /// **'Openings: {count}'**
  String shareMessageOpenings(int count);

  /// Share message: the invitation link.
  ///
  /// In en, this message translates to:
  /// **'Open your invitation: {link}'**
  String shareMessageLink(String link);

  /// S-05: opens the native share sheet (AC-05.1).
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareButton;

  /// S-05: copies the exact link (AC-05.1).
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLinkButton;

  /// S-05: shows the QR code full screen (FR-18).
  ///
  /// In en, this message translates to:
  /// **'Show QR'**
  String get showQrButton;

  /// S-05: closes the screen; after a save it opens S-04.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get shareDone;

  /// S-05: shown as text after a successful copy (AC-05.1).
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get shareLinkCopied;

  /// S-05: the clipboard write failed (AC-05.12).
  ///
  /// In en, this message translates to:
  /// **'The link was not copied. Try again.'**
  String get shareCopyFailed;

  /// S-05: the native share sheet is unavailable (AC-05.10).
  ///
  /// In en, this message translates to:
  /// **'Sharing isn\'t available here. Use Copy link instead.'**
  String get shareUnavailable;

  /// S-05: re-reading the permission before an action failed.
  ///
  /// In en, this message translates to:
  /// **'The permission could not be checked, so nothing was shared. Try again.'**
  String get shareCheckFailed;

  /// S-05: the link is loading.
  ///
  /// In en, this message translates to:
  /// **'Preparing the link…'**
  String get shareLinkPreparing;

  /// S-05: linkFor failed; Retry is shown (AC-05.9).
  ///
  /// In en, this message translates to:
  /// **'The link could not be prepared. Check your connection and try again.'**
  String get shareLinkFailed;

  /// S-05: not the caller's permission, or unknown (FR-15).
  ///
  /// In en, this message translates to:
  /// **'This invitation isn\'t available.'**
  String get shareNotAvailable;

  /// S-05: the permission was cancelled; nothing is shared (AC-05.13).
  ///
  /// In en, this message translates to:
  /// **'This permission was cancelled, so its invitation can\'t be shared.'**
  String get shareCancelled;

  /// S-05: suspended, expired or exhausted permission.
  ///
  /// In en, this message translates to:
  /// **'This permission can\'t be shared in its current status.'**
  String get shareNotShareable;

  /// S-05: demo builds only; the link uses a placeholder host.
  ///
  /// In en, this message translates to:
  /// **'Demo Mode: the guest page is not online yet, so this link doesn\'t open a page.'**
  String get shareDemoNote;

  /// Full-screen QR page title (FR-18).
  ///
  /// In en, this message translates to:
  /// **'Invitation QR code'**
  String get qrTitle;

  /// Full-screen QR page: hint under the code.
  ///
  /// In en, this message translates to:
  /// **'Scanning this code opens the invitation of {guest}.'**
  String qrHint(String guest);

  /// Full-screen QR page: close button tooltip.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get qrClose;

  /// Screen-reader label of the QR image (NFR-15).
  ///
  /// In en, this message translates to:
  /// **'QR code of the invitation link'**
  String get qrSemanticLabel;

  /// S-06 empty state (AC-06.3).
  ///
  /// In en, this message translates to:
  /// **'No entries yet. Activity appears here after your guests use their invitations.'**
  String get activityEmpty;

  /// S-06: filters match nothing (AC-06.15).
  ///
  /// In en, this message translates to:
  /// **'No activity matches these filters.'**
  String get activityNoResults;

  /// S-06: removes both filters (AC-06.15).
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get activityClearFilters;

  /// S-06: loading failed; Retry is shown (AC-06.14).
  ///
  /// In en, this message translates to:
  /// **'Activity could not be loaded.'**
  String get activityLoadFailed;

  /// S-06 permission filter: no filter.
  ///
  /// In en, this message translates to:
  /// **'All permissions'**
  String get activityAllPermissions;

  /// S-06 result filter: granted and denied.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get activityFilterAll;

  /// S-06 result filter: granted only.
  ///
  /// In en, this message translates to:
  /// **'Granted'**
  String get activityFilterGranted;

  /// S-06 result filter: denied only.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get activityFilterDenied;

  /// S-06 row: the gate opened (AC-06.1).
  ///
  /// In en, this message translates to:
  /// **'Granted'**
  String get activityGranted;

  /// S-06 row: the gate did not open, with the reason (AC-06.5).
  ///
  /// In en, this message translates to:
  /// **'Denied: {reason}'**
  String activityDenied(String reason);

  /// S-06 row: attempts in a rate-limit summary (AC-06.8).
  ///
  /// In en, this message translates to:
  /// **'{count} attempts'**
  String activityAttempts(int count);

  /// S-06 row: an event without a guest name.
  ///
  /// In en, this message translates to:
  /// **'Unknown guest'**
  String get activityUnknownGuest;

  /// S-06 permission filter: the selected permission when its name is not available.
  ///
  /// In en, this message translates to:
  /// **'This permission'**
  String get activityThisPermission;

  /// S-04: heading of the newest entries of this permission (FR-27).
  ///
  /// In en, this message translates to:
  /// **'Recent activity'**
  String get recentActivityTitle;

  /// S-04: the server has no entries for this permission (AC-06.37).
  ///
  /// In en, this message translates to:
  /// **'No activity yet for this permission.'**
  String get recentActivityEmpty;

  /// S-04 without a connection: nothing saved for this permission; must not claim that nobody entered (AC-06.38).
  ///
  /// In en, this message translates to:
  /// **'No activity of this permission is saved on this phone.'**
  String get recentActivityNoneSaved;

  /// S-04: opens S-06 filtered to this permission (AC-06.36).
  ///
  /// In en, this message translates to:
  /// **'View all activity'**
  String get recentActivityAll;

  /// Denial reason NOT_STARTED (P-F04 §8.2).
  ///
  /// In en, this message translates to:
  /// **'not started yet'**
  String get activityReasonNotStarted;

  /// Denial reason OUTSIDE_HOURS.
  ///
  /// In en, this message translates to:
  /// **'outside its hours'**
  String get activityReasonOutsideHours;

  /// Denial reason SUSPENDED.
  ///
  /// In en, this message translates to:
  /// **'permission suspended'**
  String get activityReasonSuspended;

  /// Denial reason GATE_INACTIVE.
  ///
  /// In en, this message translates to:
  /// **'gate unavailable'**
  String get activityReasonGateInactive;

  /// Denial reason RATE_LIMITED.
  ///
  /// In en, this message translates to:
  /// **'too many attempts'**
  String get activityReasonRateLimited;

  /// Denial reason CANCELLED.
  ///
  /// In en, this message translates to:
  /// **'permission cancelled'**
  String get activityReasonCancelled;

  /// Denial reason EXPIRED.
  ///
  /// In en, this message translates to:
  /// **'permission ended'**
  String get activityReasonExpired;

  /// Denial reason EXHAUSTED.
  ///
  /// In en, this message translates to:
  /// **'no openings left'**
  String get activityReasonExhausted;

  /// Denial reason INVALID_LINK.
  ///
  /// In en, this message translates to:
  /// **'invalid link'**
  String get activityReasonInvalidLink;

  /// Denial reason GATE_NOT_ALLOWED.
  ///
  /// In en, this message translates to:
  /// **'wrong gate'**
  String get activityReasonGateNotAllowed;

  /// Denial reason DUPLICATE_REQUEST.
  ///
  /// In en, this message translates to:
  /// **'repeated request'**
  String get activityReasonDuplicateRequest;

  /// A denial without a known reason code.
  ///
  /// In en, this message translates to:
  /// **'unknown reason'**
  String get activityReasonUnknown;

  /// S-06, demo builds only: simulates a guest at the gate (P-F04 is not built yet).
  ///
  /// In en, this message translates to:
  /// **'Simulate entry'**
  String get activitySimulate;

  /// Demo dialog: pick the permission.
  ///
  /// In en, this message translates to:
  /// **'Demo: which permission?'**
  String get activitySimulatePickPermission;

  /// Demo dialog: pick what the guest does.
  ///
  /// In en, this message translates to:
  /// **'Demo: what happens?'**
  String get activitySimulatePickKind;

  /// Demo dialog: one gate-open request.
  ///
  /// In en, this message translates to:
  /// **'The guest opens the gate'**
  String get activitySimulateEntry;

  /// Demo dialog: a burst that becomes one rate-limit summary (AC-06.8).
  ///
  /// In en, this message translates to:
  /// **'40 quick attempts (rate limit)'**
  String get activitySimulateBurst;

  /// Demo: there is no permission to simulate with.
  ///
  /// In en, this message translates to:
  /// **'Create a permission first.'**
  String get activitySimulateNoPermissions;

  /// Entry notification text (FR-29, AC-06.2a).
  ///
  /// In en, this message translates to:
  /// **'{guest} entered via {gate}'**
  String entryNotification(String guest, String gate);

  /// Demo builds: the entry notification shown in the app instead of a push.
  ///
  /// In en, this message translates to:
  /// **'Demo notification: {text}'**
  String activityDemoNotification(String text);

  /// S-12: the switch for all entry notifications (FR-29).
  ///
  /// In en, this message translates to:
  /// **'Entry notifications'**
  String get notificationsAllTitle;

  /// S-12: explains the switch (AC-06.11).
  ///
  /// In en, this message translates to:
  /// **'When off, no entry notification is sent for any permission. Activity still records every entry.'**
  String get notificationsAllSubtitle;

  /// S-12: the value of the entry-notification switch is not known (P-F05.4).
  ///
  /// In en, this message translates to:
  /// **'Could not load this setting.'**
  String get notificationsLoadFailed;

  /// S-12: shown instead of the switch to a user without an approved membership (P-F05.4).
  ///
  /// In en, this message translates to:
  /// **'Available after your membership is approved.'**
  String get notificationsNotAllowed;

  /// S-12: saving the switch failed.
  ///
  /// In en, this message translates to:
  /// **'The setting was not saved. Try again.'**
  String get notificationsSaveFailed;

  /// Title of the landing state for a signed-in user with no community yet (P-F01.2 AC-14.40).
  ///
  /// In en, this message translates to:
  /// **'Account created'**
  String get noCommunityTitle;

  /// Landing state for a signed-in user whose membership status is NONE: the account exists and joining a community comes later.
  ///
  /// In en, this message translates to:
  /// **'Welcome, {name}. Your account exists. Joining a community comes later, so there is nothing more to do here yet.'**
  String noCommunityBody(String name);

  /// App-wide banner when the server cannot be reached and no earlier time is known (NFR-14).
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get offlineBanner;

  /// App-wide banner when the server cannot be reached; {time} is the last time it was reached, 24-hour hh:mm (NFR-14).
  ///
  /// In en, this message translates to:
  /// **'Offline: last updated {time}'**
  String offlineBannerSince(String time);

  /// Link on S-01 that opens the password-recovery email form.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPasswordLink;

  /// Title of the S-01 recovery email form.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get recoveryRequestTitle;

  /// Text above the email field of the recovery form.
  ///
  /// In en, this message translates to:
  /// **'Enter your email address. If an account exists, we send a link to choose a new password.'**
  String get recoveryRequestIntro;

  /// Button that requests the reset email.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get recoverySendLink;

  /// Neutral confirmation after a reset request; it is the same for every address (AC-14.35).
  ///
  /// In en, this message translates to:
  /// **'If an account exists for {email}, a reset link is on its way. Open it on this device.'**
  String recoverySentMessage(String email);

  /// Button on the confirmation that returns to the email form.
  ///
  /// In en, this message translates to:
  /// **'Use another address'**
  String get recoveryUseAnotherAddress;

  /// Button that returns to the sign-in form.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get recoveryBackToSignIn;

  /// Title of the new-password form reached from the email link.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password'**
  String get recoveryNewPasswordTitle;

  /// Label of the new-password field.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get recoveryNewPasswordLabel;

  /// Button that saves the new password.
  ///
  /// In en, this message translates to:
  /// **'Save password'**
  String get recoverySavePassword;

  /// Shown on S-01 after the new password was saved (AC-14.36).
  ///
  /// In en, this message translates to:
  /// **'Your password was changed. Sign in with the new password.'**
  String get recoveryPasswordChanged;

  /// Title of the link-error state (AC-14.37).
  ///
  /// In en, this message translates to:
  /// **'This link cannot be used'**
  String get recoveryLinkErrorTitle;

  /// Body of the link-error state (AC-14.37).
  ///
  /// In en, this message translates to:
  /// **'The link may have expired, been used already, or been opened on another device. No password was changed.'**
  String get recoveryLinkErrorMessage;

  /// Button of the link-error state that opens the email form.
  ///
  /// In en, this message translates to:
  /// **'Request a new link'**
  String get recoveryRequestNewLink;

  /// Shown when the server limits password-recovery requests (AC-14.38); never the server's own text.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please try again later.'**
  String get errorRateLimited;

  /// S-01: title for a user with no community (P-F01.3).
  ///
  /// In en, this message translates to:
  /// **'Join your community'**
  String get membershipJoinTitle;

  /// S-01: label of the join code field.
  ///
  /// In en, this message translates to:
  /// **'Community code'**
  String get membershipCodeLabel;

  /// S-01: button that sends the join code.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get membershipJoin;

  /// S-01: the code field is empty.
  ///
  /// In en, this message translates to:
  /// **'Enter the code'**
  String get membershipCodeEmpty;

  /// S-01: no community has the code.
  ///
  /// In en, this message translates to:
  /// **'Community code not found'**
  String get membershipCodeNotFound;

  /// S-01: joining is blocked for a while; no limit or time is disclosed.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again later.'**
  String get membershipTooManyAttempts;

  /// S-01 and S-08: the server could not be asked.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the server'**
  String get membershipUnreachable;

  /// S-01 and S-08: the server refused the action.
  ///
  /// In en, this message translates to:
  /// **'You can\'t do this right now.'**
  String get membershipRefused;

  /// S-01: the join request is pending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get membershipPendingTitle;

  /// S-01: reads the membership status again.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get membershipCheckAgain;

  /// S-01: withdraws the pending join request.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get membershipCancelRequest;

  /// S-01: confirmation before cancelling.
  ///
  /// In en, this message translates to:
  /// **'Cancel your request to join?'**
  String get membershipCancelQuestion;

  /// S-01: closes the confirmation without cancelling.
  ///
  /// In en, this message translates to:
  /// **'Keep request'**
  String get membershipKeepRequest;

  /// S-01: the join request was rejected.
  ///
  /// In en, this message translates to:
  /// **'Your request to join was not approved'**
  String get membershipRejectedTitle;

  /// S-01: heading of the Join form after a rejection.
  ///
  /// In en, this message translates to:
  /// **'Enter another code'**
  String get membershipEnterAnotherCode;

  /// S-01: the user was removed from the community.
  ///
  /// In en, this message translates to:
  /// **'Membership removed'**
  String get membershipRemovedTitle;

  /// S-01: what a removed user can do.
  ///
  /// In en, this message translates to:
  /// **'Ask your community administrator.'**
  String get membershipRemovedBody;

  /// S-08: screen-reader label of the progress indicator.
  ///
  /// In en, this message translates to:
  /// **'Loading requests'**
  String get adminLoading;

  /// S-08: the list is empty.
  ///
  /// In en, this message translates to:
  /// **'No pending requests'**
  String get adminNoRequests;

  /// S-08: when the request was made (community time).
  ///
  /// In en, this message translates to:
  /// **'Requested {date}'**
  String adminRequestedAt(String date);

  /// S-08: approves a request.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get adminApprove;

  /// S-08: rejects a request.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get adminReject;

  /// S-08: screen-reader label of Approve.
  ///
  /// In en, this message translates to:
  /// **'Approve {name}'**
  String adminApproveFor(String name);

  /// S-08: screen-reader label of Reject.
  ///
  /// In en, this message translates to:
  /// **'Reject {name}'**
  String adminRejectFor(String name);

  /// S-08: confirmation before approving.
  ///
  /// In en, this message translates to:
  /// **'Approve {name} as a resident of {community}?'**
  String adminApproveQuestion(String name, String community);

  /// S-08: the same question when the community name cannot be read.
  ///
  /// In en, this message translates to:
  /// **'Approve {name} as a resident?'**
  String adminApproveQuestionNoName(String name);

  /// S-08: confirmation before rejecting.
  ///
  /// In en, this message translates to:
  /// **'Reject {name}\'s request?'**
  String adminRejectQuestion(String name);

  /// S-08: somebody else decided or cancelled it first.
  ///
  /// In en, this message translates to:
  /// **'This request was already handled.'**
  String get adminAlreadyHandled;

  /// No description provided for @membershipTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get membershipTryAgain;

  /// Title of the short explanation before Android asks for the notification permission (P-F05.3).
  ///
  /// In en, this message translates to:
  /// **'Know when your guests arrive?'**
  String get entryPushTitle;

  /// Body of the explanation before the notification permission.
  ///
  /// In en, this message translates to:
  /// **'Porta can tell you when a guest enters. You can turn this off at any time in the settings.'**
  String get entryPushBody;

  /// Button: opens Android's own question.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get entryPushAllow;

  /// Button: no notifications; the app does not ask again.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get entryPushNotNow;

  /// S-12: the resident did not allow entry notifications on this phone (P-F05.3).
  ///
  /// In en, this message translates to:
  /// **'Entry notifications are off on this phone'**
  String get entryPushPhoneOff;

  /// S-12, button: allow entry notifications on this phone.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get entryPushTurnOn;

  /// S-12: Android does not show Porta's notifications (P-F05.4).
  ///
  /// In en, this message translates to:
  /// **'Notifications are blocked on this phone'**
  String get entryPushPhoneBlocked;

  /// S-12, button: opens the Android settings of Porta's notifications.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get entryPushOpenSettings;

  /// S-11: title of the screen that shows a guest's invitation.
  ///
  /// In en, this message translates to:
  /// **'Invitation'**
  String get guestInvitationTitle;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Hello {name}'**
  String guestGreeting(String name);

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Checking the invitation…'**
  String get guestLoading;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Valid now'**
  String get guestReady;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Your access starts on {start}'**
  String guestNotStarted(String start);

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'You can\'t enter right now. Next: {start}, until {end}'**
  String guestOutsideHours(String start, String end);

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'This invitation isn\'t active right now. Please contact your host.'**
  String get guestNotActive;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'The gate is temporarily unavailable. Try again later.'**
  String get guestGateUnavailable;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'This invitation was cancelled by your host. Please contact them.'**
  String get guestCancelled;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'This invitation has ended. Contact your host if you need a new one.'**
  String get guestExpired;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'No openings left. Contact your host.'**
  String get guestExhausted;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'This invitation link isn\'t valid. Ask your host for a new one.'**
  String get guestInvalidLink;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t check this invitation. Check your connection and try again.'**
  String get guestStatusUnavailable;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get guestCheckAgain;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get guestTryAgain;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Community'**
  String get guestLabelCommunity;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Gate'**
  String get guestLabelGate;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get guestLabelFrom;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Until'**
  String get guestLabelUntil;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get guestLabelTimeZone;

  /// S-11: the same text as on the browser page W-01 (web/guest/texts.js).
  ///
  /// In en, this message translates to:
  /// **'Openings left'**
  String get guestLabelOpenings;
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
