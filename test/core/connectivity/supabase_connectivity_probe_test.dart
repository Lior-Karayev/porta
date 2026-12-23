import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/backend/supabase_server_status_service.dart';

void main() {
  test('the health URL is the Auth health endpoint, with or without a '
      'trailing slash', () {
    expect(
      authHealthUrl('http://127.0.0.1:54321').toString(),
      'http://127.0.0.1:54321/auth/v1/health',
    );
    expect(
      authHealthUrl('https://abc.supabase.co/').toString(),
      'https://abc.supabase.co/auth/v1/health',
    );
  });

  test('the probe asks that URL with the publishable key and the timeout, and '
      'returns the answer', () async {
    Uri? asked;
    String? key;
    Duration? limit;
    final probe = supabaseConnectivityProbe(
      url: 'https://abc.supabase.co',
      publishableKey: 'sb_publishable_testtesttest',
      timeout: const Duration(seconds: 3),
      probe:
          ({
            required healthUrl,
            required publishableKey,
            required timeout,
          }) async {
            asked = healthUrl;
            key = publishableKey;
            limit = timeout;
            return false;
          },
    );
    expect(await probe(), isFalse);
    expect(asked.toString(), 'https://abc.supabase.co/auth/v1/health');
    expect(key, 'sb_publishable_testtesttest');
    expect(limit, const Duration(seconds: 3));
  });
}
