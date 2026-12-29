import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/l10n/l10n.dart';

/// "Offline: last updated hh:mm" with Retry, above a saved list (NFR-14,
/// P-F05.5 §8 rule 2).
///
/// It says when the rows below were loaded, so old data is never taken for
/// current. The app-wide banner says something else (when the server was last
/// reached) and may not have appeared yet, so this mark does not depend on it.
///
/// An icon and text, not colour alone, and announced to screen readers
/// (NFR-15).
class SavedActivityMark extends StatelessWidget {
  /// Creates the mark. [location] is the community's time zone, the one the
  /// rows use; null falls back to the phone's own zone.
  const SavedActivityMark({
    super.key,
    required this.savedAt,
    required this.now,
    required this.location,
    required this.onRetry,
  });

  /// When the rows were loaded.
  final DateTime savedAt;

  /// The current time, to tell today from an earlier day.
  final DateTime now;

  /// The time zone in which the time is written.
  final tz.Location? location;

  /// Asks the server again.
  final VoidCallback onRetry;

  DateTime _local(DateTime instant) {
    final zone = location;
    return zone == null ? instant.toLocal() : tz.TZDateTime.from(instant, zone);
  }

  /// "09:30", or "14/12 09:30" when [savedAt] is not from today.
  String _time() {
    final saved = _local(savedAt);
    final today = _local(now);
    final isToday =
        saved.year == today.year &&
        saved.month == today.month &&
        saved.day == today.day;
    return DateFormat(isToday ? 'HH:mm' : 'dd/MM HH:mm', 'en').format(saved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        const Icon(Icons.cloud_off_outlined, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              l10n.offlineBannerSince(_time()),
              key: const Key('activity-saved-mark'),
            ),
          ),
        ),
        TextButton(
          key: const Key('activity-retry'),
          onPressed: onRetry,
          child: Text(l10n.retry),
        ),
      ],
    );
  }
}
