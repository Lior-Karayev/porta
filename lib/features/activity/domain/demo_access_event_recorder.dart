import '../../permissions/domain/permission_view.dart';
import 'access_event.dart';

/// Writes simulated events in the local demo (D-53). **Not part of the app
/// contract:** on the server, only P-F04's gate-open transaction writes
/// events (PD-F04-9, AC-06.9). The demo uses it because P-F04 is not built
/// yet, so S-06 can be tried end to end.
abstract interface class DemoAccessEventRecorder {
  /// Records one gate-open request with [view] through the guest page, with
  /// the answer of the demo's own gate decision.
  Future<AccessEvent> recordEntryAttempt(PermissionView view);

  /// Records a burst of [attempts] requests in one minute: the first 10 are
  /// allowed by the rate limit (NFR-06) and the rest become **one** summary
  /// row (AC-06.8). Only the summary is recorded here, because the demo has
  /// no counter to spend.
  Future<AccessEvent> recordRateLimitBurst(
    PermissionView view, {
    int attempts = 40,
  });
}
