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
}
