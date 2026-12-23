import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/draft_conversion.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../domain/draft.dart';
import 'ai_reason_line.dart';
import 'draft_editor_args.dart';
import 'draft_editor_controller.dart';
import 'draft_labels.dart';
import 'drafts_controller.dart';

/// S-13b Draft editor.
///
/// A form that mirrors the permission form (S-03) but belongs to P-F06: it
/// edits a *draft* and never creates a permission (AC-13.23). Fields the
/// engine filled carry a ✦; empty fields say "Please choose" with the reason;
/// values outside the limits show an inline error and block "Save draft".
///
/// Open a new draft with [args], or a saved one with [savedDraftId].
class DraftEditorScreen extends StatefulWidget {
  /// Creates the editor. With neither argument it opens a blank draft.
  const DraftEditorScreen({super.key, this.args, this.savedDraftId});

  /// The new draft to open (from S-13).
  final DraftEditorArgs? args;

  /// The id of a saved draft to open (from S-13a).
  final String? savedDraftId;

  @override
  State<DraftEditorScreen> createState() => _DraftEditorScreenState();
}

class _DraftEditorScreenState extends State<DraftEditorScreen> {
  DraftEditorController? _controller;
  bool _notFound = false;
  final TextEditingController _guest = TextEditingController();
  final TextEditingController _openings = TextEditingController();

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final deps = context.read<AppDependencies>();
    final savedId = widget.savedDraftId;
    if (savedId == null) {
      _attach(
        DraftEditorController.fromArgs(
          args: widget.args ?? const DraftEditorArgs.blank(),
          repository: deps.draftRepository,
          context: deps.draftContext,
          clock: deps.clock,
        ),
      );
      return;
    }
    final saved = await deps.draftRepository.get(
      id: savedId,
      ownerUserId: deps.draftContext().ownerUserId,
    );
    if (!mounted) return;
    if (saved == null) {
      setState(() => _notFound = true);
      return;
    }
    _attach(
      DraftEditorController.fromSaved(
        saved: saved,
        repository: deps.draftRepository,
        context: deps.draftContext,
        clock: deps.clock,
      ),
    );
  }

  void _attach(DraftEditorController controller) {
    _guest.text = controller.guestName;
    _openings.text = controller.openings;
    if (mounted) {
      setState(() => _controller = controller);
    } else {
      _controller = controller;
    }
  }

  @override
  void dispose() {
    _guest.dispose();
    _openings.dispose();
    _controller?.dispose();
    super.dispose();
  }

  Future<bool> _confirmDiscard() async {
    final l10n = context.l10n;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.draftDiscardTitle),
        content: Text(l10n.draftDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.keepEditing),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.discard),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<void> _save(DraftEditorController controller) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final drafts = context.read<DraftsController>();
    final router = GoRouter.of(context);
    final saved = await controller.save();
    if (!mounted) return;
    if (!saved) return; // the failure message is shown in the form
    await drafts.load();
    messenger.showSnackBar(SnackBar(content: Text(l10n.draftSaved)));
    router.goNamed(AppRoutes.drafts);
  }

  /// The P-F02 hook, or null when P-F02 is not wired.
  DraftConversionLauncher? get _launcher =>
      context.read<AppDependencies>().draftConversionLauncher;

  /// A draft can be converted when it is stored and unchanged, or when it
  /// can be saved first.
  bool _canConvert(DraftEditorController controller) =>
      !controller.isSaving &&
      (controller.canSave || (controller.isSaved && !controller.isDirty));

  /// Saves the draft if needed, then hands its ID to P-F02 (§8.3). The
  /// draft becomes a permission only on S-03, after the resident saves.
  Future<void> _convert(DraftEditorController controller) async {
    final launcher = _launcher;
    final drafts = context.read<DraftsController>();
    if (launcher == null) return;
    if (controller.isDirty || !controller.isSaved) {
      if (!await controller.save() || !mounted) return;
      await drafts.load();
      if (!mounted) return;
    }
    final id = controller.savedId;
    if (id != null) launcher(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final controller = _controller;
    if (controller == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.draftEditorTitle)),
        body: Center(
          child: _notFound
              ? Text(l10n.draftsLoadFailed)
              : const CircularProgressIndicator(),
        ),
      );
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => PopScope(
        canPop: !controller.isDirty,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final navigator = Navigator.of(context);
          if (await _confirmDiscard() && mounted) navigator.pop();
        },
        child: Scaffold(
          appBar: AppBar(title: Text(l10n.draftEditorTitle)),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _Banner(controller: controller),
                const SizedBox(height: 16),
                _TypeField(controller: controller),
                const SizedBox(height: 16),
                _GuestField(controller: controller, text: _guest),
                const SizedBox(height: 16),
                _GateField(controller: controller),
                const SizedBox(height: 16),
                if (controller.type == DraftPermissionType.oneTime) ...[
                  _DateTimeTile(
                    controller: controller,
                    field: DraftField.validFrom,
                    value: controller.validFrom,
                    onChanged: controller.setValidFrom,
                  ),
                  _DateTimeTile(
                    controller: controller,
                    field: DraftField.validUntil,
                    value: controller.validUntil,
                    onChanged: controller.setValidUntil,
                  ),
                ],
                if (controller.type == DraftPermissionType.recurring) ...[
                  _DateTile(
                    controller: controller,
                    field: DraftField.startDate,
                    value: controller.startDate,
                    onChanged: controller.setStartDate,
                  ),
                  _DateTile(
                    controller: controller,
                    field: DraftField.endDate,
                    value: controller.endDate,
                    onChanged: controller.setEndDate,
                  ),
                  _DaysField(controller: controller),
                  _TimeTile(
                    controller: controller,
                    field: DraftField.startTime,
                    value: controller.startTime,
                    onChanged: controller.setStartTime,
                  ),
                  _TimeTile(
                    controller: controller,
                    field: DraftField.endTime,
                    value: controller.endTime,
                    onChanged: controller.setEndTime,
                  ),
                ],
                const SizedBox(height: 8),
                _OpeningsField(controller: controller, text: _openings),
                const SizedBox(height: 24),
                _Status(controller: controller),
                if (controller.saveFailure != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      l10n.draftSaveFailed,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: const Icon(Icons.save_outlined),
                  label: Text(l10n.saveDraft),
                  onPressed: controller.canSave
                      ? () => _save(controller)
                      : null,
                ),
                // Only with P-F02 wired and a complete draft (AC-13.4,
                // AC-01.18).
                if (_launcher != null && controller.incompleteCount == 0) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('convertDraft'),
                    icon: const Icon(Icons.how_to_reg_outlined),
                    label: Text(l10n.draftCreatePermission),
                    onPressed: _canConvert(controller)
                        ? () => _convert(controller)
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// "✦ " in front of a label when the engine filled the field. The marker has
/// a screen-reader label, so it is not conveyed by the symbol alone.
class _Label extends StatelessWidget {
  const _Label({required this.controller, required this.field});

  final DraftEditorController controller;
  final DraftField field;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filled = controller.isFilledByEngine(field);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (filled)
          Semantics(
            label: l10n.filledByParser,
            child: ExcludeSemantics(
              child: Text(
                '✦ ',
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ),
          ),
        Text(l10n.fieldLabel(field)),
      ],
    );
  }
}

