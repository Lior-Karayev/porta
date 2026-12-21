import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porta/core/backend/server_status.dart';
import 'package:porta/core/backend/supabase_server_status_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// No `TestWidgetsFlutterBinding` here: the binding replaces dart:io HTTP with
// a stub that answers 400, and these tests talk to a real loopback server.

// Assembled at run time so no key-shaped literal is committed (D-69).
final _key =
    'sb_'
    'publishable_'
    'testtesttesttest';

const _getContext = 'POST /rest/v1/rpc/get_community_context';

/// A tiny stand-in for the local stack: Auth health plus the two RPCs of
/// CONTRACTS.md §5.5, on a loopback port chosen by the OS.
class _FakeStack {
  _FakeStack._(this._server) {
    _server.listen(_handle);
  }

  static Future<_FakeStack> start() async =>
      _FakeStack._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;

  int healthStatus = 200;

  /// When set, the health endpoint answers 302 to this path (on this server).
  String? healthRedirectTo;
  String? redirectedApiKey;
  Object? mySession = <Object?>[];
  Object? communityContext = <Object?>[];
  int rpcStatus = 200;
  Object? rpcError;
  Duration rpcDelay = Duration.zero;
  final requests = <String>[];
  String? healthApiKey;

  String get url => 'http://127.0.0.1:${_server.port}';

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    requests.add('${request.method} $path');
    if (path == '/auth/v1/health') {
      healthApiKey = request.headers.value('apikey');
      final redirectTo = healthRedirectTo;
      if (redirectTo != null) {
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set('location', '$url$redirectTo');
      } else {
        request.response.statusCode = healthStatus;
      }
      await request.response.close();
      return;
    }
    if (path == '/redirected') {
      redirectedApiKey = request.headers.value('apikey');
      request.response.statusCode = 200;
      await request.response.close();
      return;
    }
    await utf8.decoder.bind(request).join();
    if (rpcDelay > Duration.zero) await Future<void>.delayed(rpcDelay);
    final Object? body;
    if (rpcStatus != 200) {
      request.response.statusCode = rpcStatus;
      body = rpcError;
    } else if (path.endsWith('/get_my_session')) {
      body = mySession;
    } else if (path.endsWith('/get_community_context')) {
      body = communityContext;
    } else {
      request.response.statusCode = 404;
      body = null;
    }
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(body));
    await request.response.close();
  }

  Future<void> stop() => _server.close(force: true);
}

/// Puts a signed-in session into [client], without any request.
Future<void> _signIn(SupabaseClient client) {
  String segment(Object? json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final jwt =
      '${segment({'alg': 'HS256'})}.'
      '${segment({'sub': 'u1', 'role': 'authenticated', 'exp': 4102444800})}.'
      'sig';
  return client.auth.setInitialSession(
    jsonEncode({
      'access_token': jwt,
      'refresh_token': 'refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': 'u1',
        'aud': 'authenticated',
        'app_metadata': <String, Object?>{},
        'user_metadata': <String, Object?>{},
        'created_at': '2026-12-01T00:00:00Z',
      },
    }),
  );
}

