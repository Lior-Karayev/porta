import '../domain/draft.dart';
import '../domain/draft_result.dart';
import '../domain/permission_draft.dart';

/// Which message the draft editor shows at the top.
enum DraftBanner {
  /// The offline parser drafted it (the normal case in the demo, AC-13.5).
  parser,

  /// A remote (AI) engine drafted it. Not used while no remote engine is wired.
  remote,

  /// A remote engine was expected but failed, so the offline parser drafted
  /// (AC-13.2). Not used while no remote engine is wired.
  fellBack,

  /// The resident chose "Start a blank draft" (AC-13.8).
  blank,

  /// Nothing in the text was understood; the editor is blank (AC-13.2).
  notUnderstood,

  /// The engine was unavailable; the editor is blank (FR-42).
  unavailable,
}

/// What S-13 hands to the draft editor (S-13b) to open a new, unsaved draft.
///
/// It is passed through the router's `extra`. The original text lives only in
/// memory: it is shown in the banner and never stored (D-48).
class DraftEditorArgs {
  /// Creates the arguments.
  const DraftEditorArgs({
    required this.draft,
    required this.source,
    required this.banner,
    this.originalText = '',
    this.fallbackReason,
  });

  /// A blank draft, optionally carrying the typed [originalText].
  const DraftEditorArgs.blank({
    this.originalText = '',
    this.banner = DraftBanner.blank,
  }) : draft = const Draft(),
       source = DraftSource.manual,
       fallbackReason = null;

  /// The content to edit, with its flags.
  final Draft draft;

  /// Who produced the content.
  final DraftSource source;

  /// Which banner to show.
  final DraftBanner banner;

  /// What the resident typed on S-13 (may be empty).
  final String originalText;

  /// Why the remote engine did not draft, when the offline parser stepped in.
  final AiUnavailableReason? fallbackReason;
}