/// The line under an empty field (the reason, which already says "Please
/// choose") or an inline error.
String? _helper(BuildContext context, DraftEditorController c, DraftField f) {
  final l10n = context.l10n;
  final error = c.errors[f];
  if (error != null) return l10n.errorText(error);
  if (c.isChoosing(f)) {
    return l10n.reasonText(c.reasonFor(f), field: f);
  }
  return null;
}

class _Banner extends StatelessWidget {
  const _Banner({required this.controller});

  final DraftEditorController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final banner = controller.banner;
    final message = switch (banner) {
      DraftBanner.parser => l10n.draftEditorOfflineBanner,
      DraftBanner.remote => l10n.draftEditorRemoteBanner,
      DraftBanner.fellBack => l10n.draftEditorFellBackBanner,
      DraftBanner.blank => l10n.draftEditorBlankBanner,
      DraftBanner.notUnderstood => l10n.describeNotUnderstood,
      DraftBanner.unavailable => l10n.describeUnavailable,
      null => null,
    };
    final text = controller.originalText;
    return Card(
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.draftEditorEngine(l10n.sourceLabel(controller.source)),
              style: theme.textTheme.titleSmall,
            ),
            if (message != null) ...[const SizedBox(height: 4), Text(message)],
            AiReasonLine(
              reason: controller.fallbackReason,
              padding: const EdgeInsets.only(top: 8),
            ),
            if (text.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                l10n.draftEditorYourWords,
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              Text(text),
            ],
            if (controller.hasFilledByEngine) ...[
              const SizedBox(height: 12),
              Text(
                l10n.draftEditorFilledLegend,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TypeField extends StatelessWidget {
  const _TypeField({required this.controller});

  final DraftEditorController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final helper = _helper(context, controller, DraftField.type);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(controller: controller, field: DraftField.type),
        const SizedBox(height: 8),
        SegmentedButton<DraftPermissionType>(
          emptySelectionAllowed: true,
          showSelectedIcon: false,
          segments: [
            for (final type in DraftPermissionType.values)
              ButtonSegment(value: type, label: Text(l10n.typeLabel(type))),
          ],
          selected: {if (controller.type != null) controller.type!},
          onSelectionChanged: (selection) =>
              controller.setType(selection.isEmpty ? null : selection.first),
        ),
        if (helper != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(helper, style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }
}

class _GuestField extends StatelessWidget {
  const _GuestField({required this.controller, required this.text});

  final DraftEditorController controller;
  final TextEditingController text;

  @override
  Widget build(BuildContext context) {
    final error = controller.errors[DraftField.guestName];
    final helper = _helper(context, controller, DraftField.guestName);
    return TextField(
      controller: text,
      onChanged: controller.setGuestName,
      decoration: InputDecoration(
        label: _Label(controller: controller, field: DraftField.guestName),
        helperText: error == null ? helper : null,
        helperMaxLines: 2,
        errorText: error == null ? null : context.l10n.errorText(error),
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class _GateField extends StatelessWidget {
  const _GateField({required this.controller});

  final DraftEditorController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final helper = _helper(context, controller, DraftField.gate);
    return DropdownButtonFormField<String>(
      key: ValueKey(controller.gate),
      initialValue: controller.gate,
      isExpanded: true,
      hint: Text(l10n.pleaseChoose),
      items: [
        for (final name in controller.gateNames)
          DropdownMenuItem(value: name, child: Text(name)),
      ],
      onChanged: controller.setGate,
      decoration: InputDecoration(
        label: _Label(controller: controller, field: DraftField.gate),
        helperText: helper,
        helperMaxLines: 2,
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class _OpeningsField extends StatelessWidget {
  const _OpeningsField({required this.controller, required this.text});

  final DraftEditorController controller;
  final TextEditingController text;

  @override
  Widget build(BuildContext context) {
    final error = controller.errors[DraftField.maxOpenings];
    final helper = _helper(context, controller, DraftField.maxOpenings);
    return TextField(
      controller: text,
      keyboardType: TextInputType.number,
      onChanged: controller.setOpenings,
      decoration: InputDecoration(
        label: _Label(controller: controller, field: DraftField.maxOpenings),
        helperText: error == null ? helper : null,
        helperMaxLines: 2,
        errorText: error == null ? null : context.l10n.errorText(error),
        border: const OutlineInputBorder(),
      ),
    );
  }
}

/// A tappable row that shows a field's value, "Please choose", and the reason
/// or error under it. At least 56 dp high (NFR-17).
class _ValueTile extends StatelessWidget {
  const _ValueTile({
    required this.controller,
    required this.field,
    required this.valueText,
    required this.onTap,
  });

  final DraftEditorController controller;
  final DraftField field;
  final String? valueText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final error = controller.errors[field];
    final helper = _helper(context, controller, field);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(
            label: _Label(controller: controller, field: field),
            border: const OutlineInputBorder(),
            helperText: error == null ? helper : null,
            helperMaxLines: 2,
            errorText: error == null ? null : l10n.errorText(error),
            suffixIcon: const Icon(Icons.edit_calendar_outlined),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 24),
            child: Text(
              valueText ?? l10n.pleaseChoose,
              style: valueText == null
                  ? theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    )
                  : theme.textTheme.bodyLarge,
            ),
          ),
        ),
      ),
    );
  }
}

class _DateTimeTile extends StatelessWidget {
  const _DateTimeTile({
    required this.controller,
    required this.field,
    required this.value,
    required this.onChanged,
  });

  final DraftEditorController controller;
  final DraftField field;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    return _ValueTile(
      controller: controller,
      field: field,
      valueText: value == null ? null : formatDateTime(value!),
      onTap: () async {
        final base = value ?? DateTime.now();
        final date = await showDatePicker(
          context: context,
          initialDate: base,
          firstDate: DateTime(base.year - 1),
          lastDate: DateTime(base.year + 2),
        );
        if (date == null || !context.mounted) return;
        final time = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: base.hour, minute: base.minute),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
        if (time == null) return;
        onChanged(
          DateTime(date.year, date.month, date.day, time.hour, time.minute),
        );
      },
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.controller,
    required this.field,
    required this.value,
    required this.onChanged,
  });

  final DraftEditorController controller;
  final DraftField field;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    return _ValueTile(
      controller: controller,
      field: field,
      valueText: value == null ? null : formatDate(value!),
      onTap: () async {
        final base = value ?? DateTime.now();
        final date = await showDatePicker(
          context: context,
          initialDate: base,
          firstDate: DateTime(base.year - 1),
          lastDate: DateTime(base.year + 3),
        );
        if (date != null) onChanged(DateTime(date.year, date.month, date.day));
      },
    );
  }
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.controller,
    required this.field,
    required this.value,
    required this.onChanged,
  });

