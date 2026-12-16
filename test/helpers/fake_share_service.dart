import 'package:porta/features/invitations/domain/share_service.dart';

/// A [ShareService] for tests: it records what would have been shared or
/// copied, and answers with [shareOutcome] and [copySucceeds].
class FakeShareService implements ShareService {
  /// Creates the fake.
  FakeShareService({
    this.shareOutcome = ShareOutcome.shared,
    this.copySucceeds = true,
  });

  /// The answer of every [share] call.
  ShareOutcome shareOutcome;

  /// Whether every [copy] call succeeds.
  bool copySucceeds;

  /// Every text passed to [share], in order.
  final List<String> shared = [];

  /// Every text passed to [copy], in order (also the failed ones).
  final List<String> copied = [];

  @override
  Future<ShareOutcome> share(String text) async {
    shared.add(text);
    return shareOutcome;
  }

  @override
  Future<bool> copy(String text) async {
    copied.add(text);
    return copySucceeds;
  }
}
