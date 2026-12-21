import 'package:app_links/app_links.dart';

import '../../domain/recovery_link.dart';

/// [RecoveryLinkSource] over the `app_links` plugin: the Android intent
/// filter for `il.ac.kinneret.porta://recovery-callback/` delivers the link
/// here, also when the link itself started the app.
///
/// Only the plugin is touched, so it is covered by the manual and the local
/// stack run, not by unit tests.
class AppLinksRecoveryLinkSource implements RecoveryLinkSource {
  /// Creates the source. Create it early (the composition root does), so the
  /// first link of a cold start is not missed.
  AppLinksRecoveryLinkSource() : _links = AppLinks().uriLinkStream;

  final Stream<Uri> _links;

  @override
  Stream<Uri> get links => _links.where(isRecoveryCallback);
}
