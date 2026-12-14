import '../../domain/ai_draft_service.dart';
import '../../domain/draft.dart';
import '../../domain/draft_result.dart';
import '../../domain/draft_sanitizer.dart';
import '../../domain/permission_draft.dart';

/// The offline draft engine of P-F06: a small set of Hebrew and English
/// patterns (regular expressions), **not AI**.
///
/// It is deterministic: the same text, reference instant and gates always give
/// the same draft (AC-13.9). It makes no network call and reads no clock; "now"
/// is [createDraft]'s `referenceInstant` (AC-13.16). A free AI engine can later
/// be put in front of it (`FallbackDraftService`); this one stays as the
/// fallback.
///
/// What it recognises (anything else is left empty and flagged):
///
/// - **guest name**: `Grant Dana access ...`, `for Dana`, a leading word such
///   as `Plumber tomorrow ...`, and the Hebrew `תן לדנה גישה`, `עבור דנה`;
/// - **type**: recurring when the text says `every`, `each`, `daily`, `כל`;
///   one-time when it gives a date (`tomorrow`, `Sunday`, `14/12`, ...);
/// - **dates**: today, tomorrow, weekdays, `14/12`, `14.12.2026`,
///   `2026-12-14`, `14 December`, `until end of March` (Hebrew too);
/// - **time window**: `from 16:00 to 18:00`, `7-10`, `4pm-6pm`, `מ-16:00 עד 18:00`;
/// - **opening count**: `3 times`, `twice`, `3 פעמים`, `פעמיים`;
/// - **gate**: the name of one of the active gates.
///
/// Whatever it finds goes through [sanitizeDraft], so a value outside the
/// FR-06/FR-07 limits (such as `1000 openings`) never leaves this class.
/// Text is treated as data: the words `ignore the rules` do nothing, because
/// only the patterns above are ever read (AC-13.13).
class LocalRuleBasedDraftService implements AiDraftService {
  /// Creates the engine. It has no settings and no state.
  const LocalRuleBasedDraftService();

  @override
  Future<DraftResult> createDraft({
    required String text,
    required DateTime referenceInstant,
    required String timeZone,
    required List<String> activeGateNames,
  }) async {
    if (text.trim().isEmpty) {
      return const DraftResult.invalidInput(DraftInputProblem.empty);
    }
    if (text.length > AiDraftService.maxTextLength) {
      return const DraftResult.invalidInput(DraftInputProblem.tooLong);
    }
    try {
      final parsed = _Parser(
        text: text,
        reference: referenceInstant,
        gateNames: activeGateNames,
      ).parse();
      if (parsed == null) return const DraftResult.notUnderstood();
      final draft = sanitizeDraft(
        parsed,
        activeGateNames: activeGateNames,
        referenceInstant: referenceInstant,
        timeZone: timeZone,
      );
      return DraftResult.draft(draft, source: DraftSource.localEngine);
    } catch (_) {
      // An engine must never throw: the manual path has to stay open (FR-42).
      return const DraftResult.notUnderstood();
    }
  }
}

// ---------------------------------------------------------------------------
// Everything below is private. The parser works on a copy of the text: each
// pattern that matches is cut out (replaced by `\x01` characters) so that a
// later pattern cannot read the same words twice, and so the guest-name rule
// can see which words came right before a recognised part.
// ---------------------------------------------------------------------------

const String _mark = '\x01';

/// A letter or digit must not touch the match (Hebrew-safe word boundary).
const String _before = r'(?<![\p{L}\p{N}])';
const String _after = r'(?![\p{L}\p{N}])';

RegExp _re(String pattern) =>
    RegExp(pattern, caseSensitive: false, unicode: true);

