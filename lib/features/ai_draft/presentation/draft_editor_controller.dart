import 'package:flutter/foundation.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/rules/permission_limits.dart';
import '../../../core/time/clock.dart';
import '../domain/draft.dart';
import '../domain/draft_context.dart';
import '../domain/draft_repository.dart';
import '../domain/draft_result.dart';
import '../domain/permission_draft.dart';
import 'draft_editor_args.dart';

/// A value the resident typed that is outside the FR-06/FR-07 limits.
///
/// The screen turns each into a translated message. Tests assert on these
/// values, never on the text.
enum DraftError {
  /// Guest name longer than 60 characters.
  guestTooLong,

  /// The number of openings is not a whole number.
  openingsNotANumber,

  /// Opening limit outside 1–20 (one-time).
  openingsOutOfRangeOneTime,

  /// Opening limit outside 1–500 (recurring, or type not chosen yet).
  openingsOutOfRangeRecurring,

  /// One-time end is not after the start.
  endNotAfterStart,

  /// One-time window longer than 7 days.
  windowTooLong,

  /// The end is not in the future.
  endNotInFuture,

  /// Recurring range longer than 365 days.
  rangeTooLong,

  /// Recurring last day before first day.
  rangeEndBeforeStart,

  /// Daily end time not after the daily start time.
  dailyEndNotAfterStart,
}

/// State of the draft editor (S-13b): the fields, which ones are still
/// "please choose", inline errors, and saving.
///
/// A new draft starts from [DraftEditorArgs]; an existing one from a saved
/// [PermissionDraft]. Nothing is stored until [save] (D-48). The editor never
/// creates a permission (AC-13.23).
class DraftEditorController extends ChangeNotifier {
  /// Opens a new, unsaved draft from [args].
  DraftEditorController.fromArgs({
    required DraftEditorArgs args,
    required this._repository,
    required this._context,
    required this._clock,
  }) : banner = args.banner,
       originalText = args.originalText,
       fallbackReason = args.fallbackReason,
       _source = args.source,
       _savedId = null,
       _createdAt = null {
    _load(args.draft);
    _filledByEngine.addAll(_filledFields());
    // A draft the engine filled is not stored yet, so leaving asks first.
    _dirty = _filledByEngine.isNotEmpty;
  }

  /// Opens a saved draft for editing.
  DraftEditorController.fromSaved({
    required PermissionDraft saved,
    required this._repository,
    required this._context,
    required this._clock,
  }) : banner = null,
       originalText = '',
       fallbackReason = null,
       _source = saved.source,
       _savedId = saved.id,
       _createdAt = saved.createdAt {
    _load(saved.draft);
  }

  final DraftRepository _repository;
  final DraftContextProvider _context;
  final Clock _clock;

  /// Which banner to show, or null when a saved draft is reopened.
  final DraftBanner? banner;

  /// What the resident typed on S-13 (empty for a saved draft).
  final String originalText;

  /// Why the remote engine did not draft, for the reason line of the banner.
  final AiUnavailableReason? fallbackReason;

  final DraftSource _source;
  String? _savedId;
  DateTime? _createdAt;

  /// Who produced the content.
  DraftSource get source => _source;

  /// The names of the active gates, for the gate chooser.
  List<String> get gateNames => _context().activeGateNames;

  // --- fields ---------------------------------------------------------------

  DraftPermissionType? _type;
  String _guestName = '';
  String? _gate;
  DateTime? _validFrom;
  DateTime? _validUntil;
  DateTime? _startDate;
  DateTime? _endDate;
  final Set<int> _days = {};
  Duration? _startTime;
  Duration? _endTime;
  String _openings = '';

  final Map<DraftField, DraftFlagReason> _reasons = {};
  final Set<DraftField> _filledByEngine = {};
  final Set<DraftField> _touched = {};
  bool _dirty = false;
  bool _saving = false;
  AppFailure? _saveFailure;

  /// One-time or recurring; null while "please choose".
  DraftPermissionType? get type => _type;

  /// The guest name as typed.
  String get guestName => _guestName;

  /// The chosen gate's name, or null.
  String? get gate => _gate;

  /// One-time start.
  DateTime? get validFrom => _validFrom;

  /// One-time end.
  DateTime? get validUntil => _validUntil;

  /// Recurring first day.
  DateTime? get startDate => _startDate;

  /// Recurring last day.
  DateTime? get endDate => _endDate;

  /// Recurring weekdays ([DateTime.monday] … [DateTime.sunday]).
  Set<int> get days => Set.unmodifiable(_days);

  /// Recurring daily start.
  Duration? get startTime => _startTime;

  /// Recurring daily end.
  Duration? get endTime => _endTime;

  /// The opening limit as typed.
  String get openings => _openings;

  /// Whether there are changes that are not saved (leaving asks first).
  bool get isDirty => _dirty;

  /// Whether a save is running.
  bool get isSaving => _saving;

