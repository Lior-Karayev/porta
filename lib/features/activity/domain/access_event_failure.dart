import '../../../core/errors/app_failure.dart';

/// An expected failure from `AccessEventRepository` (architecture §4).
///
/// The class is `sealed`, so a `switch` over a failure must handle every
/// case. Screens turn it into a localised message.
sealed class AccessEventFailure extends AppFailure {
  /// Creates the failure with a stable [code].
  const AccessEventFailure(super.code, {super.detail});
}

/// The caller is not a signed-in resident.
final class AccessEventsNotAllowedFailure extends AccessEventFailure {
  /// Creates the failure.
  const AccessEventsNotAllowedFailure() : super('activity-not-allowed');
}

/// The history cannot be read right now (offline or a server error). S-06
/// shows an error with Retry and no stale data as current (AC-06.14).
final class AccessEventsUnavailableFailure extends AccessEventFailure {
  /// Creates the failure; [detail] is for developers only.
  const AccessEventsUnavailableFailure({super.detail})
    : super('activity-unavailable');
}
