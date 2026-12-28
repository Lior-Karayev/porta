import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/errors/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/rules/permission_limits.dart';
import '../../../core/time/clock.dart';
import '../../ai_draft/domain/draft.dart';
import '../../ai_draft/domain/draft_repository.dart';
import '../../ai_draft/domain/permission_draft.dart';
import '../../community/domain/community_context.dart';
import '../../community/domain/gate.dart';
import '../../community/domain/gate_repository.dart';
import '../domain/local_time.dart';
import '../domain/permission.dart';
import '../domain/permission_failure.dart';
import '../domain/permission_repository.dart';
import '../domain/permission_validation.dart';
import '../domain/permission_view.dart';
import '../domain/recurring_schedule.dart';

/// Something S-03 tells the resident after converting a draft (§8.3).
enum DraftConversionNotice {
  /// The draft had already been converted; its permission is shown
  /// (AC-01.17).
  alreadyConverted,

  /// The permission was created but the draft could not be deleted.
  draftNotRemoved,
}

/// A calendar date chosen on S-03.
typedef FormDate = ({int year, int month, int day});

/// A time of day chosen on S-03.
typedef FormTime = ({int hour, int minute});

/// The state of S-03 for both permission types (FR-06, FR-07,
/// FD-02.03–FD-02.07).
///
/// The resident enters **wall-clock** dates and times in the community time
/// zone. The two types use them differently:
///
/// - **One-time:** start and end are converted to instants with
///   [localToInstant] before saving (FD-02.06).
/// - **Recurring:** the first and last date, the weekdays and the daily
///   hours stay local values in a [RecurringSchedule] (FD-02.07).
///
/// The start and end date and time fields are shared, so switching the type
/// keeps what the resident entered. The values are checked with the same
/// validators the repository uses (FD-02.02).
///
/// Error display:
/// - errors about a value the resident entered (end before start, more than
///   168 hours, a time that does not exist) show at once and disable Save;
/// - "required" errors show only after the first Save attempt, so an empty
///   form is not covered in red (AC-01.3, AC-01.11).
///
/// Request IDs (FD-02.16): one ID is created when the form opens and is sent
/// on every retry. If a save fails and the resident then changes a field, a
/// new ID is used, because it is now a different request.
///
/// **From a draft (P-F02 §8.3).** With a [draftId], the form is filled from
/// the P-F06 draft by [_applyDraft], and the draft ID is the request key for
/// good, so a draft can never become two permissions. After a successful
/// save the draft is deleted.
class CreatePermissionController extends ChangeNotifier {
  /// Creates the controller and starts loading the community and its gates.
  ///
  /// To convert a draft, pass [draftId] with [drafts] and [draftOwnerId]
  /// (the signed-in user's ID, used to read only their own draft).
  CreatePermissionController({
    required this._repository,
    required this._gates,
    required this._community,
    required this._clock,
    this._newRequestId = newClientRequestId,
    this.draftId,
    this._drafts,
    this._draftOwnerId,
    this.recurringAvailable = true,
  }) : _requestId = draftId ?? _newRequestId() {
    _initialise();
  }

  final PermissionRepository _repository;
  final GateRepository _gates;
  final CommunityContext _community;
  final Clock _clock;
  final String Function() _newRequestId;
  final DraftRepository? _drafts;
  final String Function()? _draftOwnerId;

  /// The draft being converted, or null for an ordinary form.
  final String? draftId;

  /// Whether this build can create recurring permissions (P-F02.4).
  final bool recurringAvailable;

  /// Whether [draftId] is the request key. Not for a missing draft: its form
  /// is blank, so it is an ordinary new request.
  bool get _fromDraft => draftId != null && !_draftMissing;

  bool _draftMissing = false;
  DraftConversionNotice? _notice;
  PermissionCreatedVia _createdVia = PermissionCreatedVia.form;

  String _requestId;
  bool _newIdOnNextEdit = false;
  bool _editedSinceSent = false;

  bool _loading = true;
  bool _loaded = false;
  bool _saving = false;
  bool _submitted = false;
  bool _disposed = false;
  AppFailure? _failure;
  List<PermissionFieldError> _serverErrors = const [];