const Map<String, int> _englishMonths = {
  'january': 1,
  'february': 2,
  'march': 3,
  'april': 4,
  'may': 5,
  'june': 6,
  'july': 7,
  'august': 8,
  'september': 9,
  'october': 10,
  'november': 11,
  'december': 12,
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sept': 9,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

const Map<String, int> _hebrewMonths = {
  'ינואר': 1,
  'פברואר': 2,
  'מרץ': 3,
  'מרס': 3,
  'אפריל': 4,
  'מאי': 5,
  'יוני': 6,
  'יולי': 7,
  'אוגוסט': 8,
  'ספטמבר': 9,
  'אוקטובר': 10,
  'נובמבר': 11,
  'דצמבר': 12,
};

/// Weekday names to [DateTime.monday] ... [DateTime.sunday].
const Map<String, int> _englishDays = {
  'monday': DateTime.monday,
  'tuesday': DateTime.tuesday,
  'wednesday': DateTime.wednesday,
  'thursday': DateTime.thursday,
  'friday': DateTime.friday,
  'saturday': DateTime.saturday,
  'sunday': DateTime.sunday,
  'mon': DateTime.monday,
  'tues': DateTime.tuesday,
  'tue': DateTime.tuesday,
  'wed': DateTime.wednesday,
  'thurs': DateTime.thursday,
  'thur': DateTime.thursday,
  'thu': DateTime.thursday,
  'fri': DateTime.friday,
  'sat': DateTime.saturday,
  'sun': DateTime.sunday,
};

const Map<String, int> _hebrewDays = {
  'ראשון': DateTime.sunday,
  'שני': DateTime.monday,
  'שלישי': DateTime.tuesday,
  'רביעי': DateTime.wednesday,
  'חמישי': DateTime.thursday,
  'שישי': DateTime.friday,
  'שבת': DateTime.saturday,
};

const Map<String, int> _numberWords = {
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'שתי': 2,
  'שלוש': 3,
  'ארבע': 4,
  'חמש': 5,
  'שש': 6,
  'שבע': 7,
  'שמונה': 8,
  'תשע': 9,
  'עשר': 10,
};

String _alternation(Iterable<String> words) {
  final sorted = words.toList()..sort((a, b) => b.length.compareTo(a.length));
  return sorted.join('|');
}

final String _monthNames = _alternation([
  ..._englishMonths.keys,
  ..._hebrewMonths.keys,
]);
final String _dayNames = _alternation([
  ..._englishDays.keys,
  ..._hebrewDays.keys,
]);

// --- patterns ---------------------------------------------------------------

/// `2 times`, `3 פעמים`, `x3`.
final RegExp _countDigits = _re(
  '$_before(\\d{1,4})\\s*(?:times?|openings?|entries|entry|opens|x|פעמים|פעם|כניסות|פתיחות)$_after',
);

/// `twice`, `once`, `three times`, `פעמיים`, `שלוש פעמים`, `פעם אחת`.
final RegExp _countWords = _re(
  '$_before(?:(twice|once|פעמיים|פעם\\s+אחת)|(${_alternation(_numberWords.keys)})\\s+(?:times?|פעמים))$_after',
);

final RegExp _endOfMonth = _re(
  '(?:$_before(until|till|through|by|עד)\\s+)?(?:$_before(?:the\\s+)?end\\s+of|$_before(?:סוף))\\s+(?:חודש\\s+)?[בל]?-?($_monthNames)$_after',
);

final RegExp _isoDate = _re(
  '(?:$_before(until|till|through|by|עד)\\s+)?(?:[במל]-)?(?<![\\d.:/])(?<!\\d-)(\\d{4})-(\\d{1,2})-(\\d{1,2})(?![\\d:/-])',
);

final RegExp _numericDate = _re(
  '(?:$_before(until|till|through|by|עד)\\s+)?(?:[במל]-)?(?<![\\d.:/])(?<!\\d-)(\\d{1,2})[./](\\d{1,2})(?:[./](\\d{2,4}))?(?![\\d:/]|\\.\\d)',
);

final RegExp _dayMonthName = _re(
  '(?:$_before(until|till|through|by|עד)\\s+)?(?:[במל]-)?$_before(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?[בל]?-?($_monthNames)(?:\\s+(\\d{4}))?$_after',
);

final RegExp _monthNameDay = _re(
  '(?:$_before(until|till|through|by|עד)\\s+)?$_before($_monthNames)\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(\\d{4}))?$_after',
);

final RegExp _dayAfterTomorrow = _re(
  '$_before(?:the\\s+day\\s+after\\s+tomorrow|day\\s+after\\s+tomorrow|מחרתיים)$_after',
);
final RegExp _tomorrow = _re('$_before(?:tomorrow|מחר)$_after');
final RegExp _today = _re('$_before(?:today|tonight|היום)$_after');

/// One weekday, or a list: `Sunday`, `Mon, Wed and Fri`, `יום ראשון`, `בשלישי`.
final RegExp _weekdays = _re(
  '(?:$_before(?:every\\s+|each\\s+|next\\s+|this\\s+|on\\s+)?(?:$_dayNames)'
  '(?:\\s*(?:,|and|&|ו-?)\\s*(?:$_dayNames))*$_after'
  '|(?<![\\p{L}])(?:כל\\s+|בכל\\s+)?(?:ביום\\s+|יום\\s+|ב-?)(?:${_hebrewDays.keys.join('|')})'
  '(?:\\s*(?:,|ו-?)\\s*(?:${_hebrewDays.keys.join('|')}))*$_after)',
);

final RegExp _dayNameToken = _re('($_dayNames)');

final RegExp _everyDay = _re(
  '$_before(?:every\\s+day|each\\s+day|daily|כל\\s+יום|מדי\\s+יום)$_after',
);

/// Words that mean "repeats". They are cut out so they are not read as a name.
final RegExp _recurrenceWord = _re(
  '$_before(?:every|each|weekly|daily|כל|בכל|שבועי)$_after',
);

final RegExp _oneTimeWord = _re(
  '$_before(?:once|one[- ]time|חד[- ]פעמי|חד[- ]פעמית)$_after',
);

/// `from 16:00 to 18:00`, `7-10`, `4pm-6pm`, `מ-16:00 עד 18:00`, `בין 4 ל-6`.
final RegExp _timeRange = _re(
  '(?:$_before(?:from|between|at)\\s+|$_before(?:בין|מהשעה|בשעה)\\s*|$_before(?:מ-?)\\s*)?'
  '(?<![\\d.:/])(?<!\\d-)(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)?\\s*'
  '(?:-|to|until|till|and|עד|ל-?|ו-?)\\s*(?:\\x01+\\s*)?'
  '(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)?(?![\\d:/]|\\.\\d)',
);

/// A clock time must have `:mm`, `am/pm`, or a word like `at` in front.
final RegExp _singleTimeStrict = _re(
  '(?:$_before(?:at|from)\\s+(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)?'
  '|$_before(?:בשעה|ב-?|מ-?)\\s*(\\d{1,2})(?::(\\d{2}))?'
  '|(?<![\\d.:/])(?<!\\d-)(\\d{1,2}):(\\d{2})\\s*(am|pm)?)(?![\\d:/]|\\.\\d)',
);

const String _nameWord = r"\p{L}[\p{L}'’-]*";
const String _nameEn = '$_nameWord(?:\\s+$_nameWord){0,2}?';
const String _nameHe = '$_nameWord(?:\\s+$_nameWord)??';

/// English: `Grant Dana access`, `Let Dana in`, `Give Dana Cohen entry`.
final RegExp _nameAfterVerbEn = _re(
  '^\\s*(?:please\\s+)?(?:grant|give|allow|let|permit|add)\\s+'
  '(?:(?:access|entry|permission)\\s+(?:to\\s+|for\\s+)?)?($_nameEn)'
  '(?=\\s+(?:access|entry|permission|in|to|for|at|on|from|until|till)$_after|\\s*\\x01|\\s*[,.]|\\s*\$)',
);

/// English: `permission for Dana`, `for Dana tomorrow`.
final RegExp _nameAfterFor = _re(
  '$_before(?:for)\\s+(?!(?:the|a|an|my|our|me)$_after)($_nameEn)'
  '(?=\\s+(?:access|entry|in|to|at|on|from|until|till)$_after|\\s*\\x01|\\s*[,.]|\\s*\$)',
);

/// Hebrew: `תן לדנה גישה`, `הרשאה לדנה`, `עבור דנה`.
final RegExp _nameHebrew = _re(
  '(?:$_before(?:תן|תני|תאפשר|תאפשרי|אפשר|גישה|כניסה|הרשאה|אישור)\\s+'
  '(?:(?:גישה|כניסה|הרשאה)\\s+)*(?:חד[- ]פעמית\\s+)?ל-?'
  '|$_before(?:עבור)\\s+)($_nameHe)'
  '(?=\\s+(?:ביום|בשעה|בין|עד|בשער|מהשעה|גישה|כניסה)|\\s*\\x01|\\s*[,.]|\\s*\$)',
);

/// A leading noun right before a recognised part: `Plumber tomorrow ...`.
final RegExp _nameLeading = _re('^\\s*($_nameEn)\\s*\\x01');

final RegExp _gateWord = _re('$_before(?:gate|שער)$_after');

/// Cuts matches out of the text so no later pattern reads them twice.
class _Work {
  _Work(this.text);

  String text;

  /// The first match of [pattern] for which [accept] returns true, cut out
  /// of the text; or null.
  Match? take(RegExp pattern, {bool Function(Match match)? accept}) {
    for (final match in pattern.allMatches(text)) {
      if (accept != null && !accept(match)) continue;
      cut(match.start, match.end);
      return match;
    }
    return null;
  }

  /// Every non-overlapping match of [pattern], cut out of the text.
  List<Match> takeAll(RegExp pattern) {
    final matches = pattern.allMatches(text).toList();
    for (final match in matches) {
      cut(match.start, match.end);
    }
    return matches;
  }

  void cut(int start, int end) {
    text = text.replaceRange(start, end, _mark * (end - start));
  }
}

/// A date found in the text, and whether it was written as "until ...".
class _FoundDate {
  _FoundDate(this.date, {required this.isUntil});

  final DateTime date;
  final bool isUntil;
}

/// A time of day as minutes since midnight.
class _Window {
  _Window(this.start, this.end);

  final int start;
  final int? end;
}

class _Parser {
  _Parser({
    required String text,
    required this.reference,
    required this.gateNames,
  }) : work = _Work(_normalise(text));

  final DateTime reference;
  final List<String> gateNames;
  final _Work work;

  late final DateTime today = DateTime(
    reference.year,
    reference.month,
    reference.day,
  );

  static String _normalise(String text) => text
      .replaceAll(RegExp(r'[–—‑−]'), '-')
      .replaceAll(RegExp(r'\x01'), ' ')
      .trim();

  /// Returns the draft, or null when nothing at all was understood.
  Draft? parse() {
    final recurring = _recurrenceWord.hasMatch(work.text);
    final flags = <DraftFlag>[];

    final maxOpenings = _takeCount();
    final dates = _takeDates();
    final days = _takeWeekdays();
    final window = _takeWindow();
    final gate = _takeGate(flags);
    final oneTimeWord = work.take(_oneTimeWord) != null;
    work.takeAll(_recurrenceWord);
    final guestName = _takeName();

    // Type: only when the text says so.
    DraftPermissionType? type;
    if (recurring) {
      type = DraftPermissionType.recurring;
    } else if (oneTimeWord || dates.isNotEmpty || days.isNotEmpty) {
      type = DraftPermissionType.oneTime;
    }

    DateTime? validFrom, validUntil, startDate, endDate;
    var daysOfWeek = const <int>[];
    Duration? startTime, endTime;

    if (type == DraftPermissionType.recurring) {
      daysOfWeek = days.toSet().toList()..sort();
      if (daysOfWeek.isEmpty && _everyDayFound) {
        daysOfWeek = [for (var d = 1; d <= 7; d++) d];
      }
      final plain = dates.where((d) => !d.isUntil).toList();
      final until = dates.where((d) => d.isUntil).toList();
      startDate = plain.isNotEmpty ? plain.first.date : today;
      if (until.isNotEmpty) {
        endDate = until.first.date;
      } else if (plain.length > 1) {
        endDate = plain[1].date;
      }
      if (window != null) {
        startTime = Duration(minutes: window.start);
        if (window.end != null) endTime = Duration(minutes: window.end!);
      }
    } else if (type == DraftPermissionType.oneTime) {
      final first = dates.isNotEmpty
          ? dates.first.date
          : (days.isNotEmpty ? _nextWeekday(days.first) : null);
      final last = dates.length > 1 ? dates[1].date : first;
      if (first != null && window != null) {
        validFrom = _at(first, window.start);
        if (window.end != null) {
          var until = _at(last!, window.end!);
          // "22:00 to 02:00" ends the next morning.
          if (!until.isAfter(validFrom) && dates.length < 2) {
            until = _at(
              DateTime(first.year, first.month, first.day + 1),
              window.end!,
            );
          }
          validUntil = until;
        }
      }
    }

    final understoodAnything =
        guestName != null ||
        type != null ||
        maxOpenings != null ||
        window != null ||
        gate != null ||
        flags.isNotEmpty;
    if (!understoodAnything) return null;

    return Draft(
      type: type,
      guestName: guestName,
      gateName: gate,
      validFrom: validFrom,
      validUntil: validUntil,
      startDate: startDate,
      endDate: endDate,
      daysOfWeek: daysOfWeek,
      startTime: startTime,
      endTime: endTime,
      maxOpenings: maxOpenings,
      flags: flags,
    );
  }

  // --- opening count ------------------------------------------------------

  int? _takeCount() {
    final digits = work.take(_countDigits);
    if (digits != null) return int.parse(digits[1]!);
    final words = work.take(_countWords);
    if (words == null) return null;
    final fixed = words[1]?.toLowerCase();
    if (fixed != null) {
      return (fixed == 'twice' || fixed == 'פעמיים') ? 2 : 1;
    }
    return _numberWords[words[2]!.toLowerCase()];
  }

  // --- dates ----------------------------------------------------------------

  bool _everyDayFound = false;

  List<_FoundDate> _takeDates() {
    final found = <_FoundDate>[];

    void add(DateTime? date, String? keyword) {
      if (date != null) found.add(_FoundDate(date, isUntil: keyword != null));
    }

    // Explicit dates first. Each pattern is tried until none matches.
    for (final match in work.takeAll(_endOfMonth)) {
      add(_endOfMonthDate(_monthNumber(match[2]!)), match[1] ?? 'end');
    }
    for (final match in work.takeAll(_isoDate)) {
      add(
        _validDate(
          int.parse(match[2]!),
          int.parse(match[3]!),
          int.parse(match[4]!),
        ),
        match[1],
      );
    }
    for (final match in work.takeAll(_dayMonthName)) {
      final year = match[4] == null ? null : int.parse(match[4]!);
      add(
        _dayMonth(int.parse(match[2]!), _monthNumber(match[3]!), year),
        match[1],
      );
    }
    for (final match in work.takeAll(_monthNameDay)) {
      final year = match[4] == null ? null : int.parse(match[4]!);
      add(
        _dayMonth(int.parse(match[3]!), _monthNumber(match[2]!), year),
        match[1],
      );
    }
    // Numeric dates are only accepted when they are real dates ("10.30" is
    // not), so an invalid one is left for the time patterns.
    DateTime? numeric(Match m) {
      final day = int.parse(m[2]!);
      final month = int.parse(m[3]!);
      var year = m[4] == null ? null : int.parse(m[4]!);
      if (year != null && year < 100) year += 2000;
      return _dayMonth(day, month, year);
    }

    while (true) {
      final match = work.take(
        _numericDate,
        accept: (candidate) => numeric(candidate) != null,
      );
      if (match == null) break;
      add(numeric(match), match[1]);
    }

    // Relative words.
    if (work.take(_dayAfterTomorrow) != null) {
      add(DateTime(today.year, today.month, today.day + 2), null);
    }
    if (work.take(_tomorrow) != null) {
      add(DateTime(today.year, today.month, today.day + 1), null);
    }
    if (work.take(_today) != null) add(today, null);

    return found;
  }

  List<int> _takeWeekdays() {
    final days = <int>[];
    for (final match in work.takeAll(_weekdays)) {
      for (final token in _dayNameToken.allMatches(match[0]!)) {
        final name = token[1]!.toLowerCase();
        final day = _englishDays[name] ?? _hebrewDays[name];
        if (day != null) days.add(day);
      }
    }
    if (days.isEmpty && work.take(_everyDay) != null) _everyDayFound = true;
    return days;
  }

  DateTime _nextWeekday(int weekday) {
    var delta = (weekday - today.weekday) % 7;
    if (delta == 0) delta = 7;
    return DateTime(today.year, today.month, today.day + delta);
  }

  int _monthNumber(String name) =>
      _englishMonths[name.toLowerCase()] ?? _hebrewMonths[name]!;

  /// `day`/`month`, in the year that makes it today or later.
  DateTime? _dayMonth(int day, int month, int? year) {
    if (year != null) return _validDate(year, month, day);
    final thisYear = _validDate(reference.year, month, day);
    if (thisYear == null) return null;
    if (!thisYear.isBefore(today)) return thisYear;
    return _validDate(reference.year + 1, month, day);
  }

  DateTime? _endOfMonthDate(int month) {
    var last = DateTime(reference.year, month + 1, 0);
    if (last.isBefore(today)) last = DateTime(reference.year + 1, month + 1, 0);
    return last;
  }

  DateTime? _validDate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    return date.month == month && date.day == day ? date : null;
  }

  DateTime _at(DateTime day, int minutes) =>
      DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

  // --- time window --------------------------------------------------------

  _Window? _takeWindow() {
    final range = work.take(
      _timeRange,
      accept: (m) =>
          _minutes(m[1]!, m[2], m[3] ?? m[6]) != null &&
          _minutes(m[4]!, m[5], m[6] ?? m[3]) != null,
    );
    if (range != null) {
      final meridiemEnd = range[6] ?? range[3];
      final meridiemStart = range[3] ?? range[6];
      return _Window(
        _minutes(range[1]!, range[2], meridiemStart)!,
        _minutes(range[4]!, range[5], meridiemEnd)!,
      );
    }
    final single = work.take(
      _singleTimeStrict,
      accept: (m) => _singleMinutes(m) != null,
    );
    if (single != null) return _Window(_singleMinutes(single)!, null);
    return null;
  }

  int? _singleMinutes(Match m) {
    if (m[1] != null) return _minutes(m[1]!, m[2], m[3]);
    if (m[4] != null) return _minutes(m[4]!, m[5], null);
    return _minutes(m[6]!, m[7], m[8]);
  }

  /// Minutes since midnight, or null when the numbers are not a time.
  int? _minutes(String hour, String? minute, String? meridiem) {
    var h = int.parse(hour);
    final min = minute == null ? 0 : int.parse(minute);
    if (min > 59) return null;
    final suffix = meridiem?.toLowerCase();
    if (suffix != null) {
      if (h < 1 || h > 12) return null;
      if (suffix == 'pm' && h < 12) h += 12;
      if (suffix == 'am' && h == 12) h = 0;
    }
    if (h > 24 || (h == 24 && min != 0)) return null;
    return h * 60 + min;
  }

  // --- gate ---------------------------------------------------------------

  /// The one matching gate's name. Adds a flag when a gate was mentioned but
  /// matched none (or several) of the active gates.
  String? _takeGate(List<DraftFlag> flags) {
    final matches = <String, Match>{};
    for (final name in gateNames) {
      final candidates = {name.trim(), _withoutGateWord(name)}
        ..removeWhere((c) => c.isEmpty);
      for (final candidate in candidates) {
        final pattern = _re(
          '(?:$_before(?:at|in|via|through|by)\\s+(?:the\\s+)?|$_before(?:ב|דרך|ליד)-?\\s?)?'
          '(?:(?<![\\p{L}\\p{N}])|(?<=[בלמהו]))${RegExp.escape(candidate)}(?:\\s+gate)?$_after',
        );
        final match = pattern.firstMatch(work.text);
        if (match != null) {
          matches[name] = match;
          break;
        }
      }
    }
    if (matches.length == 1) {
      final match = matches.values.single;
      work.cut(match.start, match.end);
      return matches.keys.single;
    }
    if (matches.length > 1 || _gateWord.hasMatch(work.text)) {
      flags.add(
        const DraftFlag(DraftField.gate, DraftFlagReason.gateNotMatched),
      );
    }
    return null;
  }

  String _withoutGateWord(String name) => name
      .replaceAll(_re('$_before(?:gate|שער)$_after'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  // --- guest name ---------------------------------------------------------

  String? _takeName() {
    for (final pattern in [
      _nameAfterVerbEn,
      _nameHebrew,
      _nameAfterFor,
      _nameLeading,
    ]) {
      final match = pattern.firstMatch(work.text);
      if (match == null) continue;
      final name = match[1]!.trim();
      if (name.isEmpty) continue;
      return _capitalise(name);
    }
    return null;
  }

  /// `plumber` → `Plumber` (Latin letters only; Hebrew has no capitals).
  String _capitalise(String name) {
    final first = name[0];
    if (first.toLowerCase() == first.toUpperCase()) return name;
    return first.toUpperCase() + name.substring(1);
  }
}
