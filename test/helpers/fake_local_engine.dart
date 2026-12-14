import 'package:porta/features/ai_draft/domain/ai_draft_service.dart';
import 'package:porta/features/ai_draft/domain/draft.dart';
import 'package:porta/features/ai_draft/domain/draft_result.dart';
import 'package:porta/features/ai_draft/domain/permission_draft.dart';

/// A local engine stand-in that counts its calls and returns a fixed draft,
/// so fallback tests do not depend on the parser's patterns.
class FakeLocalEngine implements AiDraftService {
  /// Creates the fake; [draft] is what every call returns.
  FakeLocalEngine({
    this.draft = const Draft(
      type: DraftPermissionType.oneTime,
      guestName: 'Local Dana',
    ),
  });

  /// The draft returned by every call.
  final Draft draft;

  /// How many times the engine was asked.
  int calls = 0;

  @override
  Future<DraftResult> createDraft({
    required String text,
    required DateTime referenceInstant,
    required String timeZone,
    required List<String> activeGateNames,
  }) async {
    calls++;
    return DraftResult.draft(draft, source: DraftSource.localEngine);
  }
}
