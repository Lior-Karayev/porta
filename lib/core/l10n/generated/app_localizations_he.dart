// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hebrew (`he`).
class AppLocalizationsHe extends AppLocalizations {
  AppLocalizationsHe([String locale = 'he']) : super(locale);

  @override
  String get appTitle => 'Porta';

  @override
  String get signInTitle => 'התחברות';

  @override
  String get signInPlaceholderBody =>
      'התחברות, הרשמה והצטרפות לקהילה יגיעו בקרוב.';

  @override
  String get signInDebugBypass => 'המשך בלי להתחבר (מצב פיתוח בלבד)';

  @override
  String get homeTitle => 'ההרשאות שלי';

  @override
  String get signOut => 'התנתקות';

  @override
  String get homeEmptyTitle => 'עדיין אין הרשאות';

  @override
  String get homeEmptyBody =>
      'צרו הרשאה כדי לאפשר לאורח לפתוח את השער בזמנים שתבחרו. מלאו טופס, או תארו אותה במילים שלכם.';

  @override
  String get newPermission => 'הרשאה חדשה';

  @override
  String get newPermissionFillForm => 'מילוי טופס';

  @override
  String get describeInWords => 'תיאור במילים';

  @override
  String get navHome => 'בית';

  @override
  String get navActivity => 'פעילות';

  @override
  String get navSettings => 'הגדרות';

  @override
  String get createPermissionTitle => 'הרשאה חדשה';

  @override
  String get describeTitle => 'תיאור במילים';

  @override
  String get activityTitle => 'פעילות';

  @override
  String get settingsTitle => 'הגדרות';

  @override
  String get comingSoon => 'המסך הזה יגיע במשימה מאוחרת יותר.';

  @override
  String get errorUnexpected => 'משהו השתבש. נסו שוב.';

  @override
  String get describeIntro =>
      'כתבו מי האורח, מתי הוא יכול להיכנס וכמה פעמים. לדוגמה: ״תן לדנה גישה מחר מ-16:00 עד 18:00, פעמיים״.';

  @override
  String get describeFieldLabel => 'תארו את ההרשאה';

  @override
  String get describeOfflineNotice =>
      'הטיוטה נוצרת על ידי מנתח פשוט הפועל במכשיר בלבד, שקורא משפטים פשוטים בעברית ובאנגלית. זו אינה בינה מלאכותית, והטקסט שלכם אינו עוזב את המכשיר.';

  @override
  String get describeAiNotice =>
      'הטיוטה נוצרת על ידי בינה מלאכותית (Gemini) כשהיא זמינה, ועל ידי מנתח פשוט הפועל במכשיר כשאינה זמינה. יש לבדוק כל שדה לפני השמירה.';

  @override
  String get aiNoticeTitle => 'לפני שבינה מלאכותית מנסחת את המשפט';

  @override
  String get aiNoticeSent =>
      'כשתלחצו על ״יצירת טיוטה״, המשפט שלכם נשלח ל-Gemini של Google דרך השרת של Porta. השרת מוסיף גם את שמות השערים הפעילים בקהילה שלכם. כתובות דוא״ל ומספרים הדומים למספרי טלפון מוסרים קודם.';

  @override
  String get aiNoticeFreeTier =>
      'בתוכנית החינמית של Gemini, Google רשאית להשתמש במה שנשלח כדי לשפר את מוצריה, ובודקים אנושיים עשויים לקרוא אותו.';

  @override
  String get aiNoticePersonalData =>
      'נא לא להקליד מספרי טלפון, כתובות או פרטים אישיים אחרים. עדיף לכתוב תפקיד או שם פרטי בלבד עבור האורח.';

  @override
  String get aiNoticeAccept => 'אישור';

  @override
  String get aiNoticeUseBasic => 'שימוש בטיוטה בסיסית';

  @override
  String get describePrivacyHint =>
      'נא לא להקליד מספרי טלפון, כתובות או פרטים אישיים אחרים.';

  @override
  String get createDraft => 'יצירת טיוטה';

  @override
  String get startBlankDraft => 'התחלת טיוטה ריקה';

  @override
  String get preparingDraft => 'מכינים את הטיוטה…';

