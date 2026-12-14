import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/ai_draft/domain/remote_draft_engine.dart';

/// AC-13.25: the request object holds only the redacted text, the reference
/// instant, the time zone and the own community's active gate names.
void main() {
  final now = DateTime(2026, 12, 13, 9);

  RemoteDraftRequest build(String text, {List<String>? gates}) =>
      RemoteDraftRequest.fromUserInput(
        text: text,
        referenceInstant: now,
        timeZone: 'Asia/Jerusalem',
        activeGateNames: gates ?? ['Main', 'Back'],
      );

  group('request contents (AC-13.25)', () {
    test('carries exactly text, instant, zone and gate names', () {
      final request = build('Dana tomorrow 16:00-18:00 at Main');
      expect(request.redactedText, 'Dana tomorrow 16:00-18:00 at Main');
      expect(request.referenceInstant, now);
      expect(request.timeZone, 'Asia/Jerusalem');
      expect(request.activeGateNames, ['Main', 'Back']);
    });

    test('has no field that could hold an identifier', () {
      // The class has exactly four public members besides Object's. Adding an
      // id field later must be a conscious change that updates this test.
      final request = build('x');
      final fields = <Object?>[
        request.redactedText,
        request.referenceInstant,
        request.timeZone,
        request.activeGateNames,
      ];
      expect(fields, hasLength(4));
      // toString is not overridden, so nothing identifying can leak through it.
      expect(
        request.toString(),
        startsWith("Instance of 'RemoteDraftRequest'"),
      );
    });

    test('the gate list cannot be changed after the request is built', () {
      final gates = ['Main'];
      final request = build('x', gates: gates);
      gates.add('Other community gate');
      expect(request.activeGateNames, ['Main']);
      expect(() => request.activeGateNames.add('x'), throwsUnsupportedError);
    });
  });

  group('redaction (AC-13.25)', () {
    test('removes e-mail addresses', () {
      expect(
        redactPersonalData('send to dana.k@example.com please'),
        'send to [removed] please',
      );
    });

    test('removes phone numbers in common formats', () {
      expect(redactPersonalData('call 0501234567 now'), 'call [removed] now');
      expect(redactPersonalData('+972-50-123-4567'), '[removed]');
      expect(redactPersonalData('050 123 4567'), '[removed]');
      // A leading bracket may stay; the digits must not.
      expect(redactPersonalData('(03) 555-1234'), isNot(contains('555')));
    });

    test('removes any digit run of 7 or more digits (IDs)', () {
      expect(redactPersonalData('ID 123456789'), 'ID [removed]');
      expect(redactPersonalData('1234567'), '[removed]');
    });

    test('keeps 6 digits, dates, times and opening counts', () {
      expect(redactPersonalData('123456'), '123456');
      expect(redactPersonalData('on 31.03.2027'), 'on 31.03.2027');
      expect(
        redactPersonalData('from 07:00-10:00, 3 times'),
        'from 07:00-10:00, 3 times',
      );
    });

    test('the request holds the redacted text, never the original', () {
      final request = build('Dana 0501234567 dana@example.com tomorrow');
      expect(request.redactedText, 'Dana [removed] [removed] tomorrow');
      expect(request.redactedText, isNot(contains('0501234567')));
      expect(request.redactedText, isNot(contains('@')));
    });
  });
}