  tz.Location? _location;
  String? _zoneName;
  List<Gate> _activeGates = const [];

  PermissionType _type = PermissionType.oneTime;
  String _guestName = '';
  String? _gateId;
  FormDate? _startDate;
  FormTime? _startTime;
  FormDate? _endDate;
  FormTime? _endTime;
  bool _endOfDay = false;
  Set<int> _daysOfWeek = const {};
  String _openingsText = '${PermissionLimits.oneTimeDefaultOpenings}';
  bool _notifyOnEntry = true;

  // --- read-only state -----------------------------------------------------

  /// Whether the community and gates are still loading.
  bool get isLoading => _loading;

  /// Whether a save is running. Save is disabled meanwhile, so a double tap
  /// sends one request (AC-01.5).
  bool get isSaving => _saving;

  /// The last failure of loading or saving that is not a field error.
  AppFailure? get failure => _failure;

  /// The request ID the next save will send.
  String get requestId => _requestId;

  /// The community time-zone name, for the "times are in …" note.
  String? get zoneName => _zoneName;

  /// Whether the community time zone could not be resolved. Save is then
  /// refused (FD-02.06).
  bool get timeZoneUnavailable =>
      !_loading && _location == null && _zoneName != null;

  /// Whether the community or its gates could not be read, so the form cannot
  /// be saved. [reload] tries again.
  bool get loadFailed => !_loading && !_loaded;

  /// Whether the form was opened for a recurring draft that this build cannot
  /// save yet. The draft is kept.
  bool get recurringBlocked => isRecurring && !recurringAvailable;

  /// The current wall-clock time in the community time zone, from the
  /// injected clock (not the device clock). The pickers start here.
  DateTime get localNow {
    final now = _clock.now();
    final location = _location;
    if (location == null) return now.toLocal();
    final wall = wallClockAt(now, location);
    return DateTime.utc(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
    );
  }

  /// The active gates of the community, sorted by name.
  List<Gate> get activeGates => _activeGates;

  /// One-time or recurring.
  PermissionType get type => _type;

  /// Whether the recurring form is shown.
  bool get isRecurring => _type == PermissionType.recurring;

  /// The entered guest name.
  String get guestName => _guestName;

  /// The chosen gate ID, or null for "please choose".
  String? get gateId => _gateId;

  /// One-time: the start date. Recurring: the first date.
  FormDate? get startDate => _startDate;

  /// One-time: the start time. Recurring: the daily start time.
  FormTime? get startTime => _startTime;

  /// One-time: the end date. Recurring: the last date.
  FormDate? get endDate => _endDate;

  /// One-time: the end time. Recurring: the daily end time.
  FormTime? get endTime => _endTime;

  /// Recurring: whether the daily window lasts until 24:00.
  bool get endOfDay => _endOfDay;

  /// Recurring: the chosen ISO weekdays (Monday = 1).
  Set<int> get daysOfWeek => _daysOfWeek;

  /// The opening-limit text as typed.
  String get openingsText => _openingsText;

  /// Whether the resident wants an entry notification (FR-29, default on).
  bool get notifyOnEntry => _notifyOnEntry;

  /// Whether the draft to convert no longer exists (or is not the user's).
  /// The form is then blank (§8.3).
  bool get draftMissing => _draftMissing;

  /// What to tell the resident after a draft conversion, or null.
  DraftConversionNotice? get notice => _notice;

  /// The error to show under [field], or null.
  PermissionFieldErrorCode? errorFor(PermissionField field) {
    for (final error in _visibleErrors()) {
      if (error.field == field) return error.code;
    }
    return null;
  }

  /// Whether Save can be tapped now.
  bool get canSave => !_saving && _isReady;

  bool get _isReady =>
      _loaded &&
      !_loading &&
      _location != null &&
      !recurringBlocked &&
      _visibleErrors().isEmpty;

  // --- edits ---------------------------------------------------------------

