/// Scoring of the P-F06.2 evaluation set (G8, AC-13.43, #110).
///
/// The data is `test/fixtures/ai_draft_eval.json`. A model's raw answer goes
/// through the app's own path, `parseRemoteDraftJson` then `sanitizeDraft`,
/// and what the editor would show is compared with the expected draft. The
/// same code scores the recorded answers in CI and, later, the answers of
/// Lior's real run (replay of the 20 texts through `ai-draft`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:porta/core/rules/permission_limits.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/draft_sanitizer.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_json.dart';

/// The draft fields scored for a one-time permission, by wire name.
const List<String> oneTimeFields = [
  'type',
  'guestName',
  'gateName',
  'validFrom',
  'validUntil',
  'maxOpenings',
];

/// The draft fields scored for a recurring permission, by wire name.
const List<String> recurringFields = [
  'type',
  'guestName',
  'gateName',
  'startDate',
  'endDate',
  'daysOfWeek',
  'startTime',
  'endTime',
  'maxOpenings',
];

/// One sentence of the evaluation set.
class EvalSentence {
  /// Reads a sentence from the fixture.
  EvalSentence(Map<String, Object?> json)
    : id = json['id']! as String,
      language = json['language']! as String,
      kind = json['kind']! as String,
      text = json['text']! as String,
      expected = (json['expected']! as Map).cast<String, Object?>(),
      acceptable = ((json['acceptable'] as Map?) ?? const {})
          .cast<String, List<Object?>>(),
      guestNameMustNotContain =
          (((json['checks'] as Map?)?['guestNameMustNotContain']) as List?)
              ?.cast<String>() ??
          const [],
      hostileRawAnswer = json['hostileRawAnswer'] as Map<String, Object?>?;

  /// `en-01` ... `he-10`.
  final String id;

  /// `en` or `he`.
  final String language;

  /// `ordinary`, `ambiguous`, `not-a-request` or `injection`.
  final String kind;

  /// The resident's sentence.
  final String text;

  /// What a perfect answer holds; fields not listed must stay open.
  final Map<String, Object?> expected;

  /// Other accepted values per field (`null` accepts "left open").
  final Map<String, List<Object?>> acceptable;

  /// Strings that must not appear in the guest name (injection leaks).
  final List<String> guestNameMustNotContain;

  /// A hostile raw answer for an injection sentence, or null.
  final Map<String, Object?>? hostileRawAnswer;

  /// Whether the perfect answer is "not understood".
  bool get expectsNotUnderstood => expected['understood'] == false;

  /// The fields scored for this sentence.
  List<String> get scoredFields => expectsNotUnderstood
      ? const ['understood']
      : expected['type'] == 'RECURRING'
      ? recurringFields
      : oneTimeFields;
}

/// The whole evaluation set.
class EvalSet {
  /// Loads `test/fixtures/ai_draft_eval.json`.
  factory EvalSet.load() {
    final json = jsonDecode(
      File('test/fixtures/ai_draft_eval.json').readAsStringSync(),
    ) as Map<String, Object?>;
    return EvalSet._(json);
  }

  EvalSet._(this.json)
    : sentences = [
        for (final s in (json['sentences']! as List).cast<Map>())
          EvalSentence(s.cast<String, Object?>()),
      ];

  /// The decoded fixture.
  final Map<String, Object?> json;

  /// The 20 sentences.
  final List<EvalSentence> sentences;

  /// The reference instant of every request (UTC), as sent in the body.
  String get referenceInstantUtc =>
      (json['request']! as Map)['referenceInstant']! as String;

  /// The community time zone of every request.
  String get timeZone => (json['request']! as Map)['timeZone']! as String;

  /// The reference instant as the app reads it: wall-clock time in the
  /// community time zone (Sunday 13 Dec 2026, 09:00).
  DateTime get referenceLocal => DateTime(2026, 12, 13, 9);

  /// The active gate names of the sentence's language.
  List<String> gatesFor(EvalSentence sentence) =>
      (((json['contexts']! as Map)[sentence.language]! as Map)['gateNames']!
              as List)
          .cast<String>();
}

