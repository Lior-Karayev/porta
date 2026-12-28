import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/config/loopback_host.dart';
import 'package:porta/features/invitations/data/supabase/supabase_invitation_link_port.dart';
import 'package:porta/features/invitations/data/supabase/supabase_invitation_repository.dart';
import 'package:porta/features/invitations/domain/invitation_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integration test against the **local Supabase stack** (P-F03.2, #95): a
/// permission created with P-F02.2's `create_one_time_permission()` has one
/// invitation link, which its owner reads through the app's own adapter. It
/// runs only with these environment variables set; without them every test is
/// skipped:
///
/// - `PORTA_IT_SUPABASE_URL`: the loopback URL, for example
///   `http://127.0.0.1:54321`
/// - `PORTA_IT_PUBLISHABLE_KEY`: the local stack's publishable key
///
/// The accounts, the gate and the test-only password are the local seed's
/// (CONTRACTS.md §5.8). Every run adds a few permissions of the seeded
/// resident; `supabase db reset` removes them.
///
/// The create call goes straight to the server function, because the app's
/// adapter for permissions is #87. A failed check never prints a real token.
String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

const _seedPassword = 'Porta-Demo-2026!';
const _mainGateId = '5eed0002-0000-4000-8000-000000000001';
const _baseUrl = 'https://guest.example/i/';

void main() {
  final url = _env('PORTA_IT_SUPABASE_URL');
  final key = _env('PORTA_IT_PUBLISHABLE_KEY');
  final configured = url != null && key != null;
  final skip = configured
      ? null
      : 'local stack not configured (set PORTA_IT_SUPABASE_URL and '
            'PORTA_IT_PUBLISHABLE_KEY; P-F03.2)';

  // The seed password must never reach another project.
  setUpAll(() {
    if (configured && !isLoopbackHost(Uri.parse(url).host)) {
      throw StateError('PORTA_IT_SUPABASE_URL must be the local stack');
    }
  });

  /// Signs in as [email] on a new client, as on a new device.
  Future<SupabaseClient> deviceOf(String email) async {
    final client = SupabaseClient(url!, key!);
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: email, password: _seedPassword);
    return client;
  }

  Future<SupabaseClient> resident() => deviceOf('resident@demo.porta.test');

  SupabaseInvitationRepository linksOf(
    SupabaseClient client, {
    String? baseUrl = _baseUrl,
  }) => SupabaseInvitationRepository(
    port: SupabaseInvitationLinkPort(client),
    inviteBaseUrl: baseUrl,
  );

  /// A new request ID: 32 lower-case hexadecimal characters.
  String newRequestId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// Creates a permission for two hours from [from] and returns its ID.
  Future<String> createPermission(
    SupabaseClient client, {
    required String requestId,
    required DateTime from,
  }) async {
    final view = await client.rpc<Map<String, dynamic>>(
      'create_one_time_permission',
      params: {
        'p_create_request_id': requestId,
        'p_guest_name': 'דנה לוי',
        'p_gate_id': _mainGateId,
        'p_valid_from': from.toIso8601String(),
        'p_valid_until': from.add(const Duration(hours: 2)).toIso8601String(),
        'p_max_openings': 2,
        'p_notify_on_entry': true,
        'p_created_via': 'FORM',
        'p_from_draft': false,
      },
    );
    return view['id'] as String;
  }

  test('a new permission has a link at once, and its owner reads the same '
      'link on a second device (AC-05.14)', () async {
    final phone = await resident();
    final id = await createPermission(
      phone,
      requestId: newRequestId(),
      from: DateTime.now().toUtc(),
    );
    final link = await linksOf(phone).linkFor(id);
    expect(
      RegExp(r'^https://guest\.example/i/#[A-Za-z0-9_-]{43}$').hasMatch(link),
      isTrue,
      reason: 'the address of the guest page and a D-64 token after the #',
    );
    final second = await linksOf(await resident()).linkFor(id);
    expect(second == link, isTrue, reason: 'the same link on both devices');
  }, skip: skip);

  test('saving again with the same request ID keeps the permission and its '
      'link; another permission has another link (FR-16)', () async {
    final client = await resident();
    final from = DateTime.now().toUtc();
    final requestId = newRequestId();
    final first = await createPermission(
      client,
      requestId: requestId,
      from: from,
    );
    final link = await linksOf(client).linkFor(first);
    final repeated = await createPermission(
      client,
      requestId: requestId,
      from: from,
    );
    expect(repeated, first);
    expect(await linksOf(client).linkFor(first) == link, isTrue);

    final other = await createPermission(
      client,
      requestId: newRequestId(),
      from: from,
    );
    expect(other, isNot(first));
    expect(await linksOf(client).linkFor(other) == link, isFalse);
  }, skip: skip);

  test('nobody else gets the link, and a permission that does not exist is '
      'answered the same way (FR-15)', () async {
    final owner = await resident();
    final id = await createPermission(
      owner,
      requestId: newRequestId(),
      from: DateTime.now().toUtc(),
    );
    final refused = throwsA(isA<InvitationNotOwnerFailure>());
    for (final email in [
      'admin@demo.porta.test',
      'pending@demo.porta.test',
      'none@demo.porta.test',
    ]) {
      final links = linksOf(await deviceOf(email));
      await expectLater(links.linkFor(id), refused, reason: email);
    }
    await expectLater(
      linksOf(owner).linkFor('00000000-0000-4000-8000-0000000000ff'),
      refused,
    );
    // Signed out: the server function is not even callable.
    final guest = SupabaseClient(url!, key!);
    addTearDown(guest.dispose);
    await expectLater(
      linksOf(guest).linkFor(id),
      throwsA(isA<InvitationUnavailableFailure>()),
    );
    // Nor can the owner read the table behind the function.
    await expectLater(
      owner.from('invitations').select(),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', '42501')),
    );
  }, skip: skip);
}
