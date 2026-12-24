import 'package:flutter/foundation.dart';

import '../../../core/time/clock.dart';
import '../domain/ai_draft_service.dart';
import '../domain/data_use_acknowledgement.dart';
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
    this._dataUse,
  });

  final AiDraftService _service;
  final DraftContextProvider _context;
  final Clock _clock;

  /// Null while no remote engine is wired: there is then no notice (AC-13.28).
  final DataUseAcknowledgement? _dataUse;

  bool _busy = false;

  /// Which banner explains a draft. It depends on who drafted it first, then
  /// on whether a remote engine failed before the parser took over.
  DraftBanner _bannerFor(DraftResult result) {
    if (result.source == DraftSource.gemini) return DraftBanner.remote;
    final reason = result.fallbackReason;
    // N-1: no remote request was made (no engine, nobody signed in, or the
    // data-use notice not accepted, AC-13.5). Everything else is N-2.
    if (reason == null ||
        reason == AiUnavailableReason.notConfigured ||
        reason == AiUnavailableReason.notAcknowledged) {
      return DraftBanner.parser;
    }
    return DraftBanner.fellBack;
  }

  /// Whether a request is in flight. "Create draft" is disabled meanwhile.
  bool get isBusy => _busy;

  /// Whether the remote engine is wired, so S-13 describes AI drafts and may
  /// show the data-use notice.
  bool get hasRemoteEngine => _dataUse != null;

  /// Whether the data-use notice must be shown before this request (F062-4):
  /// a remote engine is wired and this user has not accepted the current
  /// notice on this device. A storage failure counts as "no notice": the
  /// policy of the service then makes no request either and the banner is N-1
  /// (nothing was asked of AI), never the N-2 text (PR183-04).
  Future<bool> mustShowNotice() async {
    final dataUse = _dataUse;
    if (dataUse == null) return false;
    try {
      return !await dataUse.isAccepted(_context().ownerUserId);
    } on Object {
      return false;
    }
  }

  /// Remembers that the signed-in user accepted the notice on this device.
  Future<void> acceptNotice() async {
    try {
      await _dataUse?.accept(_context().ownerUserId);
    } on Object {
      // Not remembered: the next request asks again, and nothing is sent.
    }
  }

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
              fallbackReason: result.fallbackReason,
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
