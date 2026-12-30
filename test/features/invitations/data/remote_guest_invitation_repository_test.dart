import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/invitations/data/remote/invitation_status_client.dart';
import 'package:porta/features/invitations/data/remote/remote_guest_invitation_repository.dart';
import 'package:porta/features/invitations/domain/guest_invitation.dart';
import 'package:porta/features/invitations/domain/invitation_failure.dart';

// No `TestWidgetsFlutterBinding` here: it replaces dart:io HTTP with a stub,
// and the client tests talk to a real loopback server.

const _token = 'not-a-real-token';

/// An answer of the Edge Function as CONTRACTS.md §19 describes it.
Map<String, Object?> _answer([Map<String, Object?> changes = const {}]) => {
  'state': 'READY',
  'serverTime': '2027-01-05T10:00:00+00:00',
  'communityName': 'Porta Demo',
  'timeZone': 'Asia/Jerusalem',
  'guestName': 'Noa',
  'gate': {'id': 'gate-1', 'name': 'Main gate', 'active': true},
  'validFrom': '2027-01-05T08:00:00+00:00',
  'validUntil': '2027-01-05T12:00:00+00:00',
  'remainingOpenings': 2,
  ...changes,
};

const _window = {
  'nextWindowStart': '2027-01-06T08:00:00+00:00',
  'nextWindowEnd': '2027-01-06T09:00:00+00:00',
};

Future<GuestInvitation> _read(Object? answer) =>
    RemoteGuestInvitationRepository((_) async => answer).status(_token);

final _unavailable = throwsA(isA<InvitationUnavailableFailure>());

