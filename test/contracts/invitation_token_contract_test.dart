// Shared contract test for the invitation token and its digest (Q-25 / D-64).
//
// It checks the existing Dart functions of P-F03 against the shared vectors in
// test/fixtures/invitation_token_vectors.json. The SQL helper pair is checked
// against the same vectors by supabase/tests/database/90_invitation_token_contract_test.sql.
// It only imports the feature's functions; no feature file is edited.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/features/invitations/domain/invitation_token.dart';

const _fixturePath = 'test/fixtures/invitation_token_vectors.json';
const _sqlTestPath =
    'supabase/tests/database/90_invitation_token_contract_test.sql';

/// The digest of the raw bytes of the D-64 vector. It is wrong by contract.
const _wrongRawBytesDigestPrefix = '630dcd29';

List<int> _bytesFromHex(String hex) => [
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

void main() {
  final fixture =
      jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  final linkBase = fixture['linkBase'] as String;
  final vectors = (fixture['vectors'] as List).cast<Map<String, dynamic>>();

  test('the fixture holds the D-64 vector exactly', () {
    final d64 = vectors.firstWhere((v) => v['name'] == 'd64_32_bytes');
    expect(
      d64['bytes_hex'],
      '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
    );
    expect(d64['token'], 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8');
    expect(
      d64['digest'],
      'ea866a757e4c38babfa8127cbe9a409d3e1f93a00ff1488ff735fcf917afffd0',
    );
    expect(
      vectors.map((v) => _bytesFromHex(v['bytes_hex'] as String).length),
      containsAll([31, 32, 57]),
    );
  });

  group('invitation token contract (D-64)', () {
    for (final v in vectors) {
      final name = v['name'] as String;
      final bytes = _bytesFromHex(v['bytes_hex'] as String);
      final token = v['token'] as String;
      final digest = v['digest'] as String;

      group(name, () {
        test('encodeInvitationToken gives base64url without padding', () {
          final encoded = encodeInvitationToken(bytes);
          expect(encoded, token);
          expect(encoded, isNot(contains('=')));
          expect(encoded, isNot(contains('+')));
          expect(encoded, isNot(contains('/')));
          expect(encoded, isNot(contains('\n')));
          expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(encoded), isTrue);
        });

        test('the token length is ceil(bytes * 8 / 6)', () {
          expect(token, hasLength((bytes.length * 8 / 6).ceil()));
        });

        test('invitationTokenDigest is SHA-256 of the token text', () {
          expect(invitationTokenDigest(token), digest);
          expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(digest), isTrue);
        });

        test('the link keeps the token in the mandatory # fragment', () {
          final link = invitationLink(linkBase, token);
          expect(link, contains('/i/#'));
          expect(link, '$linkBase#$token');
          final uri = Uri.parse(link);
          expect(uri.fragment, token);
          expect(uri.query, isEmpty);
          expect(uri.path, '/i/');
        });
      });
    }

    test('32 random bytes always give a 43 character token', () {
      final d64 = vectors.firstWhere((v) => v['name'] == 'd64_32_bytes');
      final bytes = _bytesFromHex(d64['bytes_hex'] as String);
      expect(bytes, hasLength(invitationTokenBytes));
      expect(encodeInvitationToken(bytes), hasLength(43));
      expect(generateInvitationToken(), hasLength(43));
    });

    test('the digest is not the hash of the raw bytes', () {
      final d64 = vectors.firstWhere((v) => v['name'] == 'd64_32_bytes');
      expect(
        invitationTokenDigest(d64['token'] as String),
        isNot(startsWith(_wrongRawBytesDigestPrefix)),
      );
    });
  });

  test('the pgTAP contract test uses the same literals as the fixture', () {
    // The SQL runner cannot read this JSON file inside the database container,
    // so it carries the same literal values. This guard fails if they drift.
    final sql = File(_sqlTestPath).readAsStringSync();
    for (final v in vectors) {
      for (final key in ['bytes_hex', 'token', 'digest']) {
        expect(
          sql,
          contains(v[key] as String),
          reason: '$_sqlTestPath lacks ${v['name']}.$key from the fixture',
        );
      }
    }
  });
}
