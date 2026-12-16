import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/domain/app_user.dart';
import '../../domain/access_event_failure.dart';
import '../../domain/notification_settings.dart';

/// **Demo-only** [NotificationSettings] kept in the app's private storage,
/// one value per resident (P-F05 §11, D-53). On the server, the switch is
/// stored where P-F04's sender can read it (PD-F05-4).
class LocalNotificationSettings implements NotificationSettings {
  /// Creates the settings. [currentUser] returns the signed-in user, or null.
  LocalNotificationSettings({
    required this._storage,
    required this._currentUser,
  });

  final SharedPreferences _storage;
  final AppUser? Function() _currentUser;

  static String _key(String userId) => 'porta.notifications.allEntries.$userId';

  @override
  Future<bool> allEntriesOn() async {
    final user = _currentUser();
    if (user == null) return true;
    return _storage.getBool(_key(user.id)) ?? true;
  }

  @override
  Future<void> setAllEntries(bool on) async {
    final user = _currentUser();
    if (user == null) throw const AccessEventsNotAllowedFailure();
    final bool saved;
    try {
      saved = await _storage.setBool(_key(user.id), on);
    } on Object catch (e) {
      throw AccessEventsUnavailableFailure(detail: e.runtimeType.toString());
    }
    if (!saved) {
      throw const AccessEventsUnavailableFailure(detail: 'setBool false');
    }
  }
}
