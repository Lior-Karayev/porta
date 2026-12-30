import '../../../core/errors/app_failure.dart';

/// The server's list of phones that get entry pushes (E-09, P-F05.3 §11).
///
/// The server finds the caller from the session; no user ID is sent. Both
/// calls may fail with a [DeviceRegistryFailure].
abstract interface class DeviceRegistry {
  /// Registers the phone [id] for the signed-in resident. A phone that
  /// belonged to another account moves to the caller.
  Future<void> register(String id);

  /// Deletes the caller's own phone [id]. Nothing happens when there is none.
  Future<void> unregister(String id);
}

/// An expected failure from [DeviceRegistry].
///
/// The class is `sealed`, so a `switch` over a failure must handle every case.
sealed class DeviceRegistryFailure extends AppFailure {
  /// Creates the failure with a stable [code].
  const DeviceRegistryFailure(super.code, {super.detail});
}

/// The caller may not register a phone, for example because their membership
/// is not approved. Trying again does not help until that changes.
final class DeviceNotAllowedFailure extends DeviceRegistryFailure {
  /// Creates the failure.
  const DeviceNotAllowedFailure() : super('device-not-allowed');
}

/// The server gave no usable answer. It is not known whether the change was
/// stored.
final class DeviceRegistryUnavailableFailure extends DeviceRegistryFailure {
  /// Creates the failure; [detail] is for developers only and never holds the
  /// phone's ID.
  const DeviceRegistryUnavailableFailure({super.detail})
    : super('device-registry-unavailable');
}
