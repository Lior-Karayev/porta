import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'router.dart';

/// Opens S-03 to turn the saved draft [draftId] into a permission
/// (P-F02 §8.3, PD-F02-21).
///
/// P-F06's draft editor only knows this callback, never P-F02's screens, so
/// `ai_draft/` still does not import `permissions/` (AC-13.23). When the
/// composition root has no P-F02, the callback is null and the editor shows
/// no "Create permission" button (AC-01.18).
typedef DraftConversionLauncher = void Function(
  BuildContext context,
  String draftId,
);

/// The launcher used when P-F02 is wired: replaces the draft editor with
/// S-03 for [draftId], so Back after saving returns to where the editor was
/// opened from, not to a draft that no longer exists.
void openDraftConversion(BuildContext context, String draftId) {
  context.pushReplacementNamed(
    AppRoutes.newPermission,
    queryParameters: {'draftId': draftId},
  );
}
