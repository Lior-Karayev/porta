import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../../ai_draft/presentation/drafts_controller.dart';
import '../domain/permission.dart';
import '../domain/permission_failure.dart';
import '../domain/permission_validation.dart';
import 'create_permission_controller.dart';
import 'permission_labels.dart';
import 'permissions_controller.dart';

/// S-03 Create permission, one-time or recurring (FR-06, FR-07, P-F02 §10).
///
/// The form keeps everything the resident entered when a save fails, and
/// Save is disabled while saving, so a double tap sends one request
/// (AC-01.4, AC-01.5). After a confirmed save, S-05 Share invitation
/// replaces this screen when the app is built with P-F03, so sharing is
/// Save → Share (§8.4, PD-F02-25); its "Done" opens S-04. Without P-F03,
/// S-04 opens directly.
class CreatePermissionScreen extends StatefulWidget {
  /// Creates the screen. Tests may pass a [controller]; otherwise one is
  /// built from the app's dependencies.
  const CreatePermissionScreen({super.key, this.controller, this.draftId});

  /// A controller to use instead of building one.
  final CreatePermissionController? controller;

  /// A saved P-F06 draft to convert (`/permissions/new?draftId=…`, §8.3).
  final String? draftId;

  @override
  State<CreatePermissionScreen> createState() => _CreatePermissionScreenState();
}

class _CreatePermissionScreenState extends State<CreatePermissionScreen> {
  late final CreatePermissionController _controller =
      widget.controller ??
      _build(context.read<AppDependencies>(), widget.draftId);

  // The limit field is changed by the type switch too (2 ↔ 20), so it needs
  // a text controller rather than an initial value.
  late final TextEditingController _openings = TextEditingController(
    text: _controller.openingsText,
  );

  static CreatePermissionController _build(
    AppDependencies deps,
    String? draftId,
  ) => CreatePermissionController(
    repository: deps.permissionRepository!,
    gates: deps.gateRepository,
    community: deps.communityContext!,
    clock: deps.clock,
    draftId: draftId,
    drafts: deps.draftRepository,
    draftOwnerId: () => deps.draftContext().ownerUserId,
    recurringAvailable: deps.permissionFeatures.recurring,
  );