  /// Switches between one-time and recurring. Shared fields are kept. If
  /// the opening limit still has the old type's default, it becomes the new
  /// type's default (2 or 20).
  void setType(PermissionType type) => _edit(() {
    if (type == _type) return;
    final oldDefault = _defaultOpenings(_type);
    if (_openingsText.trim() == '$oldDefault') {
      _openingsText = '${_defaultOpenings(type)}';
    }
    _type = type;
  });

  /// Sets the guest name.
  void setGuestName(String value) => _edit(() => _guestName = value);

  /// Chooses the gate.
  void setGate(String? gateId) => _edit(() => _gateId = gateId);

  /// Sets the start (or first) date; only year, month and day are used.
  void setStartDate(DateTime date) => _edit(() => _startDate = _date(date));

  /// Sets the start time.
  void setStartTime(int hour, int minute) =>
      _edit(() => _startTime = (hour: hour, minute: minute));

  /// Sets the end (or last) date; only year, month and day are used.
  void setEndDate(DateTime date) => _edit(() => _endDate = _date(date));

  /// Sets the end time. For a recurring permission this also turns off
  /// "until the end of the day".
  void setEndTime(int hour, int minute) => _edit(() {
    _endTime = (hour: hour, minute: minute);
    _endOfDay = false;
  });

  /// Recurring: the daily window ends at 24:00 (PD-F02-14).
  void setEndOfDay(bool value) => _edit(() => _endOfDay = value);

  /// Recurring: selects or clears the ISO weekday [isoDay].
  void toggleDay(int isoDay) => _edit(() {
    final days = {..._daysOfWeek};
    if (!days.remove(isoDay)) days.add(isoDay);
    _daysOfWeek = days;
  });

  /// Sets the opening limit as typed.
  void setOpeningsText(String value) => _edit(() => _openingsText = value);

  /// Turns the entry notification on or off (FR-29).
  void setNotifyOnEntry(bool value) => _edit(() => _notifyOnEntry = value);

  /// Reads the community, its gates and the draft again after [loadFailed].
  Future<void> reload() async {
    if (_loading) return;
    _loading = true;
    _failure = null;
    _notify();
    await _initialise();
  }

  // --- save ----------------------------------------------------------------

  /// Saves the permission. Returns the saved view, or null when nothing was
  /// saved (errors are then shown through [errorFor] and [failure]).
  Future<PermissionView?> save() async {
    if (_saving) return null;
    _submitted = true;
    _failure = null;
    // From here, because looking for a converted draft asks the server too.
    _saving = true;
    _notify();
    try {
      return await _save();
    } finally {
      _saving = false;
      _notify();
    }
  }

