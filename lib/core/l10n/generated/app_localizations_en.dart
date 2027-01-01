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
  String get describeInWords => 'Describe in words';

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
  String get describeIntro =>
      'Write who the guest is, when they may enter and how many times. For example: “Grant Dana access tomorrow from 16:00 to 18:00, 2 times”.';

  @override
  String get describeFieldLabel => 'Describe the permission';

  @override
  String get describeOfflineNotice =>
      'Drafts are made by a basic offline parser that reads simple Hebrew and English sentences. It is not AI, and your text never leaves this device.';

  @override
  String get describeAiNotice =>
      'Drafts are made by AI (Gemini) when it is available, and by a basic offline parser when it is not. Check every field before you save.';

  @override
  String get aiNoticeTitle => 'Before AI drafts your sentence';

  @override
  String get aiNoticeSent =>
      'When you tap “Create draft”, your sentence is sent to Google’s Gemini through Porta’s server. The server also adds the names of your community’s active gates. E-mail addresses and phone-like numbers are removed first.';

  @override
  String get aiNoticeFreeTier =>
      'On Gemini’s free tier, Google may use what is sent to improve its products, and human reviewers may read it.';

  @override
  String get aiNoticePersonalData =>
      'Please don’t enter phone numbers, addresses or other personal data. Use a role or a first name for the guest.';

  @override
  String get aiNoticeAccept => 'Accept';

  @override
  String get aiNoticeUseBasic => 'Use basic draft';

  @override
  String get describePrivacyHint =>
      'Please don\'t type phone numbers, addresses or other personal data.';

  @override
  String get createDraft => 'Create draft';

  @override
  String get startBlankDraft => 'Start a blank draft';

  @override
  String get preparingDraft => 'Preparing your draft…';

  @override
  String get describeNotUnderstood =>
      'Couldn\'t understand the text. Please fill in the form.';

  @override
  String get describeUnavailable =>
      'Drafting isn\'t available right now. Please fill in the form; your text is kept.';

  @override
  String get describeTooLong => 'The text is longer than 300 characters.';

  @override
  String get draftsTitle => 'My drafts';

  @override
  String get draftsEmptyTitle => 'No drafts yet';

  @override
  String get draftsEmptyBody =>
      'Describe a permission in words, or start a blank draft. Drafts are saved on this device only.';

  @override
  String get draftsUnreadable => 'Some drafts couldn\'t be read.';

  @override
  String get draftsLoadFailed => 'Drafts couldn\'t be loaded.';

  @override
  String get draftsSeeAll => 'See all drafts';

  @override
  String get draftUntitled => 'Untitled draft';

  @override
  String draftIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Incomplete: $count fields to choose',
      one: 'Incomplete: 1 field to choose',
    );
    return '$_temp0';
  }

  @override
  String get draftComplete => 'Ready: nothing left to choose';

  @override
  String get draftSourceLocal => 'Basic offline parser';

  @override
  String get draftSourceManual => 'Manual';

  @override
  String get draftSourceGemini => 'AI (Gemini)';

  @override
  String get draftDeleteTitle => 'Delete this draft?';

  @override
  String get draftDeleteBody => 'This can\'t be undone.';

  @override
  String get delete => 'Delete';

  @override
  String get cancel => 'Cancel';

  @override
  String get draftDeleted => 'Draft deleted.';

  @override
  String get draftDiscardTitle => 'Discard this draft?';

  @override
  String get draftDiscardBody => 'Your changes have not been saved.';

  @override
  String get discard => 'Discard';

  @override
  String get keepEditing => 'Keep editing';

  @override
  String get draftEditorTitle => 'Draft';

  @override
  String get saveDraft => 'Save draft';

  @override
  String get draftSaved => 'Draft saved on this device.';

  @override
  String get draftSaveFailed =>
      'The draft couldn\'t be saved. Please try again.';

  @override
  String get draftEditorYourWords => 'Your words';

  @override
  String draftEditorEngine(String engine) {
    return 'Drafted by: $engine';
  }

  @override
  String get draftEditorRemoteBanner =>
      'Drafted by an AI engine. Please check every field.';

  @override
  String get draftEditorOfflineBanner =>
      'Drafted by the basic offline parser. Please check every field.';

  @override
  String get draftEditorFellBackBanner =>
      'AI is unavailable right now. A basic offline draft was used. Please check every field.';

  @override
  String get aiRefusedUserLimit =>
      'You used today\'s AI drafts. Try again tomorrow.';

  @override
  String get aiRefusedGlobalLimit => 'AI drafts are used up for today.';

  @override
  String get aiRefusedSwitchedOff => 'AI drafts are switched off right now.';

  @override
  String get aiUnavailableLabel => 'AI drafts unavailable';

  @override
  String get draftEditorBlankBanner =>
      'Blank draft. Fill in the fields by hand.';

  @override
  String get draftEditorFilledLegend =>
      '✦ means the parser filled this field. Please check it.';

  @override
  String get filledByParser => 'Filled by the parser';

  @override
  String get pleaseChoose => 'Please choose';

  @override
  String get reasonUndetermined => 'Not in your text. Please choose.';

  @override
  String get reasonOutOfRange => 'The value was out of range. Please choose.';

  @override
  String get reasonOpeningsOutOfRange =>
      'Out of range (1–20 one-time, 1–500 recurring)';

  @override
  String get reasonEndNotInFuture =>
      'End must be in the future. Please choose.';

  @override
  String get reasonGateNotMatched => 'Gate not found. Please choose.';

  @override
  String get fieldType => 'Type';

  @override
  String get typeOneTime => 'One-time';

  @override
  String get typeRecurring => 'Recurring';

  @override
  String get fieldGuestName => 'Guest name';

  @override
  String get fieldGate => 'Gate';

  @override
  String get fieldValidFrom => 'Starts';

  @override
  String get fieldValidUntil => 'Ends';

  @override
  String get fieldStartDate => 'First day';

  @override
  String get fieldEndDate => 'Last day';

  @override
  String get fieldDays => 'Days of the week';

  @override
  String get fieldStartTime => 'Every day from';

  @override
  String get fieldEndTime => 'Every day until';

  @override
  String get fieldMaxOpenings => 'Number of openings';

  @override
  String get errGuestTooLong => 'At most 60 characters.';

  @override
  String get errOpeningsNumber => 'Enter a whole number.';

  @override
  String get errOpeningsOneTime => 'Choose 1 to 20 openings.';

  @override
  String get errOpeningsRecurring => 'Choose 1 to 500 openings.';

  @override
  String get errEndAfterStart => 'The end must be after the start.';

  @override
  String get errWindowTooLong => 'At most 7 days between start and end.';

  @override
  String get errEndNotFuture => 'The end must be in the future.';

  @override
  String get errRangeTooLong => 'At most 365 days.';

  @override
  String get errRangeEndBeforeStart =>
      'The last day must not be before the first day.';

  @override
  String get errDailyEndAfterStart =>
      'The end time must be after the start time.';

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
  String get signUpConfirmEmailNotice =>
      'Check your email to confirm your address, then sign in.';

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

  @override
  String get settingsServerChecking => 'Server: checking…';

  @override
  String get settingsServerConnected => 'Server: connected';

  @override
  String settingsServerConnectedCommunity(String community) {
    return 'Server: connected · $community';
  }

  @override
  String get settingsServerNotReachable => 'Server: not reachable';

  @override
  String get permissionsFilterActive => 'Active';

  @override
  String get permissionsFilterSuspended => 'Suspended';

  @override
  String get permissionsFilterEnded => 'Ended';

  @override
  String get permissionsEmptyFilter => 'No permission has this status.';

  @override
  String get permissionsLoadFailed => 'Your permissions could not be loaded.';

  @override
  String permissionsUpdating(String time) {
    return 'Updating. Last updated: $time';
  }

  @override
  String get retry => 'Retry';

  @override
  String get permissionStatusActive => 'Active';

  @override
  String get permissionStatusScheduled => 'Scheduled';

  @override
  String get permissionStatusSuspended => 'Suspended';

  @override
  String get permissionStatusExpired => 'Expired';

  @override
  String get permissionStatusExhausted => 'No openings left';

  @override
  String get permissionStatusCancelled => 'Cancelled';

  @override
  String permissionOpeningsLeft(int remaining, int total) {
    return '$remaining of $total openings left';
  }

  @override
  String permissionWindow(String start, String end) {
    return '$start – $end';
  }

  @override
  String permissionTimeZoneNote(String zone) {
    return 'Times are in the $zone time zone.';
  }

  @override
  String get savePermission => 'Save';

  @override
  String get pickDate => 'Date';

  @override
  String get pickTime => 'Time';

  @override
  String get errGateInactive =>
      'This gate is not available. Choose another one.';

  @override
  String get errWindowTooLong168 =>
      'At most 7 days (168 hours) between start and end.';

  @override
  String get errTimeDoesNotExist =>
      'This time does not exist on that day because the clocks change. Choose another time.';

  @override
  String get errTimeZoneUnavailable =>
      'Time zone not available. The permission cannot be saved.';

  @override
  String get errEndTooFar => 'Choose an end within the next 3 years.';

  @override
  String get permissionRefused =>
      'The server did not accept these details. Check them, and the gate, and save again.';

  @override
  String get permissionFormLoadFailed =>
      'No connection. The gates could not be loaded.';

  @override
  String get permissionRecurringNotYet =>
      'Recurring permissions cannot be saved yet. Your draft is kept.';

  @override
  String get permissionSaveOffline =>
      'No connection. Your permission was not saved.';

  @override
  String get permissionNotAllowed =>
      'Only approved residents can manage permissions.';

  @override
  String get permissionRequestReused =>
      'This request was already used with other details. Please save again.';

  @override
  String get permissionDetailsTitle => 'Permission';

  @override
  String get permissionNotFound => 'This permission no longer exists.';

  @override
  String get permissionFieldStatus => 'Status';

  @override
  String get permissionFieldValidity => 'Valid';

  @override
  String get permissionFieldOpenings => 'Openings';

  @override
  String get permissionFieldNextWindow => 'Next window';

  @override
  String get permissionSuspend => 'Suspend';

  @override
  String get permissionResume => 'Resume';

  @override
  String get permissionCancel => 'Cancel permission';

  @override
  String get permissionCancelTitle => 'Cancel this permission?';

  @override
  String get permissionCancelBody =>
      'Cancelling is permanent. To change details or replace a shared link, cancel and create a new permission.';

  @override
  String get permissionKeep => 'Keep';

  @override
  String get permissionSuspendFailed => 'Not suspended: no connection.';

  @override
  String get permissionResumeFailed => 'Not resumed: no connection.';

  @override
  String get permissionCancelFailed => 'Not cancelled: no connection.';

  @override
  String get permissionInvalidTransition =>
      'This action is no longer possible. The permission was refreshed.';

  @override
  String get errWindowCrossesMidnight =>
      'The window must start and end on the same day. Overnight windows are not supported yet.';

  @override
  String get errRangeEnded => 'The last window has already ended.';

  @override
  String get errNoWindowInRange =>
      'None of the chosen days falls between these dates.';

  @override
  String get errDaysRequired => 'Choose at least one day.';

  @override
  String get errStartTimeInvalid => 'Choose a start time before 24:00.';

  @override
  String get fieldEndOfDay => 'Until the end of the day (24:00)';

  @override
  String get fieldNotifyOnEntry => 'Notify me when the guest enters';

  @override
  String get permissionNotifyFailed => 'Not changed: no connection.';

  @override
  String get permissionChangeRefused =>
      'Not changed: the permission has changed in the meantime.';

  @override
  String get permissionFieldSchedule => 'Schedule';

  @override
  String permissionSchedule(String days, String start, String end) {
    return '$days · $start–$end';
  }

  @override
  String permissionDateRange(String first, String last) {
    return '$first – $last';
  }

  @override
  String get draftCreatePermission => 'Create permission';

  @override
  String get draftNoLongerExists => 'This draft no longer exists.';

  @override
  String get draftAlreadyConverted =>
      'This draft was already turned into a permission.';

  @override
  String get draftNotRemoved =>
      'Permission created; the draft could not be removed.';

  @override
  String get shareInvitationTitle => 'Share invitation';

  @override
  String shareInvitationIntro(String guest) {
    return 'Send the invitation to $guest.';
  }

  @override
  String get shareMessagePreviewLabel => 'Message to send';

  @override
  String shareMessageGreeting(String guest) {
    return 'Hi $guest, you have a Porta invitation.';
  }

  @override
  String shareMessageGate(String gate) {
    return 'Gate: $gate';
  }

  @override
  String shareMessageValidity(String validity) {
    return 'Valid: $validity';
  }

  @override
  String shareMessageOpenings(int count) {
    return 'Openings: $count';
  }

  @override
  String shareMessageLink(String link) {
    return 'Open your invitation: $link';
  }

  @override
  String get shareButton => 'Share';

  @override
  String get copyLinkButton => 'Copy link';

  @override
  String get showQrButton => 'Show QR';

  @override
  String get shareDone => 'Done';

  @override
  String get shareLinkCopied => 'Link copied';

  @override
  String get shareCopyFailed => 'The link was not copied. Try again.';

  @override
  String get shareUnavailable =>
      'Sharing isn\'t available here. Use Copy link instead.';

  @override
  String get shareCheckFailed =>
      'The permission could not be checked, so nothing was shared. Try again.';

  @override
  String get shareLinkPreparing => 'Preparing the link…';

  @override
  String get shareLinkFailed =>
      'The link could not be prepared. Check your connection and try again.';

  @override
  String get shareNotAvailable => 'This invitation isn\'t available.';

  @override
  String get shareCancelled =>
      'This permission was cancelled, so its invitation can\'t be shared.';

  @override
  String get shareNotShareable =>
      'This permission can\'t be shared in its current status.';

  @override
  String get shareDemoNote =>
      'Demo Mode: the guest page is not online yet, so this link doesn\'t open a page.';

  @override
  String get qrTitle => 'Invitation QR code';

  @override
  String qrHint(String guest) {
    return 'Scanning this code opens the invitation of $guest.';
  }

  @override
  String get qrClose => 'Close';

  @override
  String get qrSemanticLabel => 'QR code of the invitation link';

  @override
  String get activityEmpty =>
      'No entries yet. Activity appears here after your guests use their invitations.';

  @override
  String get activityNoResults => 'No activity matches these filters.';

  @override
  String get activityClearFilters => 'Clear filters';

  @override
  String get activityLoadFailed => 'Activity could not be loaded.';

  @override
  String get activityAllPermissions => 'All permissions';

  @override
  String get activityFilterAll => 'All';

  @override
  String get activityFilterGranted => 'Granted';

  @override
  String get activityFilterDenied => 'Denied';

  @override
  String get activityGranted => 'Granted';

  @override
  String activityDenied(String reason) {
    return 'Denied: $reason';
  }

  @override
  String activityAttempts(int count) {
    return '$count attempts';
  }

  @override
  String get activityUnknownGuest => 'Unknown guest';

  @override
  String get activityThisPermission => 'This permission';

  @override
  String get recentActivityTitle => 'Recent activity';

  @override
  String get recentActivityEmpty => 'No activity yet for this permission.';

  @override
  String get recentActivityNoneSaved =>
      'No activity of this permission is saved on this phone.';

  @override
  String get recentActivityAll => 'View all activity';

  @override
  String get activityReasonNotStarted => 'not started yet';

  @override
  String get activityReasonOutsideHours => 'outside its hours';

  @override
  String get activityReasonSuspended => 'permission suspended';

  @override
  String get activityReasonGateInactive => 'gate unavailable';

  @override
  String get activityReasonRateLimited => 'too many attempts';

  @override
  String get activityReasonCancelled => 'permission cancelled';

  @override
  String get activityReasonExpired => 'permission ended';

  @override
  String get activityReasonExhausted => 'no openings left';

  @override
  String get activityReasonInvalidLink => 'invalid link';

  @override
  String get activityReasonGateNotAllowed => 'wrong gate';

  @override
  String get activityReasonDuplicateRequest => 'repeated request';

  @override
  String get activityReasonUnknown => 'unknown reason';

  @override
  String get activitySimulate => 'Simulate entry';

  @override
  String get activitySimulatePickPermission => 'Demo: which permission?';

  @override
  String get activitySimulatePickKind => 'Demo: what happens?';

  @override
  String get activitySimulateEntry => 'The guest opens the gate';

  @override
  String get activitySimulateBurst => '40 quick attempts (rate limit)';

  @override
  String get activitySimulateNoPermissions => 'Create a permission first.';

  @override
  String entryNotification(String guest, String gate) {
    return '$guest entered via $gate';
  }

  @override
  String activityDemoNotification(String text) {
    return 'Demo notification: $text';
  }

  @override
  String get notificationsAllTitle => 'Entry notifications';

  @override
  String get notificationsAllSubtitle =>
      'When off, no entry notification is sent for any permission. Activity still records every entry.';

  @override
  String get notificationsLoadFailed => 'Could not load this setting.';

  @override
  String get notificationsNotAllowed =>
      'Available after your membership is approved.';

  @override
  String get notificationsSaveFailed => 'The setting was not saved. Try again.';

  @override
  String get noCommunityTitle => 'Account created';

  @override
  String noCommunityBody(String name) {
    return 'Welcome, $name. Your account exists. Joining a community comes later, so there is nothing more to do here yet.';
  }

  @override
  String get offlineBanner => 'Offline';

  @override
  String offlineBannerSince(String time) {
    return 'Offline: last updated $time';
  }

  @override
  String get forgotPasswordLink => 'Forgot password?';

  @override
  String get recoveryRequestTitle => 'Reset password';

  @override
  String get recoveryRequestIntro =>
      'Enter your email address. If an account exists, we send a link to choose a new password.';

  @override
  String get recoverySendLink => 'Send reset link';

  @override
  String recoverySentMessage(String email) {
    return 'If an account exists for $email, a reset link is on its way. Open it on this device.';
  }

  @override
  String get recoveryUseAnotherAddress => 'Use another address';

  @override
  String get recoveryBackToSignIn => 'Back to sign in';

  @override
  String get recoveryNewPasswordTitle => 'Choose a new password';

  @override
  String get recoveryNewPasswordLabel => 'New password';

  @override
  String get recoverySavePassword => 'Save password';

  @override
  String get recoveryPasswordChanged =>
      'Your password was changed. Sign in with the new password.';

  @override
  String get recoveryLinkErrorTitle => 'This link cannot be used';

  @override
  String get recoveryLinkErrorMessage =>
      'The link may have expired, been used already, or been opened on another device. No password was changed.';

  @override
  String get recoveryRequestNewLink => 'Request a new link';

  @override
  String get errorRateLimited => 'Too many attempts. Please try again later.';

  @override
  String get membershipJoinTitle => 'Join your community';

  @override
  String get membershipCodeLabel => 'Community code';

  @override
  String get membershipJoin => 'Join';

  @override
  String get membershipCodeEmpty => 'Enter the code';

  @override
  String get membershipCodeNotFound => 'Community code not found';

  @override
  String get membershipTooManyAttempts => 'Too many attempts. Try again later.';

  @override
  String get membershipUnreachable => 'Can\'t reach the server';

  @override
  String get membershipRefused => 'You can\'t do this right now.';

  @override
  String get membershipPendingTitle => 'Waiting for approval';

  @override
  String get membershipCheckAgain => 'Check again';

  @override
  String get membershipCancelRequest => 'Cancel request';

  @override
  String get membershipCancelQuestion => 'Cancel your request to join?';

  @override
  String get membershipKeepRequest => 'Keep request';

  @override
  String get membershipRejectedTitle => 'Your request to join was not approved';

  @override
  String get membershipEnterAnotherCode => 'Enter another code';

  @override
  String get membershipRemovedTitle => 'Membership removed';

  @override
  String get membershipRemovedBody => 'Ask your community administrator.';

  @override
  String get adminLoading => 'Loading requests';

  @override
  String get adminNoRequests => 'No pending requests';

  @override
  String adminRequestedAt(String date) {
    return 'Requested $date';
  }

  @override
  String get adminApprove => 'Approve';

  @override
  String get adminReject => 'Reject';

  @override
  String adminApproveFor(String name) {
    return 'Approve $name';
  }

  @override
  String adminRejectFor(String name) {
    return 'Reject $name';
  }

  @override
  String adminApproveQuestion(String name, String community) {
    return 'Approve $name as a resident of $community?';
  }

  @override
  String adminApproveQuestionNoName(String name) {
    return 'Approve $name as a resident?';
  }

  @override
  String adminRejectQuestion(String name) {
    return 'Reject $name\'s request?';
  }

  @override
  String get adminAlreadyHandled => 'This request was already handled.';

  @override
  String get membershipTryAgain => 'Try again';

  @override
  String get entryPushTitle => 'Know when your guests arrive?';

  @override
  String get entryPushBody =>
      'Porta can tell you when a guest enters. You can turn this off at any time in the settings.';

  @override
  String get entryPushAllow => 'Allow';

  @override
  String get entryPushNotNow => 'Not now';

  @override
  String get entryPushPhoneOff => 'Entry notifications are off on this phone';

  @override
  String get entryPushTurnOn => 'Turn on';

  @override
  String get entryPushPhoneBlocked => 'Notifications are blocked on this phone';

  @override
  String get entryPushOpenSettings => 'Open settings';

  @override
  String get guestInvitationTitle => 'Invitation';

  @override
  String guestGreeting(String name) {
    return 'Hello $name';
  }

  @override
  String get guestLoading => 'Checking the invitation…';

  @override
  String get guestReady => 'Valid now';

  @override
  String guestNotStarted(String start) {
    return 'Your access starts on $start';
  }

  @override
  String guestOutsideHours(String start, String end) {
    return 'You can\'t enter right now. Next: $start, until $end';
  }

  @override
  String get guestNotActive =>
      'This invitation isn\'t active right now. Please contact your host.';

  @override
  String get guestGateUnavailable =>
      'The gate is temporarily unavailable. Try again later.';

  @override
  String get guestCancelled =>
      'This invitation was cancelled by your host. Please contact them.';

  @override
  String get guestExpired =>
      'This invitation has ended. Contact your host if you need a new one.';

  @override
  String get guestExhausted => 'No openings left. Contact your host.';

  @override
  String get guestInvalidLink =>
      'This invitation link isn\'t valid. Ask your host for a new one.';

  @override
  String get guestStatusUnavailable =>
      'We couldn\'t check this invitation. Check your connection and try again.';

  @override
  String get guestCheckAgain => 'Check again';

  @override
  String get guestTryAgain => 'Try again';

  @override
  String get guestLabelCommunity => 'Community';

  @override
  String get guestLabelGate => 'Gate';

  @override
  String get guestLabelFrom => 'From';

  @override
  String get guestLabelUntil => 'Until';

  @override
  String get guestLabelTimeZone => 'Time zone';

  @override
  String get guestLabelOpenings => 'Openings left';
}
