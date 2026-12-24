import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/time/clock.dart';
import '../../domain/ai_availability.dart';
import '../../domain/draft_result.dart';
import '../../domain/remote_draft_engine.dart';

/// Remembers the last refusal of `ai-draft` per signed-in user on this device
/// (P-F06.3, F063-8), so that no request is made while it lasts.
///
/// As a [RemoteDraftPolicy] it wraps another policy: that one is asked first,
/// and only if it allows a request does the memory answer. A cap is
/// remembered until the next midnight in Asia/Jerusalem, AI being switched
/// off for [switchedOffMemory]. The memory only avoids a request; it never
/// allows one (AC-13.56).
class AiAvailabilityMemory implements RemoteDraftPolicy, AiAvailability {
  /// Creates the memory over [_storage], in front of [_policy].
  AiAvailabilityMemory({
    required this._policy,
    required this._storage,
    required this._clock,
    required this._currentUserId,
  });

  /// How long "AI is switched off" is remembered: the switch can be turned on
  /// again at any moment (Q-F063-3).
  static const Duration switchedOffMemory = Duration(minutes: 15);

  static const String _capZone = 'Asia/Jerusalem';

  final RemoteDraftPolicy _policy;
  final SharedPreferences _storage;
  final Clock _clock;
  final String? Function() _currentUserId;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// The key of [userId]; public so tests can read what was written.
  static String keyFor(String userId) => 'porta.ai_draft.refusal.$userId';

  @override
  Stream<void> get changes => _changes.stream;

  @override
  AiUnavailableReason? get rememberedRefusal {
    final userId = _currentUserId();
    if (userId == null) return null;
    try {
      // Stored as "<reason name>|<end of the memory, UTC>".
      final parts = _storage.getString(keyFor(userId))?.split('|');
      if (parts == null || parts.length != 2) return null;
      final until = DateTime.parse(parts[1]);
      if (!_clock.now().isBefore(until)) return null;
      return rememberedRefusalReasons.where((r) => r.name == parts[0]).single;
    } on Object {
      // What cannot be read is not remembered: the server decides again.
      return null;
    }
  }

  @override
  Future<AiUnavailableReason?> reasonToSkipRemote() async =>
      await _policy.reasonToSkipRemote() ?? rememberedRefusal;

  /// Remembers that [userId] was refused for [reason]. A reason outside
  /// [rememberedRefusalReasons] is ignored. A storage failure is ignored too:
  /// the next request then asks the server again.
  Future<void> remember(String userId, AiUnavailableReason reason) async {
    if (!rememberedRefusalReasons.contains(reason)) return;
    final now = _clock.now();
    final until = reason == AiUnavailableReason.providerChanged
        ? now.add(switchedOffMemory)
        : _nextCapReset(now);
    try {
      await _storage.setString(
        keyFor(userId),
        '${reason.name}|${until.toUtc().toIso8601String()}',
      );
    } on Object {
      return;
    }
    _changes.add(null);
  }

  /// Drops what is remembered about [userId], for sign-out.
  Future<void> forget(String userId) async {
    await _storage.remove(keyFor(userId));
    _changes.add(null);
  }

  /// The next midnight in [_capZone] after [now]: the day boundary of the
  /// server's caps.
  static DateTime _nextCapReset(DateTime now) {
    if (tz.timeZoneDatabase.locations.isEmpty) tz_data.initializeTimeZones();
    final zone = tz.getLocation(_capZone);
    final local = tz.TZDateTime.from(now, zone);
    return tz.TZDateTime(zone, local.year, local.month, local.day + 1).toUtc();
  }
}