void main() {
  late _FakeStack stack;
  late SupabaseClient client;
  late SupabaseServerStatusService service;

  setUp(() async {
    stack = await _FakeStack.start();
    client = SupabaseClient(stack.url, _key);
    service = SupabaseServerStatusService(
      client: client,
      url: stack.url,
      publishableKey: _key,
      timeout: const Duration(seconds: 2),
    );
  });

  tearDown(() async {
    await client.dispose();
    await stack.stop();
  });

  test(
    'not signed in: connected with no community; health only, key sent',
    () async {
      expect(await service.check(), const ServerConnected());
      expect(stack.requests, ['GET /auth/v1/health']);
      expect(stack.healthApiKey, _key);
    },
  );

  test('signed in: the community comes from get_my_session and '
      'get_community_context (AC-INF1.2)', () async {
    await _signIn(client);
    stack.mySession = [
      {
        'user_id': 'u1',
        'full_name': 'Dana',
        'community_id': 'c1',
        'role': 'RESIDENT',
        'membership_status': 'APPROVED',
      },
    ];
    stack.communityContext = [
      {'id': 'c1', 'name': 'Park Residence', 'time_zone': 'Asia/Jerusalem'},
    ];
    expect(
      await service.check(),
      const ServerConnected(communityName: 'Park Residence'),
    );
    expect(stack.requests, [
      'GET /auth/v1/health',
      'POST /rest/v1/rpc/get_my_session',
      _getContext,
    ]);
  });

  test('a name is shown as stored, including Hebrew', () async {
    await _signIn(client);
    stack.mySession = [
      {'community_id': 'c1', 'membership_status': 'APPROVED'},
    ];
    stack.communityContext = [
      {'id': 'c1', 'name': 'קהילת הפארק'},
    ];
    expect(
      await service.check(),
      const ServerConnected(communityName: 'קהילת הפארק'),
    );
  });

  test('zero rows from get_my_session: connected, no community', () async {
    await _signIn(client);
    stack.mySession = <Object?>[];
    expect(await service.check(), const ServerConnected());
    expect(stack.requests, isNot(contains(_getContext)));
  });

  test(
    'membership NONE (community_id null): connected, no context read',
    () async {
      await _signIn(client);
      stack.mySession = [
        {
          'user_id': 'u1',
          'community_id': null,
          'role': null,
          'membership_status': 'NONE',
        },
      ];
      expect(await service.check(), const ServerConnected());
      expect(stack.requests, isNot(contains(_getContext)));
    },
  );

  test(
    'permission-not-allowed from the server: connected, no community',
    () async {
      await _signIn(client);
      stack.rpcStatus = 400;
      stack.rpcError = {'code': 'P0001', 'message': 'permission-not-allowed'};
      expect(await service.check(), const ServerConnected());
    },
  );

  test('health answers with an error status: not reachable', () async {
    stack.healthStatus = 503;
    expect(await service.check(), const ServerNotReachable());
    expect(stack.requests, ['GET /auth/v1/health']);
  });

  test('nothing listens: not reachable, nothing thrown (AC-INF1.6)', () async {
    await stack.stop();
    expect(await service.check(), const ServerNotReachable());
  });

  test('a slow community read counts as not reachable', () async {
    await _signIn(client);
    stack.mySession = [
      {'community_id': 'c1'},
    ];
    stack.rpcDelay = const Duration(seconds: 2);
    final slow = SupabaseServerStatusService(
      client: client,
      url: stack.url,
      publishableKey: _key,
      timeout: const Duration(milliseconds: 300),
    );
    expect(await slow.check(), const ServerNotReachable());
  });

  test(
    'a URL with a trailing slash still reaches the health endpoint',
    () async {
      final withSlash = SupabaseServerStatusService(
        client: client,
        url: '${stack.url}/',
        publishableKey: _key,
      );
      expect(await withSlash.check(), const ServerConnected());
      expect(stack.requests, ['GET /auth/v1/health']);
    },
  );

  test('a redirect is not followed: the key goes nowhere else and the answer '
      'is "not reachable" (QA133-05)', () async {
    stack.healthRedirectTo = '/redirected';
    expect(await service.check(), const ServerNotReachable());
    expect(stack.requests, ['GET /auth/v1/health']);
    expect(stack.redirectedApiKey, isNull);
  });

  test('only a 2xx answer counts', () async {
    for (final status in [301, 304, 400, 404, 500]) {
      stack.healthStatus = status;
      expect(
        await service.check(),
        const ServerNotReachable(),
        reason: '$status',
      );
    }
    stack.healthStatus = 204;
    expect(await service.check(), const ServerConnected());
  });

  test('an injected probe is used instead of the network', () async {
    Uri? seen;
    final fake = SupabaseServerStatusService(
      client: client,
      url: 'http://127.0.0.1:1',
      publishableKey: _key,
      probe:
          ({
            required healthUrl,
            required publishableKey,
            required timeout,
          }) async {
            seen = healthUrl;
            return true;
          },
    );
    expect(await fake.check(), const ServerConnected());
    expect(seen.toString(), 'http://127.0.0.1:1/auth/v1/health');
  });

  test(
    'the health probe reports false, never throws, when unreachable',
    () async {
      expect(
        await probeAuthHealth(
          healthUrl: Uri.parse('http://127.0.0.1:1/auth/v1/health'),
          publishableKey: _key,
          timeout: const Duration(seconds: 1),
        ),
        isFalse,
      );
    },
  );
}
