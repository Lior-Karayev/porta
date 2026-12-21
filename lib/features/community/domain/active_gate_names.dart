import 'dart:async';

import 'gate_repository.dart';

/// The names of the active gates of the signed-in user's community, kept for
/// code that cannot wait for a read, such as the synchronous draft context of
/// P-F06 (`activeGateNames`).
///
/// [names] answers at once with what is known. A read starts in the
/// background when the user or the community changed, or when the answer is
/// older than [maxAge]; until it ends the answer is empty (drafting still
/// works: the resident then picks the gate). A failed read keeps nothing, so
/// the next [names] asks again.
class ActiveGateNames {
  /// Creates the cache.
  ///
  /// [userId] and [communityId] describe the signed-in user, or return null.
  /// [now] tells the time.
  ActiveGateNames({
    required this._gates,
    required this._userId,
    required this._communityId,
    required this._now,
    this.maxAge = const Duration(minutes: 2),
  });

  final GateRepository _gates;
  final String? Function() _userId;
  final String? Function() _communityId;
  final DateTime Function() _now;

  /// How long a read stays good.
  final Duration maxAge;

  String? _key;
  List<String> _names = const [];
  DateTime? _readAt;
  bool _reading = false;

  /// The known names for the current user and community; starts a read when
  /// they are missing or old. Empty when nobody is signed in.
  List<String> get names {
    final key = _currentKey();
    if (key == null) {
      _key = null;
      _names = const [];
      _readAt = null;
      return const [];
    }
    if (key != _key) {
      _key = key;
      _names = const [];
      _readAt = null;
    }
    final readAt = _readAt;
    if (readAt == null || _now().difference(readAt) >= maxAge) {
      unawaited(refresh());
    }
    return _names;
  }

  /// Reads the names now (for example right after sign-in). Never throws.
  Future<void> refresh() async {
    final key = _currentKey();
    final communityId = _communityId();
    if (key == null || communityId == null || _reading) return;
    _reading = true;
    try {
      final gates = await _gates.listActiveGates(communityId: communityId);
      // The user may have changed while the read ran.
      if (_currentKey() == key) {
        _key = key;
        _names = List.unmodifiable([for (final gate in gates) gate.name]);
        _readAt = _now();
      }
    } on Object {
      // Drafting works without names; the next call asks again.
    } finally {
      _reading = false;
    }
  }

  String? _currentKey() {
    final user = _userId();
    final community = _communityId();
    if (user == null || community == null) return null;
    return '$user/$community';
  }
}