  /// The last failed save, if any.
  AppFailure? get saveFailure => _saveFailure;

  /// Whether this draft is already stored (so saving updates it).
  bool get isSaved => _savedId != null;

  /// The stored draft's ID, or null before the first save. P-F02 converts
  /// a draft by this ID (P-F02 §8.3).
  String? get savedId => _savedId;

  void _load(Draft draft) {
    _type = draft.type;
    _guestName = draft.guestName ?? '';
    _gate = draft.gateName;
    _validFrom = draft.validFrom;
    _validUntil = draft.validUntil;
    _startDate = draft.startDate;
    _endDate = draft.endDate;
    _days
      ..clear()
      ..addAll(draft.daysOfWeek);
    _startTime = draft.startTime;
    _endTime = draft.endTime;
    _openings = draft.maxOpenings?.toString() ?? '';
    for (final flag in draft.flags) {
      _reasons[flag.field] = flag.reason;
    }
  }

  Set<DraftField> _filledFields() => {
    for (final field in DraftField.values)
      if (!_isEmpty(field)) field,
  };

  // --- editing --------------------------------------------------------------

  void _changed(DraftField field) {
    _touched.add(field);
    _dirty = true;
    _saveFailure = null;
    notifyListeners();
  }

  /// Chooses one-time or recurring.
  void setType(DraftPermissionType? value) {
    _type = value;
    _changed(DraftField.type);
  }

  /// Sets the guest name as typed.
  void setGuestName(String value) {
    _guestName = value;
    _changed(DraftField.guestName);
  }

  /// Chooses a gate by name.
  void setGate(String? value) {
    _gate = value;
    _changed(DraftField.gate);
  }

  /// Sets the one-time start.
  void setValidFrom(DateTime? value) {
    _validFrom = value;
    _changed(DraftField.validFrom);
  }

  /// Sets the one-time end.
  void setValidUntil(DateTime? value) {
    _validUntil = value;
    _changed(DraftField.validUntil);
  }

  /// Sets the recurring first day.
  void setStartDate(DateTime? value) {
    _startDate = value;
    _changed(DraftField.startDate);
  }

  /// Sets the recurring last day.
  void setEndDate(DateTime? value) {
    _endDate = value;
    _changed(DraftField.endDate);
  }

  /// Adds or removes a weekday.
  void toggleDay(int weekday) {
    if (!_days.add(weekday)) _days.remove(weekday);
    _changed(DraftField.daysOfWeek);
  }

  /// Sets the recurring daily start.
  void setStartTime(Duration? value) {
    _startTime = value;
    _changed(DraftField.startTime);
  }

  /// Sets the recurring daily end.
  void setEndTime(Duration? value) {
    _endTime = value;
    _changed(DraftField.endTime);
  }

  /// Sets the opening limit as typed.
  void setOpenings(String value) {
    _openings = value;
    _changed(DraftField.maxOpenings);
  }

  // --- what is missing, what is wrong ---------------------------------------

  bool _isEmpty(DraftField field) {
    switch (field) {
      case DraftField.type:
        return _type == null;
      case DraftField.guestName:
        return _guestName.trim().isEmpty;
      case DraftField.gate:
        return _gate == null;
      case DraftField.validFrom:
        return _validFrom == null;
      case DraftField.validUntil:
        return _validUntil == null;
      case DraftField.startDate:
        return _startDate == null;
      case DraftField.endDate:
        return _endDate == null;
      case DraftField.daysOfWeek:
        return _days.isEmpty;
      case DraftField.startTime:
        return _startTime == null;
      case DraftField.endTime:
        return _endTime == null;
      case DraftField.maxOpenings:
        return _openings.trim().isEmpty;
    }
  }

  /// The fields shown for the current type, in display order. While the type
  /// is not chosen, only the fields every type has.
  List<DraftField> get visibleFields => [
    DraftField.type,
    DraftField.guestName,
    DraftField.gate,
    if (_type == DraftPermissionType.oneTime) ...[
      DraftField.validFrom,
      DraftField.validUntil,
    ],
    if (_type == DraftPermissionType.recurring) ...[
      DraftField.startDate,
      DraftField.endDate,
      DraftField.daysOfWeek,
      DraftField.startTime,
      DraftField.endTime,
    ],
    DraftField.maxOpenings,
  ];

  /// The visible fields that are still "please choose" (AC-13.22).
  List<DraftField> get missingFields => [
    for (final field in visibleFields)
      if (_isEmpty(field)) field,
  ];

  /// How many fields are left to choose.
  int get incompleteCount => missingFields.length;

  /// Whether [field] is empty and should show "please choose".
  bool isChoosing(DraftField field) => _isEmpty(field);

  /// Why [field] is empty, for the line under it.
  DraftFlagReason reasonFor(DraftField field) =>
      _reasons[field] ?? DraftFlagReason.undetermined;

  /// Whether the engine filled [field] and the resident has not changed it
  /// yet. The screen shows ✦.
  bool isFilledByEngine(DraftField field) =>
      _filledByEngine.contains(field) &&
      !_touched.contains(field) &&
      !_isEmpty(field);