  Future<PermissionView?> _save() async {
    // A draft converted before returns its permission, whatever the form
    // holds now (FD-02.16, AC-01.17).
    if (_fromDraft) {
      final existing = await _findConverted();
      if (existing != null) {
        _notice = DraftConversionNotice.alreadyConverted;
        await _deleteDraft();
        return existing;
      }
      if (_failure != null) return null;
    }
    if (!_isReady) return null;
    final oneTime = isRecurring ? null : _buildOneTime();
    final recurring = isRecurring ? _buildRecurring() : null;
    if (oneTime == null && recurring == null) return null;
    _editedSinceSent = false;
    try {
      final view = oneTime != null
          ? await _repository.createOneTimePermission(
              input: oneTime,
              clientRequestId: _requestId,
            )
          : await _repository.createRecurringPermission(
              input: recurring!,
              clientRequestId: _requestId,
            );
      if (_fromDraft) await _deleteDraft();
      return view;
    } on PermissionValidationFailure catch (failure) {
      _serverErrors = failure.errors;
      // A backend that does not name the field (Q-F022-1): the screen shows a
      // general message, and the gate may be the reason.
      if (failure.errors.isEmpty) {
        _failure = failure;
        await _refreshGates();
      }
    } on AppFailure catch (failure) {
      // The data stays in the form and Retry sends the same request ID
      // (AC-01.4). Editing a field first makes it a new request.
      _failure = failure;
    }
    // Edited while the request was running, or the key belongs to another
    // permission: the next save is a new request already.
    _newIdOnNextEdit = true;
    if (_editedSinceSent || _failure is PermissionRequestReusedFailure) {
      _renewRequestId();
    }
    return null;
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _initialise() async {
    try {
      final community = await _community.current();
      _zoneName = community.timeZone;
      _location = locationFor(community.timeZone);
      _activeGates = await _gates.listActiveGates(communityId: community.id);
      // Only one active gate: choose it for the resident (FD-02.03). A
      // draft names its gate itself (§8.3, AC-01.16).
      if (_activeGates.length == 1 && draftId == null) {
        _gateId = _activeGates.single.id;
      }
      _loaded = true;
      if (draftId case final id?) await _loadDraft(id);
    } on AppFailure catch (failure) {
      _failure = failure;
    }
    _loading = false;
    _notify();
  }

  /// Reads the active gates again. A chosen gate that is no longer active
  /// goes back to "please choose".
  Future<void> _refreshGates() async {
    try {
      final community = await _community.current();
      _activeGates = await _gates.listActiveGates(communityId: community.id);
      if (!_activeGates.any((gate) => gate.id == _gateId)) _gateId = null;
    } on AppFailure {
      // The message is shown anyway; the old list stays.
    }
  }

  void _edit(void Function() change) {
    change();
    _serverErrors = const [];
    _failure = null;
    // A draft keeps its ID as the key: one draft, one permission.
    _editedSinceSent = true;
    if (_newIdOnNextEdit) _renewRequestId();
    _notify();
  }

  void _renewRequestId() {
    if (_fromDraft) return;
    _requestId = _newRequestId();
    _newIdOnNextEdit = false;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _loadDraft(String id) async {
    final drafts = _drafts;
    final owner = _draftOwnerId;
    final saved = drafts == null || owner == null
        ? null
        : await drafts.get(id: id, ownerUserId: owner());
    if (saved == null) {
      _draftMissing = true;
      _requestId = _newRequestId();
      return;
    }
    _applyDraft(saved);
  }

  /// Fills the form from a P-F06 draft (P-F02 §8.3, PD-F02-13).
  ///
  /// - The gate name must match an active gate **exactly**; otherwise the
  ///   gate stays "please choose" (AC-01.16).
  /// - Draft times are wall-clock values in the community zone, as the
  ///   form's are, so they are copied field by field. A daily end of 24
  ///   hours becomes "until the end of the day".
  /// - `createdVia` is AI_DRAFT for an engine's draft, FORM for a manual one
  ///   (PD-F02-9).
  /// - Errors are shown at once: the resident is reviewing a filled form.
  void _applyDraft(PermissionDraft saved) {
    final draft = saved.draft;
    _type = draft.type == DraftPermissionType.recurring
        ? PermissionType.recurring
        : PermissionType.oneTime;
    _guestName = draft.guestName ?? '';
    for (final gate in _activeGates) {
      if (gate.name == draft.gateName) _gateId = gate.id;
    }
    if (isRecurring) {
      _startDate = _dateOrNull(draft.startDate);
      _endDate = _dateOrNull(draft.endDate);
      _daysOfWeek = {...draft.daysOfWeek};
      _startTime = _timeOfDay(draft.startTime);
      final end = draft.endTime;
      if (end != null && end.inMinutes >= RecurringSchedule.minutesPerDay) {
        _endOfDay = true;
      } else {
        _endTime = _timeOfDay(end);
      }
    } else {
      final from = draft.validFrom;
      final until = draft.validUntil;
      _startDate = _dateOrNull(from);
      _startTime = from == null ? null : (hour: from.hour, minute: from.minute);
      _endDate = _dateOrNull(until);
      _endTime = until == null
          ? null
          : (hour: until.hour, minute: until.minute);
    }
    _openingsText = '${draft.maxOpenings ?? _defaultOpenings(_type)}';
    _createdVia = saved.source == DraftSource.manual
        ? PermissionCreatedVia.form
        : PermissionCreatedVia.aiDraft;
    _submitted = true;
  }

  static FormDate? _dateOrNull(DateTime? d) => d == null ? null : _date(d);

  static FormTime? _timeOfDay(Duration? sinceMidnight) => sinceMidnight == null
      ? null
      : (
          hour: sinceMidnight.inMinutes ~/ 60,
          minute: sinceMidnight.inMinutes % 60,
        );

  /// The permission already created from this draft, or null. A failure is
  /// kept in [failure].
  Future<PermissionView?> _findConverted() async {
    try {
      for (final view in await _repository.listMyPermissions()) {
        if (view.permission.createRequestId == draftId) return view;
      }
    } on AppFailure catch (failure) {
      _failure = failure;
    }
    return null;
  }

  /// Deletes the converted draft. If that fails the permission stays and
  /// the resident is told (§8.3 step 8); converting again returns it.
  Future<void> _deleteDraft() async {
    final drafts = _drafts;
    final owner = _draftOwnerId;
    final id = draftId;
    if (drafts == null || owner == null || id == null) return;
    try {
      await drafts.delete(id: id, ownerUserId: owner());
    } on Object {
      // Also when the session ended meanwhile, so there is no owner to ask.
      _notice = DraftConversionNotice.draftNotRemoved;
    }
  }

  static FormDate _date(DateTime d) =>
      (year: d.year, month: d.month, day: d.day);

  static int _defaultOpenings(PermissionType type) => switch (type) {
    PermissionType.oneTime => PermissionLimits.oneTimeDefaultOpenings,
    PermissionType.recurring => PermissionLimits.recurringDefaultOpenings,
  };

  /// The wall-clock value of a date and time, when both are chosen.
  static LocalDateTime? _local(FormDate? date, FormTime? time) {
    if (date == null || time == null) return null;
    return LocalDateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
  }

  /// The opening limit, or null when the text is not a whole number.
  int? get _openings => int.tryParse(_openingsText.trim());

  /// The daily end in minutes: 1440 for "end of day", else the chosen time.
  int? get _endMinute {
    if (_endOfDay) return RecurringSchedule.minutesPerDay;
    final end = _endTime;
    return end == null ? null : end.hour * 60 + end.minute;
  }

  /// Converts the one-time form into repository input, or null when a value
  /// is missing or cannot be converted.
  NewOneTimePermission? _buildOneTime() {
    final location = _location;
    final start = _local(_startDate, _startTime);
    final end = _local(_endDate, _endTime);
    final openings = _openings;
    if (location == null || start == null || end == null || openings == null) {
      return null;
    }
    final validFrom = localToInstant(start, location);
    final validUntil = localToInstant(end, location);
    if (validFrom == null || validUntil == null) return null;
    return NewOneTimePermission(
      guestName: _guestName,
      gateId: _gateId ?? '',
      validFrom: validFrom,
      validUntil: validUntil,
      maxOpenings: openings,
      notifyOnEntry: _notifyOnEntry,
      createdVia: _createdVia,
      fromDraft: _fromDraft,
    );
  }

  /// The schedule the recurring form describes, or null when a date or time
  /// is missing.
  RecurringSchedule? get _schedule {
    final first = _startDate;
    final last = _endDate;
    final start = _startTime;
    final endMinute = _endMinute;
    if (first == null || last == null || start == null || endMinute == null) {
      return null;
    }
    return RecurringSchedule(
      firstDate: DateTime.utc(first.year, first.month, first.day),
      lastDate: DateTime.utc(last.year, last.month, last.day),
      daysOfWeek: _daysOfWeek,
      startMinute: start.hour * 60 + start.minute,
      endMinute: endMinute,
    );
  }

  /// Converts the recurring form into repository input, or null when a
  /// value is missing.
  NewRecurringPermission? _buildRecurring() {
    final schedule = _schedule;
    final openings = _openings;
    if (schedule == null || openings == null) return null;
    return NewRecurringPermission(
      guestName: _guestName,
      gateId: _gateId ?? '',
      schedule: schedule,
      maxOpenings: openings,
      notifyOnEntry: _notifyOnEntry,
      createdVia: _createdVia,
    );
  }

  /// Every current problem, before the "required" filter.
  List<PermissionFieldError> _allErrors() {
    final errors = <PermissionFieldError>[];
    final openings = _openings;
    if (openings == null) {
      errors.add(
        const PermissionFieldError(
          PermissionField.maxOpenings,
          PermissionFieldErrorCode.outOfRange,
        ),
      );
    }
    errors.addAll(
      isRecurring ? _recurringErrors(openings) : _oneTimeErrors(openings),
    );
    return [...errors, ..._serverErrors];
  }

  List<PermissionFieldError> _oneTimeErrors(int? openings) {
    final errors = <PermissionFieldError>[];
    final location = _location;

    DateTime? convert(LocalDateTime? local, PermissionField field) {
      if (local == null) {
        errors.add(
          PermissionFieldError(field, PermissionFieldErrorCode.required),
        );
        return null;
      }
      if (location == null) return null;
      final instant = localToInstant(local, location);
      if (instant == null) {
        errors.add(
          PermissionFieldError(
            field,
            PermissionFieldErrorCode.timeDoesNotExist,
          ),
        );
      }
      return instant;
    }

    final validFrom = convert(
      _local(_startDate, _startTime),
      PermissionField.validFrom,
    );
    final validUntil = convert(
      _local(_endDate, _endTime),
      PermissionField.validUntil,
    );

    // The shared validator needs both instants. When one is missing, it runs
    // with a harmless window and its window errors are ignored, so the name,
    // gate and limit are still checked.
    final now = _clock.now();
    final haveWindow = validFrom != null && validUntil != null;
    final shared = validateNewOneTimePermission(
      NewOneTimePermission(
        guestName: _guestName,
        gateId: _gateId ?? '',
        validFrom: validFrom ?? now,
        validUntil: validUntil ?? now.add(const Duration(hours: 1)),
        maxOpenings: openings ?? PermissionLimits.minOpenings,
      ),
      now: now,
      activeGates: _activeGates,
    );
    for (final error in shared) {
      final isWindowField =
          error.field == PermissionField.validFrom ||
          error.field == PermissionField.validUntil;
      if (isWindowField && !haveWindow) continue;
      errors.add(error);
    }
    return errors;
  }

  List<PermissionFieldError> _recurringErrors(int? openings) {
    final errors = <PermissionFieldError>[];
    void requireValue(Object? value, PermissionField field) {
      if (value == null) {
        errors.add(
          PermissionFieldError(field, PermissionFieldErrorCode.required),
        );
      }
    }

    requireValue(_startDate, PermissionField.startDate);
    requireValue(_endDate, PermissionField.endDate);
    requireValue(_startTime, PermissionField.startTime);
    requireValue(_endMinute, PermissionField.endTime);

    // As for one-time: with a date or time missing, a harmless schedule is
    // validated and only the fields that do not depend on it are kept.
    final schedule = _schedule;
    final today = localNow;
    final shared = validateNewRecurringPermission(
      NewRecurringPermission(
        guestName: _guestName,
        gateId: _gateId ?? '',
        schedule:
            schedule ??
            RecurringSchedule(
              firstDate: today,
              lastDate: today.add(const Duration(days: 6)),
              daysOfWeek: _daysOfWeek,
              startMinute: 0,
              endMinute: RecurringSchedule.minutesPerDay,
            ),
        maxOpenings: openings ?? PermissionLimits.minOpenings,
      ),
      now: _clock.now(),
      activeGates: _activeGates,
      location: _location,
    );
    for (final error in shared) {
      final independent =
          error.field == PermissionField.guestName ||
          error.field == PermissionField.gate ||
          error.field == PermissionField.maxOpenings ||
          (error.field == PermissionField.daysOfWeek &&
              error.code != PermissionFieldErrorCode.noWindowInRange);
      if (schedule == null && !independent) continue;
      errors.add(error);
    }
    return errors;
  }

  /// The errors to show now: "required" ones only after a Save attempt.
  List<PermissionFieldError> _visibleErrors() => [
    for (final error in _allErrors())
      if (_submitted || error.code != PermissionFieldErrorCode.required) error,
  ];

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
