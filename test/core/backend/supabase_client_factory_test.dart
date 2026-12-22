// The real factory wires the secure stores into the SDK (RQA-A-01, #162):
// after `initializeSupabaseClient` a session that an earlier build left in
// SharedPreferences is in secure storage and gone from SharedPreferences.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/backend/supabase_client_factory.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Assembled at run time so no key-shaped literal is committed (D-69).
final _key =
    'sb_'
    'publishable_'
    'testtesttesttest';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
const _sessionKey = 'sb-abc-auth-token';
const _session =
    '{"access_token":"a.b.c","refresh_token":"REFRESH","expires_in":3600,'
    '"token_type":"bearer","user":{"id":"u","aud":"authenticated",'
    '"app_metadata":{},"user_metadata":{},"created_at":"2026-12-22T00:00:00Z"}}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the session of an earlier build moves from SharedPreferences to '
      'secure storage when the client is created', () async {
    final secure = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          final args = (call.arguments as Map?)?.cast<String, Object?>() ?? {};
          final key = args['key'] as String?;
          switch (call.method) {
            case 'write':
              secure[key!] = args['value']! as String;
              return null;
            case 'read':
              return secure[key];
            case 'delete':
              secure.remove(key);
              return null;
            case 'containsKey':
              return secure.containsKey(key);
            case 'readAll':
              return Map<String, String>.of(secure);
            default:
              return null;
          }
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, null),
    );
    SharedPreferences.setMockInitialValues({
      _sessionKey: _session,
      'supabase.auth.token-code-verifier': 'old-verifier',
      // A session of another host (a development build against a local stack).
      'sb-127-auth-token': 'LOCAL-STACK-SESSION',
      'porta.drafts.user-a': 'drafts',
    });

    final client = await initializeSupabaseClient(
      url: 'https://abc.supabase.co',
      publishableKey: _key,
    );
    addTearDown(client.dispose);

    // The SDK may rewrite the session once it loads it; what matters is where
    // it lives.
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    expect(preferences.containsKey(_sessionKey), isFalse);
    expect(preferences.containsKey('sb-127-auth-token'), isFalse);
    expect(
      preferences.containsKey('supabase.auth.token-code-verifier'),
      isFalse,
    );
    expect(preferences.getString('porta.drafts.user-a'), 'drafts');
    expect(secure[_sessionKey], isNotNull);
    expect(secure[_sessionKey], contains('REFRESH'));

    // A NEW PKCE verifier goes to secure storage too, not to SharedPreferences
    // (PR169-02). Building a sign-in URL starts a PKCE flow and makes no
    // request. Without `pkceAsyncStorage: pkce` in the factory the SDK would
    // fall back to SharedPreferences and this would fail.
    await client.auth.getOAuthSignInUrl(provider: OAuthProvider.google);
    const verifierKey = 'porta.supabase.pkce.supabase.auth.token-code-verifier';
    expect(secure[verifierKey], isNotNull, reason: 'the verifier is stored');
    await preferences.reload();
    expect(
      preferences.getKeys().where((k) => k.contains('code-verifier')),
      isEmpty,
      reason: 'no verifier in SharedPreferences',
    );
  });
}
