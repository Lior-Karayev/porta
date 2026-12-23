import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../connectivity/connectivity_monitor.dart';
import 'server_status.dart';

/// Asks the Auth health endpoint whether the server answers.
///
/// Returns true for an HTTP 2xx answer, false for anything else, including a
/// redirect and a network failure. It never throws. Injected into
/// [SupabaseServerStatusService] so tests need no network.
typedef HealthProbe = Future<bool> Function({
  required Uri healthUrl,
  required String publishableKey,
  required Duration timeout,
});

/// The real [HealthProbe]: `GET <url>/auth/v1/health` with the publishable
/// key. It uses `dart:io` so the project needs no direct `http` dependency
/// (AC-13.15 (c)). The key goes only into the request header, never into a
/// message or log. It never follows a redirect, so the key is not sent to
/// another host (QA133-05).
Future<bool> probeAuthHealth({
  required Uri healthUrl,
  required String publishableKey,
  required Duration timeout,
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(healthUrl).timeout(timeout);
    request.followRedirects = false;
    request.headers.set('apikey', publishableKey);
    final response = await request.close().timeout(timeout);
    await response.drain<void>().timeout(timeout);
    return response.statusCode >= 200 && response.statusCode < 300;
  } on Object {
    return false;
  } finally {
    client.close(force: true);
  }
}

/// [ServerStatusService] backed by the Supabase client (INF.1).
///
/// 1. It calls the Auth health endpoint with the publishable key. No sign-in
///    and no database object are needed (INF1-4, D-67 SB-18).
/// 2. If the server answered and a user is signed in, it reads the community
///    through `get_my_session()` and `get_community_context()` (CONTRACTS.md
///    §5.5). A user without an approved membership has no community: the
///    result is "connected" without a name.
///
/// Every step has a timeout, so the answer is bounded and nothing throws to
/// the screen (AC-INF1.6).
class SupabaseServerStatusService implements ServerStatusService {
  /// Creates the service for [client], which was created from [url] and
  /// [publishableKey] by the composition root.
  SupabaseServerStatusService({
    required this._client,
    required this._url,
    required this._publishableKey,
    this._probe = probeAuthHealth,
    this.timeout = const Duration(seconds: 5),
  });

  final SupabaseClient _client;
  final String _url;
  final String _publishableKey;
  final HealthProbe _probe;

  /// How long each step may take before the server counts as not reachable.
  final Duration timeout;

  @override
  Future<ServerStatus> check() async {
    final reachable = await _probe(
      healthUrl: _healthUrl(),
      publishableKey: _publishableKey,
      timeout: timeout,
    );
    if (!reachable) return const ServerNotReachable();
    if (_client.auth.currentSession == null) return const ServerConnected();
    try {
      return ServerConnected(communityName: await _readCommunityName());
    } on PostgrestException {
      // The server answered but refused or failed the read, for example
      // `permission-not-allowed` for a user without an approved membership.
      return const ServerConnected();
    } on Object {
      // Timeout or network failure while reading: the server went away.
      return const ServerNotReachable();
    }
  }

  Uri _healthUrl() => authHealthUrl(_url);

  /// The community's name, or null when the user has none.
  ///
  /// `get_my_session()` returns an array of at most one row; zero rows or a
  /// null `community_id` means no community (CONTRACTS.md §5.5).
  Future<String?> _readCommunityName() async {
    final session = _firstRow(
      await _client.rpc<dynamic>('get_my_session').timeout(timeout),
    );
    if (session == null || session['community_id'] == null) return null;
    final context = _firstRow(
      await _client.rpc<dynamic>('get_community_context').timeout(timeout),
    );
    final name = context?['name'];
    return name is String && name.isNotEmpty ? name : null;
  }

  static Map<String, dynamic>? _firstRow(Object? data) {
    final Object? row = data is List
        ? (data.isEmpty ? null : data.first)
        : data;
    return row is Map<String, dynamic> ? row : null;
  }
}

/// The Auth health URL of the project at [url] (`<url>/auth/v1/health`), the
/// one cheap request that needs no session.
Uri authHealthUrl(String url) {
  final base = Uri.parse(url);
  final path = base.path.endsWith('/')
      ? base.path.substring(0, base.path.length - 1)
      : base.path;
  return base.replace(path: '$path/auth/v1/health');
}

/// The [ConnectivityProbe] of the Supabase backend: the Auth health request
/// of [SupabaseServerStatusService], with the publishable key only (D-69).
ConnectivityProbe supabaseConnectivityProbe({
  required String url,
  required String publishableKey,
  HealthProbe probe = probeAuthHealth,
  Duration timeout = const Duration(seconds: 5),
}) =>
    () => probe(
      healthUrl: authHealthUrl(url),
      publishableKey: publishableKey,
      timeout: timeout,
    );
