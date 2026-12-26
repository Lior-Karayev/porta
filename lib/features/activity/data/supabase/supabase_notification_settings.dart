import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/notification_settings.dart';
import '../../domain/notification_settings_failure.dart';

/// The global entry-notification switch on the server (P-F05.4 §11), through
/// `get_entry_notifications()` and `set_entry_notifications(p_on)`.
///
/// The server finds the caller from the session, so no user id is sent and
/// nobody can read or change another resident's switch.
class SupabaseNotificationSettings implements NotificationSettings {
  /// Creates the settings over the app's one [client].
  SupabaseNotificationSettings(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         (function, params) => client.rpc<dynamic>(function, params: params),
         timeout: timeout,
       );

  /// Creates the settings over [call], which performs one server function with
  /// its parameters; a test passes a fake instead of a client.
  const SupabaseNotificationSettings.withCall(
    this._call, {
    this.timeout = const Duration(seconds: 8),
  });

  final Future<dynamic> Function(String function, Map<String, dynamic>? params)
  _call;

  /// How long a call may take before it counts as a failure.
  final Duration timeout;

  @override
  Future<bool> allEntriesOn() => _ask('get_entry_notifications');

  @override
  Future<void> setAllEntries(bool on) async {
    final stored = await _ask('set_entry_notifications', {'p_on': on});
    if (stored != on) {
      throw const NotificationSettingsUnavailableFailure(
        detail: 'another value was stored',
      );
    }
  }

  /// Calls [function] and returns its answer, which is always a boolean.
  Future<bool> _ask(String function, [Map<String, dynamic>? params]) async {
    try {
      final dynamic answer = await _call(function, params).timeout(timeout);
      if (answer is bool) return answer;
      throw const FormatException('expected a boolean');
    } on PostgrestException catch (error) {
      // A registered refusal is SQLSTATE P0001 with the code as the message
      // (CONTRACTS.md §7.1). Anything else is an unknown server error.
      if (error.code == 'P0001' && error.message == 'permission-not-allowed') {
        throw const NotificationSettingsNotAllowedFailure();
      }
      throw NotificationSettingsUnavailableFailure(
        detail: 'PostgrestException ${error.code}',
      );
    } on Object catch (error) {
      // Only the type: an error text can repeat data of the profile.
      throw NotificationSettingsUnavailableFailure(
        detail: '${error.runtimeType}',
      );
    }
  }
}