  final DraftEditorController controller;
  final DraftField field;
  final Duration? value;
  final ValueChanged<Duration> onChanged;

  @override
  Widget build(BuildContext context) {
    return _ValueTile(
      controller: controller,
      field: field,
      valueText: value == null ? null : formatClock(value!),
      onTap: () async {
        final base = value ?? const Duration(hours: 8);
        final time = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(
            hour: base.inHours % 24,
            minute: base.inMinutes % 60,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
        if (time != null) {
          onChanged(Duration(hours: time.hour, minutes: time.minute));
        }
      },
    );
  }
}

class _DaysField extends StatelessWidget {
  const _DaysField({required this.controller});

  final DraftEditorController controller;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final names = DateFormat.EEEE(locale).dateSymbols.WEEKDAYS; // Sunday first
    final helper = _helper(context, controller, DraftField.daysOfWeek);
    // Israeli week: Sunday first.
    const order = [
      DateTime.sunday,
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label(controller: controller, field: DraftField.daysOfWeek),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final day in order)
                FilterChip(
                  label: Text(names[day % 7]),
                  selected: controller.days.contains(day),
                  onSelected: (_) => controller.toggleDay(day),
                ),
            ],
          ),
          if (helper != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(helper, style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.controller});

  final DraftEditorController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final missing = controller.incompleteCount;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Chip(
        avatar: Icon(
          missing == 0 ? Icons.check_circle_outline : Icons.pending_outlined,
          size: 18,
        ),
        label: Text(
          missing == 0 ? l10n.draftComplete : l10n.draftIncomplete(missing),
        ),
      ),
    );
  }
}
