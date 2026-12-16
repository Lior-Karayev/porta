import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/invitations/domain/invitation_token.dart';
import 'package:porta/features/invitations/domain/share_rules.dart';
import 'package:porta/features/permissions/domain/permission_status.dart';

void main() {
  group('invitation token (NFR-05, PD-F03-1)', () {
    test('is 32 random bytes written as base64url without padding', () {
      final token = generateInvitationToken();
      expect(token, hasLength(43));
      expect(RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token), isTrue);
      // 32 bytes need one "=" of padding in standard base64.
      expect(base64Url.decode('$token='), hasLength(invitationTokenBytes));
    });

    test('AC-05.6 10,000 tokens are all different', () {
      final tokens = {
        for (var i = 0; i < 10000; i++) generateInvitationToken(),
      };
      expect(tokens, hasLength(10000));
    });

    test(
      'known bytes give a known token and digest (test vector for Q-25)',
      () {
        final token = encodeInvitationToken(List<int>.generate(32, (i) => i));
        expect(token, 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8');
        expect(
          invitationTokenDigest(token),
          'ea866a757e4c38babfa8127cbe9a409d3e1f93a00ff1488ff735fcf917afffd0',
        );
      },
    );

    test('the digest is 64 hex characters and never contains the token', () {
      final token = generateInvitationToken();
      final digest = invitationTokenDigest(token);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(digest), isTrue);
      expect(digest.contains(token), isFalse);
      expect(invitationTokenDigest(token), digest);
    });

    test('a seeded generator repeats, so tests can predict a token', () {
      expect(
        generateInvitationToken(Random(7)),
        generateInvitationToken(Random(7)),
      );
    });

    test('the token is only in the # fragment of the link (FD-04.01)', () {
      final link = invitationLink('https://porta.example/i/', 'abc');
      expect(link, 'https://porta.example/i/#abc');
      final uri = Uri.parse(link);
      expect(uri.fragment, 'abc');
      expect(uri.query, isEmpty);
      expect(uri.path, '/i/');
    });
  });

  test('only active and scheduled permissions can be shared (S-04)', () {
    final shareable = [
      for (final status in PermissionStatus.values)
        if (canShareInvitation(status)) status,
    ];
    expect(shareable, [PermissionStatus.active, PermissionStatus.scheduled]);
  });
}
