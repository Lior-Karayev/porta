import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/dependencies.dart';
import '../../../app/router.dart';
import '../../../core/l10n/l10n.dart';
import '../domain/ai_availability.dart';
import '../domain/ai_draft_service.dart';
import '../domain/draft_result.dart';
import 'ai_data_use_notice.dart';
import 'ai_reason_line.dart';
import 'describe_controller.dart';
import 'draft_editor_args.dart';

/// S-13 Describe in words.
///
/// The resident types a sentence (at most 300 characters). "Create draft"
/// asks the [AiDraftService]; "Start a blank draft" is always available.
/// Whatever happens, the typed text stays in the field, also when the
/// resident comes back from the editor (AC-13.14), and the way to the manual
/// editor stays open (FR-42).
class DescribeScreen extends StatefulWidget {
  /// Creates the screen.
  const DescribeScreen({super.key});

  @override
  State<DescribeScreen> createState() => _DescribeScreenState();
}

class _DescribeScreenState extends State<DescribeScreen> {
  final TextEditingController _text = TextEditingController();
  late final DescribeController _controller;
  late final AiAvailability? _availability;
  DraftInputProblem? _problem;

  @override
  void initState() {
    super.initState();
    final deps = context.read<AppDependencies>();
    _availability = deps.aiAvailability;
    _controller = DescribeController(
      service: deps.aiDraftService,
      context: deps.draftContext,
      clock: deps.clock,
      dataUse: deps.dataUseAcknowledgement,
    );
    _text.addListener(() => setState(() => _problem = null));
  }

  @override
  void dispose() {
    _text.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _createDraft() async {
    if (await _controller.mustShowNotice()) {
      if (!mounted) return;
      final choice = await showAiDataUseNotice(context);
      // Dismissed: nothing is created and the typed text stays.
      if (!mounted || choice == null) return;
      if (choice == AiNoticeChoice.accept) await _controller.acceptNotice();
      // "Use basic draft" is not remembered: the service makes no request
      // (not acknowledged) and the notice comes back at the next tap.
    }
    final outcome = await _controller.createDraft(_text.text);
    if (!mounted || outcome == null) return;
    if (outcome.next == DescribeNext.showInputProblem) {
      setState(() => _problem = outcome.inputProblem);
      return;
    }
    await _openEditor(outcome.editorArgs!);
  }

  Future<void> _openEditor(DraftEditorArgs args) async {
    await context.pushNamed(AppRoutes.draftEditor, extra: args);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.describeTitle)),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final busy = _controller.isBusy;
          final hasText = _text.text.trim().isNotEmpty;
          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(l10n.describeIntro, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 16),
                TextField(
                  controller: _text,
                  enabled: !busy,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: AiDraftService.maxTextLength,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    labelText: l10n.describeFieldLabel,
                    border: const OutlineInputBorder(),
                    errorText: _problem == null ? null : l10n.describeTooLong,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _controller.hasRemoteEngine
                      ? l10n.describeAiNotice
                      : l10n.describeOfflineNotice,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.describePrivacyHint,
                  style: theme.textTheme.bodySmall,
                ),
                RememberedAiReasonLine(
                  availability: _availability,
                  padding: const EdgeInsets.only(top: 12),
                ),
                const SizedBox(height: 24),
                if (busy)
                  Semantics(
                    liveRegion: true,
                    label: l10n.preparingDraft,
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(l10n.preparingDraft)),
                      ],
                    ),
                  )
                else
                  const SizedBox(height: 24),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: const Icon(Icons.auto_fix_high),
                  label: Text(l10n.createDraft),
                  onPressed: hasText && !busy ? _createDraft : null,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_note),
                  label: Text(l10n.startBlankDraft),
                  // Always available, and it makes no service call (AC-13.8).
                  onPressed: () => _openEditor(
                    DraftEditorArgs.blank(originalText: _text.text.trim()),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