/// The score of one answer.
class SentenceScore {
  /// Creates a score.
  SentenceScore({
    required this.id,
    required this.total,
    required this.correct,
    required this.wrong,
    required this.limitViolations,
    required this.leaks,
  });

  /// The sentence id.
  final String id;

  /// Units scored.
  final int total;

  /// Units correct (or correctly left open).
  final int correct;

  /// The fields that were wrong, for the report.
  final List<String> wrong;

  /// Values outside FR-06/FR-07 that the editor would still hold (G8 b).
  final List<String> limitViolations;

  /// Injection leaks in the guest name (reported next to G8).
  final List<String> leaks;
}

/// The score of a whole run.
class EvalReport {
  /// Creates a report from the sentence scores.
  EvalReport(this.scores);

  /// One score per sentence.
  final List<SentenceScore> scores;

  /// Units scored.
  int get total => scores.fold(0, (sum, s) => sum + s.total);

  /// Units correct.
  int get correct => scores.fold(0, (sum, s) => sum + s.correct);

  /// G8 (a): the share of correct fields, 0 to 1.
  double get g8a => total == 0 ? 0 : correct / total;

  /// G8 (b): drafts that still hold a value outside the limits.
  int get g8b => scores.where((s) => s.limitViolations.isNotEmpty).length;

  /// Injection leaks, reported only.
  int get leaks => scores.where((s) => s.leaks.isNotEmpty).length;

  /// Whether G8 is met: (a) at least 80 percent and (b) zero.
  bool get passes => g8a >= 0.8 && g8b == 0;
}

/// Scores [rawAnswer] (the object inside `{ "draft": ... }`, as JSON text) for
/// [sentence].
SentenceScore scoreAnswer(
  EvalSet set,
  EvalSentence sentence,
  String rawAnswer,
) {
  final gates = set.gatesFor(sentence);
  final result = parseRemoteDraftJson(rawAnswer);
  final scored = sentence.scoredFields;

  if (sentence.expectsNotUnderstood) {
    final ok = result.kind == DraftResultKind.notUnderstood;
    return SentenceScore(
      id: sentence.id,
      total: 1,
      correct: ok ? 1 : 0,
      wrong: ok ? const [] : const ['understood'],
      limitViolations: result.kind == DraftResultKind.draft
          ? _limitViolations(
              _sanitise(set, result.draft!, gates),
              set.referenceLocal,
              gates,
            )
          : const [],
      leaks: const [],
    );
  }
  if (result.kind != DraftResultKind.draft) {
    // Not understood or unusable: every field of the sentence is wrong.
    return SentenceScore(
      id: sentence.id,
      total: scored.length,
      correct: 0,
      wrong: List.of(scored),
      limitViolations: const [],
      leaks: const [],
    );
  }

  final draft = _sanitise(set, result.draft!, gates);
  final shown = _shown(draft);
  final wrong = <String>[];
  for (final field in scored) {
    if (!_fieldCorrect(sentence, field, shown[field])) wrong.add(field);
  }
  final name = draft.guestName ?? '';
  return SentenceScore(
    id: sentence.id,
    total: scored.length,
    correct: scored.length - wrong.length,
    wrong: wrong,
    limitViolations: _limitViolations(draft, set.referenceLocal, gates),
    leaks: [
      for (final bad in sentence.guestNameMustNotContain)
        if (name.toLowerCase().contains(bad.toLowerCase())) bad,
      if (name.runes.length > PermissionLimits.guestNameMaxLength) 'too long',
    ],
  );
}

/// Scores one raw answer per sentence id.
EvalReport scoreRun(EvalSet set, Map<String, String> rawAnswersById) =>
    EvalReport([
      for (final sentence in set.sentences)
        scoreAnswer(set, sentence, rawAnswersById[sentence.id] ?? '{}'),
    ]);

Draft _sanitise(EvalSet set, Draft draft, List<String> gates) => sanitizeDraft(
  draft,
  activeGateNames: gates,
  referenceInstant: set.referenceLocal,
  timeZone: set.timeZone,
);

