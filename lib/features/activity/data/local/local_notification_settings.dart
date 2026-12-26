import 'package:shared_preferences/shared_preferences.dart';

import '../../../auth/domain/app_user.dart';
import '../../domain/notification_settings.dart';
import '../../domain/notification_settings_failure.dart';

/// **Demo-only** [NotificationSettings] kept in the app's private storage,
/// one value per resident (P-F05 §11, D-53). The Supabase build uses
/// `SupabaseNotificationSettings`. Like the server, it has no switch for a user
/// without an approved membership (P-F05.4 §8 rule 6).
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
    return _storage.getBool(_key(_approvedUserId())) ?? true;
  }

  @override
  Future<void> setAllEntries(bool on) async {
    final userId = _approvedUserId();
    final bool saved;
    try {
      saved = await _storage.setBool(_key(userId), on);
    } on Object catch (e) {
      throw NotificationSettingsUnavailableFailure(detail: '${e.runtimeType}');
    }
    if (!saved) {
      throw const NotificationSettingsUnavailableFailure(
        detail: 'setBool false',
      );
    }
  }

  String _approvedUserId() {
    final user = _currentUser();
    if (user == null || user.membershipStatus != MembershipStatus.approved) {
      throw const NotificationSettingsNotAllowedFailure();
    }
    return user.id;
  }
}
