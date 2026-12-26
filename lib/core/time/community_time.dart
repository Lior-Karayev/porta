import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

bool _loaded = false;

/// The wall-clock reading of [instant] in the community zone (NFR-17), for
/// display only. The result is built as UTC so that the device's own zone can
/// never shift it when it is formatted.
DateTime communityWallClock(
  DateTime instant, {
  String zone = 'Asia/Jerusalem',
}) {
  if (!_loaded) {
    tz_data.initializeTimeZones();
    _loaded = true;
  }
  final local = tz.TZDateTime.from(instant, tz.getLocation(zone));
  return DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  );
}
