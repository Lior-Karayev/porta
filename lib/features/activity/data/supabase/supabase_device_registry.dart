import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/device_registry.dart';

/// [DeviceRegistry] over `register_device()` and `unregister_device()`
/// (CONTRACTS §18.7).
class SupabaseDeviceRegistry implements DeviceRegistry {
  /// Creates the registry over the app's one [client].
  SupabaseDeviceRegistry(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 8),
  }) : this.withCall(
         (function, params) => client.rpc<dynamic>(function, params: params),
         timeout: timeout,
       );

  /// Creates the registry over [call], which performs one server function with
  /// its parameters; a test passes a fake instead of a client.
  const SupabaseDeviceRegistry.withCall(
    this._call, {
    this.timeout = const Duration(seconds: 8),
  });

  final Future<dynamic> Function(String function, Map<String, dynamic> params)
  _call;

  /// How long a call may take before it counts as a failure.
  final Duration timeout;

  @override
  Future<void> register(String id) =>
      _run('register_device', {'p_push_token': id, 'p_platform': 'ANDROID'});

  @override
  Future<void> unregister(String id) =>
      _run('unregister_device', {'p_push_token': id});

  Future<void> _run(String function, Map<String, dynamic> params) async {
    try {
      await _call(function, params).timeout(timeout);
    } on PostgrestException catch (error) {
      // A registered refusal is SQLSTATE P0001 with the code as the message
      // (CONTRACTS §7.1).
      if (error.code == 'P0001' && error.message == 'permission-not-allowed') {
        throw const DeviceNotAllowedFailure();
      }
      throw DeviceRegistryUnavailableFailure(
        detail: 'PostgrestException ${error.code}',
      );
    } on Object catch (error) {
      // Only the type: an error text can repeat the phone's ID.
      throw DeviceRegistryUnavailableFailure(detail: '${error.runtimeType}');
    }
  }
}
