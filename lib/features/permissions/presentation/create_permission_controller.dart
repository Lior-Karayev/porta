import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/errors/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/rules/permission_limits.dart';
import '../../../core/time/clock.dart';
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
class CreatePermissionController extends ChangeNotifier {
  /// Creates the controller and starts loading the community and its gates.
  CreatePermissionController({
    required this._repository,
    required this._gates,
    required this._community,
    required this._clock,
    this._newRequestId = newClientRequestId,
  }) : _requestId = _newRequestId() {
    _initialise();
  }

  final PermissionRepository _repository;
  final GateRepository _gates;
  final CommunityContext _community;
  final Clock _clock;
  final String Function() _newRequestId;

  String _requestId;
  bool _newIdOnNextEdit = false;

  bool _loading = true;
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
  bool get timeZoneUnavailable => !_loading && _location == null;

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

  /// The error to show under [field], or null.
  PermissionFieldErrorCode? errorFor(PermissionField field) {
    for (final error in _visibleErrors()) {
      if (error.field == field) return error.code;
    }
    return null;
  }

  /// Whether Save can be tapped now.
  bool get canSave =>
      !_loading && !_saving && _location != null && _visibleErrors().isEmpty;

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

  // --- save ----------------------------------------------------------------

  /// Saves the permission. Returns the saved view, or null when nothing was
  /// saved (errors are then shown through [errorFor] and [failure]).
  Future<PermissionView?> save() async {
    if (_saving) return null;
    _submitted = true;
    _failure = null;
    if (!canSave) {
      _notify();
      return null;
    }
    final oneTime = isRecurring ? null : _buildOneTime();
    final recurring = isRecurring ? _buildRecurring() : null;
    if (oneTime == null && recurring == null) {
      _notify();
      return null;
    }
    _saving = true;
    _notify();
    try {
      return oneTime != null
          ? await _repository.createOneTimePermission(
              input: oneTime,
              clientRequestId: _requestId,
            )
          : await _repository.createRecurringPermission(
              input: recurring!,
              clientRequestId: _requestId,
            );
    } on PermissionValidationFailure catch (failure) {
      _serverErrors = failure.errors;
      _newIdOnNextEdit = true;
    } on AppFailure catch (failure) {
      // The data stays in the form and Retry sends the same request ID
      // (AC-01.4). Editing a field first makes it a new request.
      _failure = failure;
      _newIdOnNextEdit = true;
    } finally {
      _saving = false;
      _notify();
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
      // Only one active gate: choose it for the resident (FD-02.03).
      if (_activeGates.length == 1) _gateId = _activeGates.single.id;
    } on AppFailure catch (failure) {
      _failure = failure;
    }
    _loading = false;
    _notify();
  }

  void _edit(void Function() change) {
    change();
    _serverErrors = const [];
    _failure = null;
    if (_newIdOnNextEdit) {
      _requestId = _newRequestId();
      _newIdOnNextEdit = false;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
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
