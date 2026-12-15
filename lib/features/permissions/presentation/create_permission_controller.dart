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

/// The state of S-03 for a one-time permission (FR-06, FD-02.03–FD-02.06).
///
/// The resident enters **wall-clock** dates and times in the community time
/// zone. Before saving, they are converted to instants with
/// [localToInstant] (FD-02.06), and the result is checked with the same
/// [validateNewOneTimePermission] the repository uses (FD-02.02).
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

  String _guestName = '';
  String? _gateId;
  ({int year, int month, int day})? _startDate;
  ({int hour, int minute})? _startTime;
  ({int year, int month, int day})? _endDate;
  ({int hour, int minute})? _endTime;
  String _openingsText = '${PermissionLimits.oneTimeDefaultOpenings}';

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
    final local = instantToLocal(now, location);
    // UTC only so the device's own zone cannot shift the wall-clock fields.
    return DateTime.utc(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
    );
  }

  /// The active gates of the community, sorted by name.
  List<Gate> get activeGates => _activeGates;

  /// The entered guest name.
  String get guestName => _guestName;

  /// The chosen gate ID, or null for "please choose".
  String? get gateId => _gateId;

  /// The chosen start date.
  ({int year, int month, int day})? get startDate => _startDate;

  /// The chosen start time.
  ({int hour, int minute})? get startTime => _startTime;

  /// The chosen end date.
  ({int year, int month, int day})? get endDate => _endDate;

  /// The chosen end time.
  ({int hour, int minute})? get endTime => _endTime;

  /// The opening-limit text as typed.
  String get openingsText => _openingsText;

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

  /// Sets the guest name.
  void setGuestName(String value) => _edit(() => _guestName = value);

  /// Chooses the gate.
  void setGate(String? gateId) => _edit(() => _gateId = gateId);

  /// Sets the start date (only year, month and day are used).
  void setStartDate(DateTime date) => _edit(
    () => _startDate = (year: date.year, month: date.month, day: date.day),
  );

  /// Sets the start time.
  void setStartTime(int hour, int minute) =>
      _edit(() => _startTime = (hour: hour, minute: minute));

  /// Sets the end date (only year, month and day are used).
  void setEndDate(DateTime date) => _edit(
    () => _endDate = (year: date.year, month: date.month, day: date.day),
  );

  /// Sets the end time.
  void setEndTime(int hour, int minute) =>
      _edit(() => _endTime = (hour: hour, minute: minute));

  /// Sets the opening limit as typed.
  void setOpeningsText(String value) => _edit(() => _openingsText = value);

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
    final input = _buildInput();
    if (input == null) {
      _notify();
      return null;
    }
    _saving = true;
    _notify();
    try {
      final view = await _repository.createOneTimePermission(
        input: input,
        clientRequestId: _requestId,
      );
      return view;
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

  /// The wall-clock start and end, when both date and time are chosen.
  LocalDateTime? _local(
    ({int year, int month, int day})? date,
    ({int hour, int minute})? time,
  ) {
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

  /// Converts the form into input for the repository, or null when a value
  /// is missing or cannot be converted.
  NewOneTimePermission? _buildInput() {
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
    );
  }

  /// Every current problem, before the "required" filter.
  List<PermissionFieldError> _allErrors() {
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

    final openings = _openings;
    if (openings == null) {
      errors.add(
        const PermissionFieldError(
          PermissionField.maxOpenings,
          PermissionFieldErrorCode.outOfRange,
        ),
      );
    }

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
    return [...errors, ..._serverErrors];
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