  /// Whether any field currently shows ✦. The legend explaining ✦ is only
  /// shown then.
  bool get hasFilledByEngine => DraftField.values.any(isFilledByEngine);

  /// Inline errors for values outside the limits (AC-13.22). While there is
  /// one, saving is disabled.
  Map<DraftField, DraftError> get errors {
    final found = <DraftField, DraftError>{};
    if (_guestName.trim().length > PermissionLimits.guestNameMaxLength) {
      found[DraftField.guestName] = DraftError.guestTooLong;
    }

    final openings = _openings.trim();
    if (openings.isNotEmpty) {
      final count = int.tryParse(openings);
      final upper = _type == DraftPermissionType.oneTime
          ? PermissionLimits.oneTimeMaxOpenings
          : PermissionLimits.recurringMaxOpenings;
      if (count == null) {
        found[DraftField.maxOpenings] = DraftError.openingsNotANumber;
      } else if (count < PermissionLimits.minOpenings || count > upper) {
        found[DraftField.maxOpenings] = _type == DraftPermissionType.oneTime
            ? DraftError.openingsOutOfRangeOneTime
            : DraftError.openingsOutOfRangeRecurring;
      }
    }

    if (_type == DraftPermissionType.oneTime && _validUntil != null) {
      final from = _validFrom;
      final until = _validUntil!;
      if (from != null && !until.isAfter(from)) {
        found[DraftField.validUntil] = DraftError.endNotAfterStart;
      } else if (from != null &&
          until.difference(from) > PermissionLimits.oneTimeMaxWindow) {
        found[DraftField.validUntil] = DraftError.windowTooLong;
      } else if (!until.isAfter(_clock.now())) {
        found[DraftField.validUntil] = DraftError.endNotInFuture;
      }
    }

    if (_type == DraftPermissionType.recurring) {
      final start = _startDate;
      final end = _endDate;
      if (end != null) {
        final endDay = DateTime(end.year, end.month, end.day);
        final now = _clock.now();
        if (start != null) {
          final startDay = DateTime(start.year, start.month, start.day);
          final days = endDay.difference(startDay).inDays;
          if (days < 0) {
            found[DraftField.endDate] = DraftError.rangeEndBeforeStart;
          } else if (days + 1 > PermissionLimits.recurringMaxDays) {
            found[DraftField.endDate] = DraftError.rangeTooLong;
          }
        }
        if (!found.containsKey(DraftField.endDate) &&
            endDay.isBefore(DateTime(now.year, now.month, now.day))) {
          found[DraftField.endDate] = DraftError.endNotInFuture;
        }
      }
      final from = _startTime;
      final to = _endTime;
      if (from != null && to != null && to <= from) {
        found[DraftField.endTime] = DraftError.dailyEndNotAfterStart;
      }
    }
    return found;
  }

  /// Whether "Save draft" is enabled: nothing out of range, not already saving.
  /// Missing fields do not block saving (an incomplete draft may be saved).
  bool get canSave => !_saving && errors.isEmpty;

  // --- saving ---------------------------------------------------------------

  /// The draft as it would be stored now. Fields that do not belong to the
  /// chosen type are left out; empty fields become flags.
  Draft toDraft() {
    final oneTime = _type == DraftPermissionType.oneTime;
    final recurring = _type == DraftPermissionType.recurring;
    final guest = _guestName.trim();
    final days = _days.toList()..sort();
    return Draft(
      type: _type,
      guestName: guest.isEmpty ? null : guest,
      gateName: _gate,
      validFrom: oneTime ? _validFrom : null,
      validUntil: oneTime ? _validUntil : null,
      startDate: recurring ? _startDate : null,
      endDate: recurring ? _endDate : null,
      daysOfWeek: recurring ? days : const [],
      startTime: recurring ? _startTime : null,
      endTime: recurring ? _endTime : null,
      maxOpenings: int.tryParse(_openings.trim()),
      flags: [
        for (final field in missingFields) DraftFlag(field, reasonFor(field)),
      ],
    );
  }

  /// Stores the draft (insert, or update when it was saved before).
  ///
  /// Returns true on success. On failure [saveFailure] is set and the
  /// resident keeps editing.
  Future<bool> save() async {
    if (!canSave) return false;
    _saving = true;
    _saveFailure = null;
    notifyListeners();
    try {
      final now = _clock.now();
      final id = _savedId ?? newClientRequestId();
      final stored = await _repository.save(
        PermissionDraft(
          id: id,
          ownerUserId: _context().ownerUserId,
          source: _source,
          draft: toDraft(),
          createdAt: _createdAt ?? now,
          updatedAt: now,
        ),
      );
      _savedId = stored.id;
      _createdAt = stored.createdAt;
      _dirty = false;
      return true;
    } on AppFailure catch (failure) {
      _saveFailure = failure;
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }
}
