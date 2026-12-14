import 'package:intl/intl.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/draft.dart';
import '../domain/permission_draft.dart';
import 'draft_editor_controller.dart';

/// Translated texts for the draft types, fields, reasons and errors.
///
/// Kept in one place so the editor, the drafts list and Home say the same
/// thing. The ✦ marker is a character, not a colour (NFR-17).
extension DraftLabels on AppLocalizations {
  /// The engine that produced a draft (AC-13.30). The word "AI" is only
  /// used for a Gemini draft, never for the offline parser.
  String sourceLabel(DraftSource source) {
    switch (source) {
      case DraftSource.gemini:
        return draftSourceGemini;
      case DraftSource.localEngine:
        return draftSourceLocal;
      case DraftSource.manual:
        return draftSourceManual;
    }
  }

  /// "One-time" or "Recurring".
  String typeLabel(DraftPermissionType type) =>
      type == DraftPermissionType.oneTime ? typeOneTime : typeRecurring;

  /// The label of a draft field.
  String fieldLabel(DraftField field) {
    switch (field) {
      case DraftField.type:
        return fieldType;
      case DraftField.guestName:
        return fieldGuestName;
      case DraftField.gate:
        return fieldGate;
      case DraftField.validFrom:
        return fieldValidFrom;
      case DraftField.validUntil:
        return fieldValidUntil;
      case DraftField.startDate:
        return fieldStartDate;
      case DraftField.endDate:
        return fieldEndDate;
      case DraftField.daysOfWeek:
        return fieldDays;
      case DraftField.startTime:
        return fieldStartTime;
      case DraftField.endTime:
        return fieldEndTime;
      case DraftField.maxOpenings:
        return fieldMaxOpenings;
    }
  }

  /// Why an empty field is empty. The opening limit says its own range
  /// (AC-13.13).
  String reasonText(DraftFlagReason reason, {DraftField? field}) {
    switch (reason) {
      case DraftFlagReason.undetermined:
        return reasonUndetermined;
      case DraftFlagReason.outOfRange:
        return field == DraftField.maxOpenings
            ? reasonOpeningsOutOfRange
            : reasonOutOfRange;
      case DraftFlagReason.endNotInFuture:
        return reasonEndNotInFuture;
      case DraftFlagReason.gateNotMatched:
        return reasonGateNotMatched;
    }
  }

  /// The inline message for a value outside the limits.
  String errorText(DraftError error) {
    switch (error) {
      case DraftError.guestTooLong:
        return errGuestTooLong;
      case DraftError.openingsNotANumber:
        return errOpeningsNumber;
      case DraftError.openingsOutOfRangeOneTime:
        return errOpeningsOneTime;
      case DraftError.openingsOutOfRangeRecurring:
        return errOpeningsRecurring;
      case DraftError.endNotAfterStart:
        return errEndAfterStart;
      case DraftError.windowTooLong:
        return errWindowTooLong;
      case DraftError.endNotInFuture:
        return errEndNotFuture;
      case DraftError.rangeTooLong:
        return errRangeTooLong;
      case DraftError.rangeEndBeforeStart:
        return errRangeEndBeforeStart;
      case DraftError.dailyEndNotAfterStart:
        return errDailyEndAfterStart;
    }
  }
}

/// `14/12/2026`: day first, as in Israel (NFR-15).
String formatDate(DateTime date) => DateFormat('dd/MM/yyyy').format(date);

/// `16:00`, 24-hour.
String formatClock(Duration time) {
  final hours = time.inHours.toString().padLeft(2, '0');
  final minutes = (time.inMinutes % 60).toString().padLeft(2, '0');
  return '$hours:$minutes';
}

/// `14/12/2026 16:00`.
String formatDateTime(DateTime value) =>
    '${formatDate(value)} '
    '${formatClock(Duration(hours: value.hour, minutes: value.minute))}';

/// A one-line summary of a draft for the lists, or an empty string.
String draftSummary(AppLocalizations l10n, Draft draft) {
  final parts = <String>[];
  if (draft.type != null) parts.add(l10n.typeLabel(draft.type!));
  if (draft.type == DraftPermissionType.oneTime && draft.validFrom != null) {
    final end = draft.validUntil;
    parts.add(
      end == null
          ? formatDateTime(draft.validFrom!)
          : '${formatDateTime(draft.validFrom!)} – ${formatDateTime(end)}',
    );
  }
  if (draft.type == DraftPermissionType.recurring && draft.startDate != null) {
    final end = draft.endDate;
    parts.add(
      end == null
          ? formatDate(draft.startDate!)
          : '${formatDate(draft.startDate!)} – ${formatDate(end)}',
    );
  }
  return parts.join(' · ');
}