void main() {
  group('the answer', () {
    test('READY gives every detail that S-11 shows, in UTC', () async {
      final invitation = await _read(_answer());
      final details = invitation.details!;
      expect(invitation.state, GuestInvitationState.ready);
      expect(details.communityName, 'Porta Demo');
      expect(details.gateName, 'Main gate');
      expect(details.guestName, 'Noa');
      expect(details.timeZone, 'Asia/Jerusalem');
      expect(details.remainingOpenings, 2);
      expect(details.validFrom, DateTime.utc(2027, 1, 5, 8));
      expect(details.validUntil, DateTime.utc(2027, 1, 5, 12));
      expect(details.nextWindowStart, isNull);
      expect(invitation.changesAfter, const Duration(hours: 2));
    });

    test('AC-09.7 every state of the server is known', () async {
      const states = {
        'READY': GuestInvitationState.ready,
        'NOT_STARTED': GuestInvitationState.notStarted,
        'OUTSIDE_HOURS': GuestInvitationState.outsideHours,
        'SUSPENDED': GuestInvitationState.suspended,
        'GATE_INACTIVE': GuestInvitationState.gateInactive,
        'CANCELLED': GuestInvitationState.cancelled,
        'EXPIRED': GuestInvitationState.expired,
        'EXHAUSTED': GuestInvitationState.exhausted,
        'INVALID_LINK': GuestInvitationState.invalidLink,
      };
      // The list of the Edge Function itself, so a state added there without
      // the app fails here.
      final handler = File('supabase/functions/invitation-status/handler.ts')
          .readAsStringSync();
      final served = RegExp(
        r'const STATES = new Set\(\[(.*?)\]\)',
        dotAll: true,
      ).firstMatch(handler)!.group(1)!;
      expect(
        RegExp('"([A-Z_]+)"').allMatches(served).map((m) => m.group(1)),
        unorderedEquals(states.keys),
      );
      for (final MapEntry(:key, :value) in states.entries) {
        final invitation = await _read(_answer({'state': key, ..._window}));
        expect(invitation.state, value, reason: key);
      }
    });

    test('NOT_STARTED changes at the start of the window', () async {
      final invitation = await _read(
        _answer({'state': 'NOT_STARTED', ..._window}),
      );
      expect(invitation.changesAfter, const Duration(hours: 22));
    });

    test('a recurring READY has no period and names no moment', () async {
      final invitation = await _read(
        _answer({'validFrom': null, 'validUntil': null}),
      );
      expect(invitation.state, GuestInvitationState.ready);
      expect(invitation.details!.validFrom, isNull);
      expect(invitation.changesAfter, isNull);
    });

    test('server times with microseconds are read exactly', () async {
      final invitation = await _read(
        _answer({'serverTime': '2027-01-05T11:59:59.123456+00:00'}),
      );
      expect(invitation.changesAfter, const Duration(microseconds: 876544));
    });

    test('a wrong link has no details', () async {
      final invitation = await _read({
        'state': 'INVALID_LINK',
        'serverTime': '2027-01-05T10:00:00+00:00',
      });
      expect(invitation.state, GuestInvitationState.invalidLink);
      expect(invitation.details, isNull);
      expect(invitation.changesAfter, isNull);
    });

    test('AC-09.6 a link without a token is wrong, and nothing is asked', () {
      final repository = RemoteGuestInvitationRepository(
        (_) => fail('no request may be sent'),
      );
      expect(
        repository.status(''),
        completion(
          isA<GuestInvitation>().having(
            (i) => i.state,
            'state',
            GuestInvitationState.invalidLink,
          ),
        ),
      );
    });

    test('an answer that is not complete is no answer', () async {
      final wrong = <String, Object?>{
        'nothing': null,
        'a list': <Object?>[],
        'an unknown state': _answer({'state': 'RATE_LIMITED'}),
        'no state': _answer({'state': null}),
        'no gate': _answer({'gate': null}),
        'a gate without a name': _answer({'gate': <String, Object?>{}}),
        'no guest name': _answer({'guestName': null}),
        'no server time': _answer({'serverTime': null}),
        'a time without an offset': _answer({
          'validUntil': '2027-01-05T12:00:00',
        }),
        'an unknown time zone': _answer({'timeZone': 'Mars/Base'}),
        for (final field in ['validFrom', 'validUntil'])
          'a $field that no calendar can show': _answer({
            field: '+275760-09-13T00:00:00Z',
          }),
        for (final field in ['nextWindowStart', 'nextWindowEnd'])
          'a $field that no calendar can show': _answer({
            'state': 'OUTSIDE_HOURS',
            ..._window,
            field: '+275760-09-13T00:00:00Z',
          }),
        'openings as text': _answer({'remainingOpenings': '2'}),
        'a wait without a window': _answer({'state': 'NOT_STARTED'}),
      };
      for (final MapEntry(:key, :value) in wrong.entries) {
        await expectLater(_read(value), _unavailable, reason: key);
      }
    });

    test('AC-09.9 a failure never repeats the token', () async {
      final repository = RemoteGuestInvitationRepository(
        (token) async => throw StateError('sent $token'),
      );
      await expectLater(
        repository.status(_token),
        throwsA(
          isA<InvitationUnavailableFailure>().having(
            (f) => f.toString(),
            'text',
            isNot(contains(_token)),
          ),
        ),
      );
    });
  });

  group('the request', () {
    late HttpServer server;
    late Future<void> Function(HttpRequest) handle;
    final paths = <String>[];

    setUp(() async {
      paths.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        paths.add(request.uri.toString());
        unawaited(handle(request));
      });
    });
    tearDown(() => server.close(force: true));

    InvitationStatusCall call({
      Duration timeout = const Duration(seconds: 5),
    }) => invitationStatusCall(
      invitationStatusUrl('http://127.0.0.1:${server.port}/'),
      timeout: timeout,
    );

    test('is a POST with the token in the body only, without the '
        "user's sign-in", () async {
      late String method, body;
      late HttpHeaders headers;
      handle = (request) async {
        method = request.method;
        headers = request.headers;
        body = await utf8.decodeStream(request);
        request.response.write(jsonEncode(_answer()));
        await request.response.close();
      };
      expect(await call()(_token), _answer());
      expect(method, 'POST');
      expect(paths, ['/functions/v1/invitation-status']);
      expect(jsonDecode(body), {'token': _token});
      expect(headers.contentType?.mimeType, 'application/json');
      expect(headers.value('authorization'), isNull);
      expect(headers.value('apikey'), isNull);
    });

    test('an error status, a redirect, no JSON and a huge answer all '
        'fail', () async {
      for (final respond in <void Function(HttpResponse)>[
        (r) => r.statusCode = 503,
        (r) => r
          ..statusCode = 307
          ..headers.set('location', '/elsewhere'),
        (r) => r.write('<html>'),
        (r) => r.write('"${'a' * 20000}"'),
      ]) {
        handle = (request) async {
          await request.drain<void>();
          respond(request.response);
          await request.response.close();
        };
        await expectLater(
          RemoteGuestInvitationRepository(call()).status(_token),
          _unavailable,
        );
      }
      expect(paths, isNot(contains('/elsewhere')));
    });

    test('AC-09.8 no answer in time fails', () async {
      handle = (_) async {}; // Never answers.
      await expectLater(
        RemoteGuestInvitationRepository(
          call(timeout: const Duration(milliseconds: 200)),
        ).status(_token),
        _unavailable,
      );
    });
  });
}
