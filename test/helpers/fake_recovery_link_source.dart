import 'dart:async';

import 'package:porta/features/auth/domain/recovery_link.dart';

/// A [RecoveryLinkSource] that a test feeds by hand, like the operating
/// system handing the app a link.
class FakeRecoveryLinkSource implements RecoveryLinkSource {
  final StreamController<Uri> _controller = StreamController<Uri>.broadcast();

  @override
  Stream<Uri> get links => _controller.stream;

  /// Delivers [link] to the app.
  void open(Uri link) => _controller.add(link);

  /// Releases the stream.
  Future<void> close() => _controller.close();
}