  @override
  String get describeNotUnderstood =>
      'לא הצלחנו להבין את הטקסט. נא למלא את הטופס.';

  @override
  String get describeUnavailable =>
      'יצירת טיוטות אינה זמינה כרגע. נא למלא את הטופס; הטקסט שלכם נשמר.';

  @override
  String get describeTooLong => 'הטקסט ארוך מ-300 תווים.';

  @override
  String get draftsTitle => 'הטיוטות שלי';

  @override
  String get draftsEmptyTitle => 'עדיין אין טיוטות';

  @override
  String get draftsEmptyBody =>
      'תארו הרשאה במילים, או התחילו טיוטה ריקה. הטיוטות נשמרות במכשיר הזה בלבד.';

  @override
  String get draftsUnreadable => 'לא ניתן היה לקרוא חלק מהטיוטות.';

  @override
  String get draftsLoadFailed => 'לא ניתן היה לטעון את הטיוטות.';

  @override
  String get draftsSeeAll => 'כל הטיוטות';

  @override
  String get draftUntitled => 'טיוטה ללא שם';

  @override
  String draftIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'לא שלם: $count שדות לבחירה',
      one: 'לא שלם: שדה אחד לבחירה',
    );
    return '$_temp0';
  }

  @override
  String get draftComplete => 'מוכן: אין מה לבחור';

  @override
  String get draftSourceLocal => 'מנתח בסיסי במכשיר';

  @override
  String get draftSourceManual => 'ידני';

  @override
  String get draftSourceGemini => 'בינה מלאכותית (Gemini)';

  @override
  String get draftDeleteTitle => 'למחוק את הטיוטה?';

  @override
  String get draftDeleteBody => 'אי אפשר לבטל פעולה זו.';

  @override
  String get delete => 'מחיקה';

  @override
  String get cancel => 'ביטול';

  @override
  String get draftDeleted => 'הטיוטה נמחקה.';

  @override
  String get draftDiscardTitle => 'לבטל את הטיוטה?';

  @override
  String get draftDiscardBody => 'השינויים שלכם לא נשמרו.';

  @override
  String get discard => 'ביטול הטיוטה';

  @override
  String get keepEditing => 'המשך עריכה';

  @override
  String get draftEditorTitle => 'טיוטה';

  @override
  String get saveDraft => 'שמירת טיוטה';

  @override
  String get draftSaved => 'הטיוטה נשמרה במכשיר.';

  @override
  String get draftSaveFailed => 'לא ניתן היה לשמור את הטיוטה. נא לנסות שוב.';

  @override
  String get draftEditorYourWords => 'הטקסט שלכם';

  @override
  String draftEditorEngine(String engine) {
    return 'נוצר על ידי: $engine';
  }

  @override
  String get draftEditorRemoteBanner =>
      'נוצר על ידי מנוע בינה מלאכותית. נא לבדוק כל שדה.';

  @override
  String get draftEditorOfflineBanner =>
      'נוצר על ידי המנתח הבסיסי במכשיר. נא לבדוק כל שדה.';

  @override
  String get draftEditorFellBackBanner =>
      'הבינה המלאכותית אינה זמינה כרגע. נעשה שימוש בטיוטה בסיסית במכשיר. נא לבדוק כל שדה.';

  @override
  String get aiRefusedUserLimit =>
      'טיוטות הבינה המלאכותית שלכם להיום נוצלו. אפשר לנסות שוב מחר.';

  @override
  String get aiRefusedGlobalLimit => 'טיוטות הבינה המלאכותית להיום נגמרו.';

  @override
  String get aiRefusedSwitchedOff => 'טיוטות הבינה המלאכותית כבויות כרגע.';

  @override
  String get aiUnavailableLabel => 'טיוטות בינה מלאכותית אינן זמינות';

  @override
  String get draftEditorBlankBanner => 'טיוטה ריקה. מלאו את השדות ידנית.';

  @override
  String get draftEditorFilledLegend =>
      '✦ מסמן שדה שהמנתח מילא. נא לבדוק אותו.';

  @override
  String get filledByParser => 'מולא על ידי המנתח';

  @override
  String get pleaseChoose => 'נא לבחור';

  @override
  String get reasonUndetermined => 'לא מופיע בטקסט. נא לבחור.';

  @override
  String get reasonOutOfRange => 'הערך היה מחוץ לטווח. נא לבחור.';

  @override
  String get reasonOpeningsOutOfRange =>
      'מחוץ לטווח (1–20 חד-פעמית, 1–500 חוזרת)';

  @override
  String get reasonEndNotInFuture => 'הסיום חייב להיות בעתיד. נא לבחור.';

  @override
  String get reasonGateNotMatched => 'השער לא נמצא. נא לבחור.';

  @override
  String get fieldType => 'סוג';

  @override
  String get typeOneTime => 'חד-פעמית';

  @override
  String get typeRecurring => 'חוזרת';

  @override
  String get fieldGuestName => 'שם האורח';

  @override
  String get fieldGate => 'שער';

  @override
  String get fieldValidFrom => 'התחלה';

  @override
  String get fieldValidUntil => 'סיום';

  @override
  String get fieldStartDate => 'היום הראשון';

  @override
  String get fieldEndDate => 'היום האחרון';

  @override
  String get fieldDays => 'ימים בשבוע';

  @override
  String get fieldStartTime => 'בכל יום מהשעה';

  @override
  String get fieldEndTime => 'בכל יום עד השעה';

  @override
  String get fieldMaxOpenings => 'מספר פתיחות';

  @override
  String get errGuestTooLong => 'עד 60 תווים.';

  @override
  String get errOpeningsNumber => 'יש להזין מספר שלם.';

  @override
  String get errOpeningsOneTime => 'יש לבחור בין 1 ל-20 פתיחות.';

  @override
  String get errOpeningsRecurring => 'יש לבחור בין 1 ל-500 פתיחות.';

  @override
  String get errEndAfterStart => 'הסיום חייב להיות אחרי ההתחלה.';

  @override
  String get errWindowTooLong => 'עד 7 ימים בין ההתחלה לסיום.';

  @override
  String get errEndNotFuture => 'הסיום חייב להיות בעתיד.';

  @override
  String get errRangeTooLong => 'עד 365 ימים.';

  @override
  String get errRangeEndBeforeStart =>
      'היום האחרון אינו יכול להיות לפני היום הראשון.';

  @override
  String get errDailyEndAfterStart => 'שעת הסיום חייבת להיות אחרי שעת ההתחלה.';

  @override
  String get signInSubtitle => 'התחברו כדי לנהל גישה לאורחים.';

  @override
  String get signInButton => 'התחברות';

  @override
  String get signUpTitle => 'יצירת חשבון';

  @override
  String get signUpButton => 'יצירת חשבון';

  @override
  String get goToSignUp => 'חדשים כאן? צרו חשבון';

  @override
  String get goToSignIn => 'כבר יש לכם חשבון? התחברו';

  @override
  String get signUpConfirmEmailNotice =>
      'בדקו את האימייל כדי לאשר את הכתובת, ואז התחברו.';

  @override
  String get fullNameLabel => 'שם מלא';

  @override
  String get emailLabel => 'אימייל';

  @override
  String get passwordLabel => 'סיסמה';

  @override
  String get passwordHelper => 'לפחות 8 תווים';

  @override
  String get authBusy => 'רגע, אנחנו עובדים על זה…';

  @override
  String get errorFieldRequired => 'שדה חובה.';

  @override
  String get errorEmailInvalid => 'הזינו כתובת אימייל תקינה.';

  @override
  String get errorPasswordTooShort => 'השתמשו ב-8 תווים לפחות.';

  @override
  String get errorNameInvalid => 'הזינו שם מלא (עד 80 תווים).';

  @override
  String get errorInvalidCredentials => 'האימייל או הסיסמה שגויים.';

  @override
  String get errorEmailAlreadyUsed =>
      'לכתובת האימייל הזו כבר יש חשבון. התחברו במקום זאת.';

  @override
  String get errorAuthUnavailable => 'ההתחברות אינה זמינה כרגע. נסו שוב.';

  @override
  String get demoModeLabel => 'מצב הדגמה';

  @override
  String get demoModeSemantics =>
      'מצב הדגמה. זוהי גרסת הדגמה. החשבונות נשמרים במכשיר בלבד ואינם מאובטחים.';

  @override
  String get demoCredentialsHint =>
      'חשבונות הדגמה: resident@porta.local או admin@porta.local, סיסמה porta-demo';

  @override
  String get adminTitle => 'ניהול הקהילה';

  @override
  String settingsSignedInAs(String name) {
    return 'מחוברים בתור $name';
  }

  @override
  String get settingsServerChecking => 'שרת: בודק…';

  @override
  String get settingsServerConnected => 'שרת: מחובר';

  @override
  String settingsServerConnectedCommunity(String community) {
    return 'שרת: מחובר · $community';
  }

  @override
  String get settingsServerNotReachable => 'שרת: לא זמין';

  @override
  String get permissionsFilterActive => 'פעילות';

  @override
  String get permissionsFilterSuspended => 'מושהות';

  @override
  String get permissionsFilterEnded => 'הסתיימו';

  @override
  String get permissionsEmptyFilter => 'אין הרשאות בסטטוס הזה.';

  @override
  String get permissionsLoadFailed => 'לא ניתן לטעון את ההרשאות.';

  @override
  String permissionsUpdating(String time) {
    return 'מתעדכן. עודכן לאחרונה: $time';
  }

  @override
  String get retry => 'נסו שוב';

  @override
  String get permissionStatusActive => 'פעילה';

  @override
  String get permissionStatusScheduled => 'מתוזמנת';

  @override
  String get permissionStatusSuspended => 'מושהית';

  @override
  String get permissionStatusExpired => 'פגה';

  @override
  String get permissionStatusExhausted => 'נגמרו הפתיחות';

  @override
  String get permissionStatusCancelled => 'בוטלה';

  @override
  String permissionOpeningsLeft(int remaining, int total) {
    return 'נותרו $remaining מתוך $total פתיחות';
  }

  @override
  String permissionWindow(String start, String end) {
    return '$start – $end';
  }

  @override
  String permissionTimeZoneNote(String zone) {
    return 'השעות לפי אזור הזמן $zone.';
  }

  @override
  String get savePermission => 'שמירה';

  @override
  String get pickDate => 'תאריך';

  @override
  String get pickTime => 'שעה';

  @override
  String get errGateInactive => 'השער הזה אינו זמין. בחרו שער אחר.';

  @override
  String get errWindowTooLong168 => 'עד 7 ימים (168 שעות) בין ההתחלה לסיום.';

  @override
  String get errTimeDoesNotExist =>
      'השעה הזו לא קיימת ביום הזה בגלל מעבר שעון. בחרו שעה אחרת.';

  @override
  String get errTimeZoneUnavailable =>
      'אזור הזמן אינו זמין. לא ניתן לשמור את ההרשאה.';

  @override
  String get errEndTooFar => 'בחרו מועד סיום בתוך 3 השנים הקרובות.';

  @override
  String get permissionRefused =>
      'השרת לא קיבל את הפרטים. בדקו אותם ואת השער, ושמרו שוב.';

  @override
  String get permissionFormLoadFailed => 'אין חיבור. לא ניתן לטעון את השערים.';

  @override
  String get permissionRecurringNotYet =>
      'עדיין אי אפשר לשמור הרשאות חוזרות. הטיוטה שלכם נשמרה.';

  @override
  String get permissionSaveOffline => 'אין חיבור. ההרשאה לא נשמרה.';

  @override
  String get permissionNotAllowed => 'רק דיירים מאושרים יכולים לנהל הרשאות.';

  @override
  String get permissionRequestReused =>
      'הבקשה הזו כבר נשלחה עם פרטים אחרים. שמרו שוב.';

  @override
  String get permissionDetailsTitle => 'הרשאה';

  @override
  String get permissionNotFound => 'ההרשאה הזו כבר לא קיימת.';

  @override
  String get permissionFieldStatus => 'סטטוס';

  @override
  String get permissionFieldValidity => 'תוקף';

  @override
  String get permissionFieldOpenings => 'פתיחות';

  @override
  String get permissionFieldNextWindow => 'החלון הבא';

  @override
  String get permissionSuspend => 'השהיה';

  @override
  String get permissionResume => 'חידוש';

  @override
  String get permissionCancel => 'ביטול ההרשאה';

  @override
  String get permissionCancelTitle => 'לבטל את ההרשאה?';

  @override
  String get permissionCancelBody =>
      'הביטול הוא סופי. כדי לשנות פרטים או להחליף קישור ששותף, בטלו וצרו הרשאה חדשה.';

  @override
  String get permissionKeep => 'השארה';

  @override
  String get permissionSuspendFailed => 'לא הושהתה: אין חיבור.';

  @override
  String get permissionResumeFailed => 'לא חודשה: אין חיבור.';

  @override
  String get permissionCancelFailed => 'לא בוטלה: אין חיבור.';

  @override
  String get permissionInvalidTransition =>
      'הפעולה הזו כבר לא אפשרית. ההרשאה עודכנה.';

  @override
  String get errWindowCrossesMidnight =>
      'החלון חייב להתחיל ולהסתיים באותו יום. חלון שעובר את חצות עדיין לא נתמך.';

  @override
  String get errRangeEnded => 'החלון האחרון כבר הסתיים.';

  @override
  String get errNoWindowInRange =>
      'אף אחד מהימים שנבחרו לא נופל בין התאריכים האלה.';

  @override
  String get errDaysRequired => 'יש לבחור לפחות יום אחד.';

  @override
  String get errStartTimeInvalid => 'יש לבחור שעת התחלה לפני 24:00.';

  @override
  String get fieldEndOfDay => 'עד סוף היום (24:00)';

  @override
  String get fieldNotifyOnEntry => 'הודע לי כשהאורח נכנס';

  @override
  String get permissionNotifyFailed => 'לא שונה: אין חיבור.';

  @override
  String get permissionChangeRefused => 'לא שונה: ההרשאה השתנתה בינתיים.';

  @override
  String get permissionFieldSchedule => 'לוח זמנים';

  @override
  String permissionSchedule(String days, String start, String end) {
    return '$days · $start–$end';
  }

  @override
  String permissionDateRange(String first, String last) {
    return '$first – $last';
  }

  @override
  String get draftCreatePermission => 'צור הרשאה';

  @override
  String get draftNoLongerExists => 'הטיוטה הזו כבר לא קיימת.';

  @override
  String get draftAlreadyConverted => 'הטיוטה הזו כבר הפכה להרשאה.';

  @override
  String get draftNotRemoved =>
      'ההרשאה נוצרה, אבל לא ניתן היה למחוק את הטיוטה.';

  @override
  String get shareInvitationTitle => 'שיתוף הזמנה';

  @override
  String shareInvitationIntro(String guest) {
    return 'שלחו את ההזמנה אל $guest.';
  }

  @override
  String get shareMessagePreviewLabel => 'ההודעה שתישלח';

  @override
  String shareMessageGreeting(String guest) {
    return 'שלום $guest, יש לך הזמנה דרך Porta.';
  }

  @override
  String shareMessageGate(String gate) {
    return 'שער: $gate';
  }

  @override
  String shareMessageValidity(String validity) {
    return 'בתוקף: $validity';
  }

  @override
  String shareMessageOpenings(int count) {
    return 'מספר פתיחות: $count';
  }

  @override
  String shareMessageLink(String link) {
    return 'לפתיחת ההזמנה: $link';
  }

  @override
  String get shareButton => 'שיתוף';

  @override
  String get copyLinkButton => 'העתקת קישור';

  @override
  String get showQrButton => 'הצגת QR';

  @override
  String get shareDone => 'סיום';

  @override
  String get shareLinkCopied => 'הקישור הועתק';

  @override
  String get shareCopyFailed => 'הקישור לא הועתק. נסו שוב.';

  @override
  String get shareUnavailable =>
      'השיתוף לא זמין כאן. אפשר להשתמש ב״העתקת קישור״.';

  @override
  String get shareCheckFailed =>
      'לא ניתן היה לבדוק את ההרשאה, ולכן שום דבר לא שותף. נסו שוב.';

  @override
  String get shareLinkPreparing => 'מכינים את הקישור…';

  @override
  String get shareLinkFailed =>
      'לא ניתן היה להכין את הקישור. בדקו את החיבור ונסו שוב.';

  @override
  String get shareNotAvailable => 'ההזמנה הזו לא זמינה.';

  @override
  String get shareCancelled => 'ההרשאה בוטלה, ולכן אי אפשר לשתף את ההזמנה שלה.';

  @override
  String get shareNotShareable => 'אי אפשר לשתף את ההרשאה במצב הנוכחי שלה.';

  @override
  String get shareDemoNote =>
      'מצב הדגמה: דף האורח עדיין לא באוויר, ולכן הקישור לא פותח דף.';

  @override
  String get qrTitle => 'קוד QR של ההזמנה';

  @override
  String qrHint(String guest) {
    return 'סריקת הקוד פותחת את ההזמנה של $guest.';
  }

  @override
  String get qrClose => 'סגירה';

  @override
  String get qrSemanticLabel => 'קוד QR של קישור ההזמנה';

  @override
  String get activityEmpty =>
      'עדיין אין כניסות. הפעילות תופיע כאן אחרי שהאורחים ישתמשו בהזמנות שלהם.';

  @override
  String get activityNoResults => 'אין פעילות שמתאימה לסינון הזה.';

  @override
  String get activityClearFilters => 'ניקוי הסינון';

  @override
  String get activityLoadFailed => 'לא ניתן היה לטעון את הפעילות.';

  @override
  String get activityAllPermissions => 'כל ההרשאות';

  @override
  String get activityFilterAll => 'הכול';

  @override
  String get activityFilterGranted => 'אושרו';

  @override
  String get activityFilterDenied => 'נדחו';

  @override
  String get activityGranted => 'אושר';

  @override
  String activityDenied(String reason) {
    return 'נדחה: $reason';
  }

  @override
  String activityAttempts(int count) {
    return '$count ניסיונות';
  }

  @override
  String get activityUnknownGuest => 'אורח לא ידוע';

  @override
  String get activityThisPermission => 'ההרשאה הזו';

  @override
  String get recentActivityTitle => 'פעילות אחרונה';

  @override
  String get recentActivityEmpty => 'עדיין אין פעילות בהרשאה הזו.';

  @override
  String get recentActivityNoneSaved =>
      'אין בטלפון הזה פעילות שמורה של ההרשאה הזו.';

  @override
  String get recentActivityAll => 'לכל הפעילות';

  @override
  String get activityReasonNotStarted => 'עוד לא התחילה';

  @override
  String get activityReasonOutsideHours => 'מחוץ לשעות';

  @override
  String get activityReasonSuspended => 'ההרשאה מושהית';

  @override
  String get activityReasonGateInactive => 'השער לא זמין';

  @override
  String get activityReasonRateLimited => 'יותר מדי ניסיונות';

  @override
  String get activityReasonCancelled => 'ההרשאה בוטלה';

  @override
  String get activityReasonExpired => 'תוקף ההרשאה הסתיים';

  @override
  String get activityReasonExhausted => 'לא נותרו פתיחות';

  @override
  String get activityReasonInvalidLink => 'קישור לא תקין';

  @override
  String get activityReasonGateNotAllowed => 'שער לא מתאים';

  @override
  String get activityReasonDuplicateRequest => 'בקשה כפולה';

  @override
  String get activityReasonUnknown => 'סיבה לא ידועה';

  @override
  String get activitySimulate => 'הדמיית כניסה';

  @override
  String get activitySimulatePickPermission => 'הדגמה: באיזו הרשאה?';

  @override
  String get activitySimulatePickKind => 'הדגמה: מה קורה?';

  @override
  String get activitySimulateEntry => 'האורח פותח את השער';

  @override
  String get activitySimulateBurst => '40 ניסיונות מהירים (הגבלת קצב)';

  @override
  String get activitySimulateNoPermissions => 'קודם צריך ליצור הרשאה.';

  @override
  String entryNotification(String guest, String gate) {
    return '$guest נכנס/ה בשער $gate';
  }

  @override
  String activityDemoNotification(String text) {
    return 'התראת הדגמה: $text';
  }

  @override
  String get notificationsAllTitle => 'התראות כניסה';

  @override
  String get notificationsAllSubtitle =>
      'כשהמתג כבוי, לא נשלחת התראת כניסה לאף הרשאה. הפעילות עדיין רושמת כל כניסה.';

  @override
  String get notificationsLoadFailed => 'לא ניתן לטעון את ההגדרה.';

  @override
  String get notificationsNotAllowed =>
      'ההגדרה תהיה זמינה אחרי אישור החברות שלכם בקהילה.';

  @override
  String get notificationsSaveFailed => 'ההגדרה לא נשמרה. נסו שוב.';

  @override
  String get noCommunityTitle => 'החשבון נוצר';

  @override
  String noCommunityBody(String name) {
    return 'ברוכים הבאים, $name. החשבון שלכם קיים. ההצטרפות לקהילה תגיע בהמשך, ולכן אין עוד מה לעשות כאן כרגע.';
  }

  @override
  String get offlineBanner => 'לא מקוון';

  @override
  String offlineBannerSince(String time) {
    return 'לא מקוון: עודכן לאחרונה ב-$time';
  }

  @override
  String get forgotPasswordLink => 'שכחתם סיסמה?';

  @override
  String get recoveryRequestTitle => 'איפוס סיסמה';

  @override
  String get recoveryRequestIntro =>
      'הזינו את כתובת האימייל. אם קיים חשבון, נשלח קישור לבחירת סיסמה חדשה.';

  @override
  String get recoverySendLink => 'שליחת קישור לאיפוס';

  @override
  String recoverySentMessage(String email) {
    return 'אם קיים חשבון עבור $email, קישור לאיפוס בדרך אליכם. פתחו אותו במכשיר הזה.';
  }

  @override
  String get recoveryUseAnotherAddress => 'שימוש בכתובת אחרת';

  @override
  String get recoveryBackToSignIn => 'חזרה להתחברות';

  @override
  String get recoveryNewPasswordTitle => 'בחירת סיסמה חדשה';

  @override
  String get recoveryNewPasswordLabel => 'סיסמה חדשה';

  @override
  String get recoverySavePassword => 'שמירת הסיסמה';

  @override
  String get recoveryPasswordChanged => 'הסיסמה שונתה. התחברו עם הסיסמה החדשה.';

  @override
  String get recoveryLinkErrorTitle => 'אי אפשר להשתמש בקישור הזה';

  @override
  String get recoveryLinkErrorMessage =>
      'ייתכן שהקישור פג תוקף, כבר נעשה בו שימוש, או שנפתח במכשיר אחר. לא שונתה אף סיסמה.';

  @override
  String get recoveryRequestNewLink => 'בקשת קישור חדש';

  @override
  String get errorRateLimited => 'יותר מדי ניסיונות. נסו שוב מאוחר יותר.';

  @override
  String get membershipJoinTitle => 'הצטרפות לקהילה';

  @override
  String get membershipCodeLabel => 'קוד קהילה';

  @override
  String get membershipJoin => 'הצטרפות';

  @override
  String get membershipCodeEmpty => 'יש להזין את הקוד';

  @override
  String get membershipCodeNotFound => 'קוד הקהילה לא נמצא';

  @override
  String get membershipTooManyAttempts =>
      'יותר מדי ניסיונות. נסו שוב מאוחר יותר.';

  @override
  String get membershipUnreachable => 'אין אפשרות להגיע לשרת';

  @override
  String get membershipRefused => 'לא ניתן לבצע את הפעולה כעת.';

  @override
  String get membershipPendingTitle => 'ממתינים לאישור';

  @override
  String get membershipCheckAgain => 'בדיקה חוזרת';

  @override
  String get membershipCancelRequest => 'ביטול הבקשה';

  @override
  String get membershipCancelQuestion => 'לבטל את בקשת ההצטרפות?';

  @override
  String get membershipKeepRequest => 'השארת הבקשה';

  @override
  String get membershipRejectedTitle => 'בקשת ההצטרפות לא אושרה';

  @override
  String get membershipEnterAnotherCode => 'אפשר להזין קוד אחר';

  @override
  String get membershipRemovedTitle => 'החברות בקהילה הוסרה';

  @override
  String get membershipRemovedBody => 'יש לפנות למנהל הקהילה.';

  @override
  String get adminLoading => 'טוען בקשות';

  @override
  String get adminNoRequests => 'אין בקשות ממתינות';

  @override
  String adminRequestedAt(String date) {
    return 'הוגשה בתאריך $date';
  }

  @override
  String get adminApprove => 'אישור';

  @override
  String get adminReject => 'דחייה';

  @override
  String adminApproveFor(String name) {
    return 'אישור $name';
  }

  @override
  String adminRejectFor(String name) {
    return 'דחיית $name';
  }

  @override
  String adminApproveQuestion(String name, String community) {
    return 'לאשר את $name כדייר/ת בקהילה $community?';
  }

  @override
  String adminApproveQuestionNoName(String name) {
    return 'לאשר את $name כדייר/ת?';
  }

  @override
  String adminRejectQuestion(String name) {
    return 'לדחות את הבקשה של $name?';
  }

  @override
  String get adminAlreadyHandled => 'הבקשה כבר טופלה.';

  @override
  String get membershipTryAgain => 'נסו שוב';

  @override
  String get entryPushTitle => 'לדעת מתי האורחים מגיעים?';

  @override
  String get entryPushBody =>
      'Porta יכולה להודיע לך כשאורח/ת נכנס/ת. אפשר לכבות את זה בכל רגע בהגדרות.';

  @override
  String get entryPushAllow => 'לאפשר';

  @override
  String get entryPushNotNow => 'לא עכשיו';

  @override
  String get entryPushPhoneOff => 'התראות על כניסות כבויות בטלפון הזה';

  @override
  String get entryPushTurnOn => 'להפעיל';

  @override
  String get entryPushPhoneBlocked => 'ההתראות חסומות בטלפון הזה';

  @override
  String get entryPushOpenSettings => 'פתיחת ההגדרות';

  @override
  String get guestInvitationTitle => 'הזמנה';

  @override
  String guestGreeting(String name) {
    return 'שלום $name';
  }

  @override
  String get guestLoading => 'בודקים את ההזמנה…';

  @override
  String get guestReady => 'ההזמנה תקפה עכשיו';

  @override
  String guestNotStarted(String start) {
    return 'הגישה שלכם מתחילה ב$start';
  }

  @override
  String guestOutsideHours(String start, String end) {
    return 'אי אפשר להיכנס כרגע. הפעם הבאה: $start, עד $end';
  }

  @override
  String get guestNotActive => 'ההזמנה לא פעילה כרגע. פנו למי שהזמין אתכם.';

  @override
  String get guestGateUnavailable => 'השער לא זמין כרגע. נסו שוב מאוחר יותר.';

  @override
  String get guestCancelled => 'ההזמנה בוטלה. פנו למי שהזמין אתכם.';

  @override
  String get guestExpired =>
      'ההזמנה הסתיימה. אם אתם צריכים הזמנה חדשה, פנו למי שהזמין אתכם.';

  @override
  String get guestExhausted => 'לא נשארו פתיחות. פנו למי שהזמין אתכם.';

  @override
  String get guestInvalidLink =>
      'קישור ההזמנה לא תקין. בקשו קישור חדש ממי שהזמין אתכם.';

  @override
  String get guestStatusUnavailable =>
      'לא הצלחנו לבדוק את ההזמנה. בדקו את החיבור לאינטרנט ונסו שוב.';

  @override
  String get guestCheckAgain => 'בדיקה חוזרת';

  @override
  String get guestTryAgain => 'ניסיון נוסף';

  @override
  String get guestLabelCommunity => 'קהילה';

  @override
  String get guestLabelGate => 'שער';

  @override
  String get guestLabelFrom => 'התחלה';

  @override
  String get guestLabelUntil => 'סיום';

  @override
  String get guestLabelTimeZone => 'אזור זמן';

  @override
  String get guestLabelOpenings => 'פתיחות שנשארו';
}
