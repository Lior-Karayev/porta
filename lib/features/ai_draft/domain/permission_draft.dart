import 'draft.dart';

/// Who produced a saved draft's content (stored as GEMINI / LOCAL_ENGINE /
/// MANUAL).
enum DraftSource {
  /// A remote Gemini engine (later, D-50).
  gemini,

  /// The offline rule-based engine.
  localEngine,

  /// Typed or edited by the resident only.
  manual,
}

/// A draft saved on this device (D-48). This is the type P-F02 consumes
/// later to pre-fill its creation form. A draft is never a permission.
///
/// Not stored, by design: the resident's original text, any raw AI answer,
/// any key.
class PermissionDraft {
  /// Creates a saved draft. New drafts use `newClientRequestId()` for [id]
  /// and [currentSchemaVersion].
  const PermissionDraft({
    required this.id,
    required this.ownerUserId,
    required this.source,
    required this.draft,
    required this.createdAt,
    required this.updatedAt,
    this.schemaVersion = currentSchemaVersion,
  });

  /// The storage format version written by this code. Records with another
  /// version are treated as unreadable (AC-13.24).
  static const int currentSchemaVersion = 1;

  /// Stable local ID.
  final String id;

  /// The user who saved it. Drafts are listed only for their owner (AC-13.21).
  final String ownerUserId;

  /// Who produced the content.
  final DraftSource source;

  /// The content and its flags.
  final Draft draft;

  /// When it was first saved.
  final DateTime createdAt;

  /// When it was last saved.
  final DateTime updatedAt;

  /// Storage format version.
  final int schemaVersion;
}
