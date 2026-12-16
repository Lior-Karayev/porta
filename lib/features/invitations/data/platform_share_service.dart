import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/share_service.dart';

/// The real [ShareService]: the phone's native share sheet (`share_plus`)
/// and the system clipboard (Flutter's [Clipboard]).
///
/// Both run on the device; no external service is called (P-F03 §11,
/// zero cost). Errors are turned into results, so screens never see a
/// platform exception.
class PlatformShareService implements ShareService {
  /// Creates the service.
  const PlatformShareService();

  @override
  Future<ShareOutcome> share(String text) async {
    try {
      final result = await SharePlus.instance.share(ShareParams(text: text));
      if (result.status == ShareResultStatus.success) {
        return ShareOutcome.shared;
      }
      if (result.status == ShareResultStatus.dismissed) {
        return ShareOutcome.dismissed;
      }
      return ShareOutcome.unavailable;
    } on Object {
      // No share sheet on this device or browser (AC-05.10).
      return ShareOutcome.unavailable;
    }
  }

  @override
  Future<bool> copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    } on Object {
      return false;
    }
  }
}
