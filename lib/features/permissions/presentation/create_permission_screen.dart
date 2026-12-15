import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../domain/permission_validation.dart';
import 'create_permission_controller.dart';
import 'permission_labels.dart';
import 'permissions_controller.dart';

/// S-03 Create permission, one-time part (FR-06, P-F02 §10).
///
/// The form keeps everything the resident entered when a save fails, and
/// Save is disabled while saving, so a double tap sends one request
/// (AC-01.4, AC-01.5). After a confirmed save, S-04 opens (§8.4: S-05 comes
/// with P-F03).
class CreatePermissionScreen extends StatefulWidget {
  /// Creates the screen. Tests may pass a [controller]; otherwise one is
  /// built from the app's dependencies.
  const CreatePermissionScreen({super.key, this.controller});

  /// A controller to use instead of building one.
  final CreatePermissionController? controller;

  @override
  State<CreatePermissionScreen> createState() => _CreatePermissionScreenState();
}

class _CreatePermissionScreenState extends State<CreatePermissionScreen> {
  late final CreatePermissionController _controller =
      widget.controller ?? _build(context.read<AppDependencies>());

  static CreatePermissionController _build(AppDependencies deps) =>
      CreatePermissionController(
        repository: deps.permissionRepository!,
        gates: deps.gateRepository,
        community: deps.communityContext!,
        clock: deps.clock,
      );

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final view = await _controller.save();
    if (view == null || !mounted) return;
    context.read<PermissionsController>().load();
    context.pushReplacementNamed(
      AppRoutes.permissionDetails,
      pathParameters: {'permissionId': view.id},
    );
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
          String? error(PermissionField field) {
            final code = c.errorFor(field);
            return code == null ? null : l10n.permissionFieldError(code);
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (c.timeZoneUnavailable)
                _Banner(text: l10n.errTimeZoneUnavailable)
              else if (c.zoneName case final zone?)
                Text(l10n.permissionTimeZoneNote(zone)),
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
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('maxOpenings'),
                initialValue: c.openingsText,
                decoration: InputDecoration(
                  labelText: l10n.fieldMaxOpenings,
                  errorText: error(PermissionField.maxOpenings),
                ),
                keyboardType: TextInputType.number,
                onChanged: c.setOpeningsText,
              ),
              const SizedBox(height: 16),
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

  static String _failureText(AppLocalizations l10n, String code) =>
      switch (code) {
        'permission-not-allowed' => l10n.permissionNotAllowed,
        'permission-request-reused' => l10n.permissionRequestReused,
        'permission-unavailable' => l10n.permissionSaveOffline,
        _ => l10n.errorUnexpected,
      };
}

/// A date button and a time button for one end of the window.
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
  final ({int year, int month, int day})? date;
  final ({int hour, int minute})? time;
  final String? errorText;
  final ValueChanged<DateTime> onDate;
  final void Function(int hour, int minute) onTime;

  /// "Now" on the community's wall clock; the pickers start here.
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final localizations = MaterialLocalizations.of(context);
    final date = this.date;
    final time = this.time;
    final dateText = date == null
        ? l10n.pickDate
        : localizations.formatCompactDate(
            DateTime(date.year, date.month, date.day),
          );
    final timeText = time == null
        ? l10n.pickTime
        : localizations.formatTimeOfDay(
            TimeOfDay(hour: time.hour, minute: time.minute),
            alwaysUse24HourFormat: true,
          );
    return InputDecorator(
      decoration: InputDecoration(labelText: label, errorText: errorText),
      child: Row(
        children: [
          Expanded(
            child: TextButton.icon(
              key: Key('${keyPrefix}Date'),
              icon: const Icon(Icons.calendar_today),
              label: Text(dateText),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: date == null
                      ? now
                      : DateTime(date.year, date.month, date.day),
                  firstDate: now.subtract(const Duration(days: 7)),
                  lastDate: now.add(const Duration(days: 366)),
                );
                if (picked != null) onDate(picked);
              },
            ),
          ),
          Expanded(
            child: TextButton.icon(
              key: Key('${keyPrefix}Time'),
              icon: const Icon(Icons.schedule),
              label: Text(timeText, textDirection: TextDirection.ltr),
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: time == null
                      ? TimeOfDay.fromDateTime(now)
                      : TimeOfDay(hour: time.hour, minute: time.minute),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(alwaysUse24HourFormat: true),
                    child: child!,
                  ),
                );
                if (picked != null) onTime(picked.hour, picked.minute);
              },
            ),
          ),
        ],
      ),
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
