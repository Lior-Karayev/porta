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
  String get describeInWords => 'תיאור במילים (AI)';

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
}
