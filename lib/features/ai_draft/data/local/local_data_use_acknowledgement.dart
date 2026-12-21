import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/data_use_acknowledgement.dart';

/// Keeps the data-use choice in `SharedPreferences`, one key per user.
///
/// The value is the notice version that was accepted. A user who accepted an
/// older version, or nobody, counts as "not accepted". The key holds no text
/// and no personal data beyond the user's own ID on their own device.
class LocalDataUseAcknowledgement implements DataUseAcknowledgement {
  /// Creates the store over [_storage].
  LocalDataUseAcknowledgement({required this._storage});

  final SharedPreferences _storage;

  /// The key of [userId]; public so tests can read what was written.
  static String keyFor(String userId) => 'porta.ai_draft.data_use.$userId';

  @override
  Future<bool> isAccepted(String userId) async =>
      _storage.getInt(keyFor(userId)) == dataUseNoticeVersion;

  @override
  Future<void> accept(String userId) async {
    await _storage.setInt(keyFor(userId), dataUseNoticeVersion);
  }
}