  @override
  void dispose() {
    _openings.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final list = context.read<PermissionsController>();
    final view = await _controller.save();
    // Also when the resident has left the screen, and when the answer was
    // lost: the server may have saved, and the list then shows it.
    if (view != null || _controller.failure is PermissionUnavailableFailure) {
      list.load();
    }
    if (view == null || !mounted) return;
    if (_controller.draftId != null) {
      // The draft is gone (or kept, with a notice): refresh Home's list.
      context.read<DraftsController>().load();
    }
    final l10n = context.l10n;
    final notice = switch (_controller.notice) {
      DraftConversionNotice.alreadyConverted => l10n.draftAlreadyConverted,
      DraftConversionNotice.draftNotRemoved => l10n.draftNotRemoved,
      null => null,
    };
    if (notice != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(notice)));
    }
    if (context.read<AppDependencies>().invitationRepository != null) {
      context.pushReplacementNamed(
        AppRoutes.shareInvitation,
        pathParameters: {'permissionId': view.id},
        queryParameters: {'created': '1'},
      );
      return;
    }
    context.pushReplacementNamed(
      AppRoutes.permissionDetails,
      pathParameters: {'permissionId': view.id},
    );
  }

  void _setType(PermissionType type) {
    _controller.setType(type);
    if (_openings.text != _controller.openingsText) {
      _openings.text = _controller.openingsText;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.createPermissionTitle)),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final c = _controller;
          if (c.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (c.loadFailed) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Banner(
                    text: c.failure?.code == 'permission-not-allowed'
                        ? l10n.permissionNotAllowed
                        : l10n.permissionFormLoadFailed,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const Key('reloadForm'),
                    onPressed: c.reload,
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            );
          }
          if (c.recurringBlocked) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: _Banner(text: l10n.permissionRecurringNotYet),
            );
          }
          String? error(PermissionField field) {
            final code = c.errorFor(field);
            return code == null
                ? null
                : l10n.permissionFieldError(
                    code,
                    field: field,
                    recurring: c.isRecurring,
                  );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (c.draftMissing) ...[
                _Banner(text: l10n.draftNoLongerExists),
                const SizedBox(height: 12),
              ],
              if (c.timeZoneUnavailable)
                _Banner(text: l10n.errTimeZoneUnavailable)
              else if (c.zoneName case final zone?)
                Text(l10n.permissionTimeZoneNote(zone)),
              if (c.recurringAvailable) ...[
                const SizedBox(height: 12),
                SegmentedButton<PermissionType>(
                  key: const Key('permissionType'),
                  segments: [
                    ButtonSegment(
                      value: PermissionType.oneTime,
                      label: Text(l10n.typeOneTime),
                    ),
                    ButtonSegment(
                      value: PermissionType.recurring,
                      label: Text(l10n.typeRecurring),
                    ),
                  ],
                  selected: {c.type},
                  onSelectionChanged: (selection) => _setType(selection.single),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('guestName'),
                initialValue: c.guestName,
                decoration: InputDecoration(
                  labelText: l10n.fieldGuestName,
                  errorText: error(PermissionField.guestName),
                ),
                textInputAction: TextInputAction.next,
                onChanged: c.setGuestName,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('gate'),
                initialValue: c.gateId,
                decoration: InputDecoration(
                  labelText: l10n.fieldGate,
                  errorText: error(PermissionField.gate),
                ),
                hint: Text(l10n.pleaseChoose),
                items: [
                  for (final gate in c.activeGates)
                    DropdownMenuItem(value: gate.id, child: Text(gate.name)),
                ],
                onChanged: c.setGate,
              ),
              const SizedBox(height: 12),
              if (c.isRecurring)
                ..._recurringFields(context, c, error)
              else ...[
                _DateTimeRow(
                  keyPrefix: 'start',
                  label: l10n.fieldValidFrom,
                  date: c.startDate,
                  time: c.startTime,
                  errorText: error(PermissionField.validFrom),
                  onDate: c.setStartDate,
                  onTime: c.setStartTime,
                  now: c.localNow,
                ),
                const SizedBox(height: 12),
                _DateTimeRow(
                  keyPrefix: 'end',
                  label: l10n.fieldValidUntil,
                  date: c.endDate,
                  time: c.endTime,
                  errorText: error(PermissionField.validUntil),
                  onDate: c.setEndDate,
                  onTime: c.setEndTime,
                  now: c.localNow,
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('maxOpenings'),
                controller: _openings,
                decoration: InputDecoration(
                  labelText: l10n.fieldMaxOpenings,
                  errorText: error(PermissionField.maxOpenings),
                ),
                keyboardType: TextInputType.number,
                onChanged: c.setOpeningsText,
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                key: const Key('notifyOnEntry'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.fieldNotifyOnEntry),
                value: c.notifyOnEntry,
                onChanged: c.setNotifyOnEntry,
              ),
              const SizedBox(height: 8),
              if (c.failure case final failure?)
                _Banner(text: _failureText(l10n, failure.code)),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('savePermission'),
                onPressed: c.canSave ? _save : null,
                child: c.isSaving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        c.failure == null ? l10n.savePermission : l10n.retry,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The recurring part of the form (FR-07): first and last day, weekdays,
  /// and the daily hours. All values are local to the community.
  List<Widget> _recurringFields(
    BuildContext context,
    CreatePermissionController c,
    String? Function(PermissionField) error,
  ) {
    final l10n = context.l10n;
    final localeName = Localizations.localeOf(context).toLanguageTag();
    final firstDay = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _Field(
              label: l10n.fieldStartDate,
              errorText: error(PermissionField.startDate),
              child: _DateButton(
                buttonKey: const Key('firstDate'),
                date: c.startDate,
                now: c.localNow,
                onDate: c.setStartDate,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Field(
              label: l10n.fieldEndDate,
              errorText: error(PermissionField.endDate),
              child: _DateButton(
                buttonKey: const Key('lastDate'),
                date: c.endDate,
                now: c.localNow,
                onDate: c.setEndDate,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _Field(
        label: l10n.fieldDays,
        errorText: error(PermissionField.daysOfWeek),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final day in weekdayOrder(firstDay))
              FilterChip(
                key: Key('day-$day'),
                label: Text(weekdayName(day, localeName)),
                selected: c.daysOfWeek.contains(day),
                onSelected: (_) => c.toggleDay(day),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _Field(
              label: l10n.fieldStartTime,
              errorText: error(PermissionField.startTime),
              child: _TimeButton(
                buttonKey: const Key('dailyStart'),
                time: c.startTime,
                now: c.localNow,
                onTime: c.setStartTime,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Field(
              label: l10n.fieldEndTime,
              errorText: error(PermissionField.endTime),
              child: c.endOfDay
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('24:00', textDirection: TextDirection.ltr),
                    )
                  : _TimeButton(
                      buttonKey: const Key('dailyEnd'),
                      time: c.endTime,
                      now: c.localNow,
                      onTime: c.setEndTime,
                    ),
            ),
          ),
        ],
      ),
      CheckboxListTile(
        key: const Key('endOfDay'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(l10n.fieldEndOfDay),
        value: c.endOfDay,
        onChanged: (value) => c.setEndOfDay(value ?? false),
      ),
    ];
  }

  static String _failureText(AppLocalizations l10n, String code) =>
      switch (code) {
        'permission-not-allowed' => l10n.permissionNotAllowed,
        'permission-invalid' => l10n.permissionRefused,
        'permission-request-reused' => l10n.permissionRequestReused,
        'permission-unavailable' => l10n.permissionSaveOffline,
        _ => l10n.errorUnexpected,
      };
}

/// A labelled field with an error line, around any child.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child, this.errorText});

  final String label;
  final String? errorText;
  final Widget child;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(
      labelText: label,
      errorText: errorText,
      errorMaxLines: 3,
    ),
    child: child,
  );
}

/// A date and a time button for one end of a one-time window.
class _DateTimeRow extends StatelessWidget {
  const _DateTimeRow({
    required this.keyPrefix,
    required this.label,
    required this.date,
    required this.time,
    required this.errorText,
    required this.onDate,
    required this.onTime,
    required this.now,
  });

  final String keyPrefix;
  final String label;
  final FormDate? date;
  final FormTime? time;
  final String? errorText;
  final ValueChanged<DateTime> onDate;
  final void Function(int hour, int minute) onTime;

  /// "Now" on the community's wall clock; the pickers start here.
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return _Field(
      label: label,
      errorText: errorText,
      child: Row(
        children: [
          Expanded(
            child: _DateButton(
              buttonKey: Key('${keyPrefix}Date'),
              date: date,
              now: now,
              onDate: onDate,
            ),
          ),
          Expanded(
            child: _TimeButton(
              buttonKey: Key('${keyPrefix}Time'),
              time: time,
              now: now,
              onTime: onTime,
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens a date picker that starts at [now] (community wall clock).
class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.buttonKey,
    required this.date,
    required this.now,
    required this.onDate,
  });

  final Key buttonKey;
  final FormDate? date;
  final DateTime now;
  final ValueChanged<DateTime> onDate;

  @override
  Widget build(BuildContext context) {
    final date = this.date;
    final text = date == null
        ? context.l10n.pickDate
        : MaterialLocalizations.of(context)
              .formatCompactDate(DateTime(date.year, date.month, date.day));
    return TextButton.icon(
      key: buttonKey,
      icon: const Icon(Icons.calendar_today),
      label: Text(text),
      onPressed: () async {
        final today = DateTime(now.year, now.month, now.day);
        // A recurring range may start in the past (PD-F02-24); the
        // validators decide what is allowed.
        final first = today.subtract(const Duration(days: 366));
        final last = today.add(const Duration(days: 2 * 366));
        // A draft may name a date outside the calendar. The picker cannot
        // open on it, so it starts at the nearest day.
        var initial = date == null
            ? today
            : DateTime(date.year, date.month, date.day);
        if (initial.isBefore(first)) initial = first;
        if (initial.isAfter(last)) initial = last;
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: first,
          lastDate: last,
        );
        if (picked != null) onDate(picked);
      },
    );
  }
}

/// Opens a 24-hour time picker that starts at [now] (community wall clock).
class _TimeButton extends StatelessWidget {
  const _TimeButton({
    required this.buttonKey,
    required this.time,
    required this.now,
    required this.onTime,
  });

  final Key buttonKey;
  final FormTime? time;
  final DateTime now;
  final void Function(int hour, int minute) onTime;

  @override
  Widget build(BuildContext context) {
    final time = this.time;
    final text = time == null
        ? context.l10n.pickTime
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay(hour: time.hour, minute: time.minute),
            alwaysUse24HourFormat: true,
          );
    return TextButton.icon(
      key: buttonKey,
      icon: const Icon(Icons.schedule),
      label: Text(text, textDirection: TextDirection.ltr),
      onPressed: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: time == null
              ? TimeOfDay(hour: now.hour, minute: now.minute)
              : TimeOfDay(hour: time.hour, minute: time.minute),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
        if (picked != null) onTime(picked.hour, picked.minute);
      },
    );
  }
}

/// A message box for form-level problems.
class _Banner extends StatelessWidget {
  const _Banner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
    );
  }
}
