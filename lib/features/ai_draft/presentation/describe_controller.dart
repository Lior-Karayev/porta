import 'package:flutter/foundation.dart';

import '../../../core/time/clock.dart';
import '../domain/ai_draft_service.dart';
import '../domain/draft_context.dart';
import '../domain/draft_result.dart';
import '../domain/permission_draft.dart';
import 'draft_editor_args.dart';

/// What S-13 should do after the resident asked for a draft.
enum DescribeNext {
  /// Open the editor with [DescribeOutcome.editorArgs].
  openEditor,

  /// Stay on S-13 and show [DescribeOutcome.inputProblem].
  showInputProblem,
}

/// The result of [DescribeController.createDraft], for the screen to act on.
class DescribeOutcome {
  /// Opens the editor with [args].
  const DescribeOutcome.editor(DraftEditorArgs this.editorArgs)
    : next = DescribeNext.openEditor,
      inputProblem = null;

  /// Stays on S-13 because the input was not acceptable.
  const DescribeOutcome.problem(DraftInputProblem this.inputProblem)
    : next = DescribeNext.showInputProblem,
      editorArgs = null;

  /// What to do next.
  final DescribeNext next;

  /// Set when [next] is [DescribeNext.openEditor].
  final DraftEditorArgs? editorArgs;

  /// Set when [next] is [DescribeNext.showInputProblem].
  final DraftInputProblem? inputProblem;
}

/// State of S-13 "Describe in words": whether a request is running, and how an
/// answer from [AiDraftService] becomes a screen to open.
///
/// Every outcome keeps the way open to the manual editor (FR-42): even when
/// the service says "not understood" or "unavailable", the editor opens blank.
class DescribeController extends ChangeNotifier {
  /// Creates the controller.
  DescribeController({
    required this._service,
    required this._context,
    required this._clock,
  });

  final AiDraftService _service;
  final DraftContextProvider _context;
  final Clock _clock;

  bool _busy = false;

  /// Which banner explains a draft. It depends on who drafted it first, then
  /// on whether a remote engine failed before the parser took over.
  DraftBanner _bannerFor(DraftResult result) {
    if (result.source == DraftSource.gemini) return DraftBanner.remote;
    final reason = result.fallbackReason;
    if (reason == null || reason == AiUnavailableReason.notConfigured) {
      return DraftBanner.parser;
    }
    return DraftBanner.fellBack;
  }

  /// Whether a request is in flight. "Create draft" is disabled meanwhile.
  bool get isBusy => _busy;

  /// Asks the service for a draft of [text].
  ///
  /// Returns null when a request is already running (no second request,
  /// AC-13.12).
  Future<DescribeOutcome?> createDraft(String text) async {
    if (_busy) return null;
    _busy = true;
    notifyListeners();
    try {
      final draftContext = _context();
      final DraftResult result;
      try {
        result = await _service.createDraft(
          text: text,
          referenceInstant: _clock.now(),
          timeZone: draftContext.timeZone,
          activeGateNames: draftContext.activeGateNames,
        );
      } catch (_) {
        // The service must not throw; if it does, the manual path still opens.
        return DescribeOutcome.editor(
          DraftEditorArgs.blank(
            originalText: text,
            banner: DraftBanner.unavailable,
          ),
        );
      }
      switch (result.kind) {
        case DraftResultKind.draft:
          return DescribeOutcome.editor(
            DraftEditorArgs(
              draft: result.draft!,
              source: result.source!,
              banner: _bannerFor(result),
              originalText: text,
            ),
          );
        case DraftResultKind.notUnderstood:
          return DescribeOutcome.editor(
            DraftEditorArgs.blank(
              originalText: text,
              banner: DraftBanner.notUnderstood,
            ),
          );
        case DraftResultKind.unavailable:
          return DescribeOutcome.editor(
            DraftEditorArgs.blank(
              originalText: text,
              banner: DraftBanner.unavailable,
            ),
          );
        case DraftResultKind.invalidInput:
          return DescribeOutcome.problem(result.inputProblem!);
      }
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
