import '../../../core/errors/app_failure.dart';

/// An expected failure from `NotificationSettings` (P-F05.4 §11).
///
/// The class is `sealed`, so a `switch` over a failure must handle every
/// case.
sealed class NotificationSettingsFailure extends AppFailure {
  /// Creates the failure with a stable [code].
  const NotificationSettingsFailure(super.code, {super.detail});
}

/// The caller has no approved membership, so there is no switch for them.
/// Trying again does not help.
final class NotificationSettingsNotAllowedFailure
    extends NotificationSettingsFailure {
  /// Creates the failure.
  const NotificationSettingsNotAllowedFailure()
    : super('notification-settings-not-allowed');
}

/// The value cannot be read or saved right now (offline or a server error).
///
/// After a failed save the stored value is not known: the request may have
/// reached the server although its answer did not come back.
final class NotificationSettingsUnavailableFailure
    extends NotificationSettingsFailure {
  /// Creates the failure; [detail] is for developers only.
  const NotificationSettingsUnavailableFailure({super.detail})
    : super('notification-settings-unavailable');
}