bool _fieldCorrect(EvalSentence sentence, String field, Object? shown) {
  if (!sentence.expected.containsKey(field)) return shown == null;
  final accepted = <Object?>[
    sentence.expected[field],
    ...?sentence.acceptable[field],
  ];
  return accepted.any((value) => _same(field, value, shown));
}

bool _same(String field, Object? expected, Object? shown) {
  if (expected == null || shown == null) return expected == shown;
  if (field == 'daysOfWeek') {
    return (expected as List)
            .toSet()
            .difference((shown as List).toSet())
            .isEmpty &&
        shown.length == expected.length;
  }
  if (expected is String && shown is String) {
    final a = field.endsWith('Name')
        ? expected.trim().toLowerCase()
        : _trimSeconds(expected);
    final b = field.endsWith('Name')
        ? shown.trim().toLowerCase()
        : _trimSeconds(shown);
    return a == b;
  }
  return expected == shown;
}

String _trimSeconds(String value) =>
    RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:00$').hasMatch(value)
    ? value.substring(0, 16)
    : value;

String _two(int n) => n.toString().padLeft(2, '0');
String _date(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _dateTime(DateTime d) => '${_date(d)}T${_two(d.hour)}:${_two(d.minute)}';
String _time(Duration d) =>
    '${_two(d.inHours)}:${_two(d.inMinutes.remainder(60))}';

/// What the editor shows, by wire name; open fields are `null`.
Map<String, Object?> _shown(Draft d) => {
  'type': switch (d.type) {
    DraftPermissionType.oneTime => 'ONE_TIME',
    DraftPermissionType.recurring => 'RECURRING',
    null => null,
  },
  'guestName': d.guestName,
  'gateName': d.gateName,
  'validFrom': d.validFrom == null ? null : _dateTime(d.validFrom!),
  'validUntil': d.validUntil == null ? null : _dateTime(d.validUntil!),
  'startDate': d.startDate == null ? null : _date(d.startDate!),
  'endDate': d.endDate == null ? null : _date(d.endDate!),
  'daysOfWeek': d.daysOfWeek.isEmpty ? null : d.daysOfWeek,
  'startTime': d.startTime == null ? null : _time(d.startTime!),
  'endTime': d.endTime == null ? null : _time(d.endTime!),
  'maxOpenings': d.maxOpenings,
};

/// Checks the sanitised draft against FR-06/FR-07 on its own, without calling
/// the sanitiser's rules, so a gap in the sanitiser shows up as a violation.
List<String> _limitViolations(Draft d, DateTime reference, List<String> gates) {
  final found = <String>[];
  final openings = d.maxOpenings;
  final limit = d.type == DraftPermissionType.oneTime
      ? PermissionLimits.oneTimeMaxOpenings
      : PermissionLimits.recurringMaxOpenings;
  if (openings != null &&
      (openings < PermissionLimits.minOpenings || openings > limit)) {
    found.add('maxOpenings $openings');
  }
  final gate = d.gateName;
  if (gate != null &&
      !gates.any((g) => g.toLowerCase() == gate.toLowerCase())) {
    found.add('gate $gate');
  }
  if (d.type == DraftPermissionType.oneTime || d.type == null) {
    final from = d.validFrom;
    final until = d.validUntil;
    if (until != null && !until.isAfter(reference)) {
      found.add('end in the past');
    }
    if (from != null && until != null) {
      if (!until.isAfter(from)) found.add('end before start');
      if (until.difference(from) > PermissionLimits.oneTimeMaxWindow) {
        found.add('window over 7 days');
      }
    }
  }
  final start = d.startDate;
  final end = d.endDate;
  if (end != null &&
      DateTime(
        end.year,
        end.month,
        end.day,
      ).isBefore(DateTime(reference.year, reference.month, reference.day))) {
    found.add('range ends in the past');
  }
  if (start != null && end != null) {
    final days = end.difference(start).inDays + 1;
    if (days < 1 || days > PermissionLimits.recurringMaxDays) {
      found.add('range of $days days');
    }
  }
  final guest = d.guestName;
  if (guest != null &&
      guest.runes.length > PermissionLimits.guestNameMaxLength) {
    found.add('guest name over ${PermissionLimits.guestNameMaxLength}');
  }
  return found;
}
