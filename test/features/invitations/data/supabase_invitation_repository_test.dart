import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/errors/app_failure.dart';
import 'package:porta/features/invitations/data/supabase/invitation_link_port.dart';
import 'package:porta/features/invitations/data/supabase/supabase_invitation_link_port.dart';
import 'package:porta/features/invitations/data/supabase/supabase_invitation_repository.dart';
import 'package:porta/features/invitations/domain/invitation_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Answers [tokenFor] with [_answer] and remembers what was asked.
class _FakePort implements InvitationLinkPort {
  _FakePort(this._answer);

  final Future<String?> Function() _answer;
  final List<String> asked = [];

  @override
  Future<String?> tokenFor(String permissionId) {
    asked.add(permissionId);
    return _answer();
  }
}

/// The D-64 example token (bytes 0x00 to 0x1f): not a secret.
const _token = 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8';
const _baseUrl = 'https://guest.example/i/';

void main() {
  SupabaseInvitationRepository repoOver(
    InvitationLinkPort port, {
    String? baseUrl = _baseUrl,
  }) => SupabaseInvitationRepository(port: port, inviteBaseUrl: baseUrl);

  group('SupabaseInvitationRepository', () {
    test('AC-05.20 the link is the configured address, # and the server '
        'token', () async {
      final port = _FakePort(() async => _token);
      expect(await repoOver(port).linkFor('p1'), '$_baseUrl#$_token');
      expect(port.asked, ['p1']);
    });

    test('AC-05.21 without a valid address nothing is asked and there is no '
        'link', () async {
      final port = _FakePort(() async => _token);
      await expectLater(
        repoOver(port, baseUrl: null).linkFor('p1'),
        throwsA(isA<InvitationUnavailableFailure>()),
      );
      expect(port.asked, isEmpty);
    });

    for (final reason in InvitationLinkRefusal.values) {
      test('the refusal ${reason.name} is "not available"', () async {
        final port = _FakePort(() async => throw InvitationLinkRefused(reason));
        await expectLater(
          repoOver(port).linkFor('p1'),
          throwsA(isA<InvitationNotOwnerFailure>()),
        );
      });
    }

    for (final failure in <Object>[
      const SocketException('no connection'),
      StateError('unexpected'),
      const FormatException('bad answer $_token'),
      const PostgrestException(message: 'boom $_token', code: '500'),
    ]) {
      test('AC-05.22 ${failure.runtimeType} is "could not prepare", with no '
          'message text', () async {
        final port = _FakePort(() async => throw failure);
        await expectLater(
          repoOver(port).linkFor('p1'),
          throwsA(
            isA<InvitationUnavailableFailure>().having(
              (e) => e.detail,
              'detail',
              '${failure.runtimeType}',
            ),
          ),
        );
      });
    }

    for (final (name, answer) in [
      ('no token (AC-05.25)', null),
      ('an empty token', ''),
      ('a padded token', '$_token='),
      ('a short token', 'abc'),
      ('a whole link', 'https://porta.example/i/#$_token'),
    ]) {
      test('$name never becomes a link, and is not repeated', () async {
        final port = _FakePort(() async => answer);
        await expectLater(
          repoOver(port).linkFor('p1'),
          throwsA(
            isA<AppFailure>()
                .having((e) => e.code, 'code', 'invitation-unavailable')
                .having(
                  (e) => '${e.detail}',
                  'detail',
                  isNot(contains(_token)),
                ),
          ),
        );
      });
    }
  });

  group('SupabaseInvitationLinkPort over a fake call', () {
    SupabaseInvitationLinkPort failing(PostgrestException error) =>
        SupabaseInvitationLinkPort.withCall((_) async => throw error);

    test('sends the permission ID and returns the text', () async {
      final asked = <String>[];
      final port = SupabaseInvitationLinkPort.withCall((id) async {
        asked.add(id);
        return _token;
      });
      expect(await port.tokenFor('p1'), _token);
      expect(asked, ['p1']);
    });

    test('null stays null: the secret no longer exists', () async {
      final port = SupabaseInvitationLinkPort.withCall((_) async => null);
      expect(await port.tokenFor('p1'), isNull);
    });

    for (final (code, reason) in [
      ('invitation-not-owner', InvitationLinkRefusal.notOwner),
      ('permission-not-allowed', InvitationLinkRefusal.notAllowed),
    ]) {
      test('$code is the refusal ${reason.name}', () async {
        await expectLater(
          failing(PostgrestException(message: code, code: 'P0001'))
              .tokenFor('p1'),
          throwsA(
            isA<InvitationLinkRefused>().having(
              (e) => e.reason,
              'reason',
              reason,
            ),
          ),
        );
      });
    }

    test(
      'an unregistered code, or the text without P0001, is passed on',
      () async {
        for (final error in const [
          PostgrestException(message: 'something-else', code: 'P0001'),
          PostgrestException(message: 'invitation-not-owner', code: '42501'),
        ]) {
          await expectLater(
            failing(error).tokenFor('p1'),
            throwsA(isA<PostgrestException>()),
          );
        }
      },
    );

    test('an answer that is not text is a FormatException without the '
        'answer', () async {
      final port = SupabaseInvitationLinkPort.withCall((_) async => [_token]);
      await expectLater(
        port.tokenFor('p1'),
        throwsA(
          isA<FormatException>().having(
            (e) => '$e',
            'text',
            isNot(contains(_token)),
          ),
        ),
      );
    });

    test('a call that takes too long is a failure', () async {
      final port = SupabaseInvitationLinkPort.withCall(
        (_) => Future<dynamic>.delayed(const Duration(seconds: 1)),
        timeout: const Duration(milliseconds: 10),
      );
      await expectLater(port.tokenFor('p1'), throwsA(isA<Exception>()));
    });
  });
}
