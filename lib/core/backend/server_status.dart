import 'package:flutter/foundation.dart';

/// What the app knows about the server it is connected to (INF.1).
///
/// The S-12 settings screen shows it as one neutral line: "Server: connected
/// · `<community>`" or "Server: not reachable". It never carries a URL, a key
/// or an error message, so nothing sensitive can reach the screen.
@immutable
sealed class ServerStatus {
  const ServerStatus();
}

/// The server answered.
///
/// [communityName] is the signed-in user's community as stored on the server
/// (read through `get_my_session()` and `get_community_context()`). It is
/// null when the user has no approved community yet, or when it could not be
/// read; the line then says "connected" without a name.
final class ServerConnected extends ServerStatus {
  /// Creates the status.
  const ServerConnected({this.communityName});

  /// The community's name, or null when there is none to show.
  final String? communityName;

  @override
  bool operator ==(Object other) =>
      other is ServerConnected && other.communityName == communityName;

  @override
  int get hashCode => Object.hash(ServerConnected, communityName);
}

/// The server did not answer in time or the network is down. The app does
/// not fall back to the local backend (AC-INF1.6).
final class ServerNotReachable extends ServerStatus {
  /// Creates the status.
  const ServerNotReachable();

  @override
  bool operator ==(Object other) => other is ServerNotReachable;

  @override
  int get hashCode => (ServerNotReachable).hashCode;
}

/// Checks the connection to the server. Screens only know this interface;
/// the Supabase implementation lives in the composition root's wiring, so a
/// test passes a fake (INF1-2).
abstract interface class ServerStatusService {
  /// Checks the connection and, for a signed-in user, reads the community.
  ///
  /// Never throws: every failure is reported as [ServerNotReachable] (or as
  /// [ServerConnected] without a community when the server answered but the
  /// community could not be read). It always completes within a bounded time.
  Future<ServerStatus> check();
}
