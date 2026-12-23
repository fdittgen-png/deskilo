// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1867 — the guide draft editor, inside the local workbench.
//
// The author sees each step as the reader will, writes the words of
// instructions and manual steps, marks steps optional, and saves the
// guide as a file. Actions, expected outcomes and recovery come from the
// compiler and are not editable here: a draft cannot be made to expect
// an outcome its action does not have, or to skip a command silently.
// "Start the guide" follows the draft on the live app (guide_host.dart,
// owner decision 2026-10-03: built in DesKilo now); publishing it (#1859)
// is not part of this screen.

import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../domain/action_registry.dart' show uiRoutes;
import '../../guide/guide_codec.dart';
import '../../guide/guide_destination.dart';
import '../../guide/guide_session.dart';
import '../../providers/recorder_providers.dart';
import '../guide_host/guide_step_text.dart'
    show guideDestinationLabel, guideStepText;
import '../recorder_labels.dart';
import '../recording_export.dart';

class GuideDraftScreen extends ConsumerStatefulWidget {
  const GuideDraftScreen({super.key, required this.guide, this.libraryId});

  final TaskGuide guide;

  /// The id of the library guide being edited; null for a new draft.
  final String? libraryId;

  @override
  ConsumerState<GuideDraftScreen> createState() => _GuideDraftScreenState();
}

class _GuideDraftScreenState extends ConsumerState<GuideDraftScreen> {
  late List<GuideStep> _steps = widget.guide.steps;
  late final _title = TextEditingController(text: widget.guide.title ?? '');
  String? _libraryId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _libraryId = widget.libraryId;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  TaskGuide get _guide => TaskGuide(
    actionContractVersion: widget.guide.actionContractVersion,
    title: _title.text.trim().isEmpty ? null : _title.text.trim(),
    sourceDigest: widget.guide.sourceDigest,
    steps: _steps,
  );

  void _replace(GuideStep step) => setState(() {
    _steps = [for (final s in _steps) if (s.id == step.id) step else s];
  });

  Future<void> _editText(GuideStep step) async {
    final text = await showTask<String>(
      context,
      size: TaskSize.short,
      builder: (_) => _TextDialog(initial: step.text ?? ''),
    );
    if (text == null) return;
    final clean = text.trim();
    _replace(
      GuideStep(
        id: step.id,
        kind: step.kind,
        action: step.action,
        expectedOutcomes: step.expectedOutcomes,
        text: clean.isEmpty ? null : clean,
        optional: step.optional,
        recovery: step.recovery,
        manualCategory: step.manualCategory,
        target: step.target,
        label: step.label,
        destination: step.destination,
      ),
    );
  }

  /// Follows this draft on the live app. Only a runnable guide starts:
  /// one this build fully understands, in a scope that allows it.
  void _start({GuideStep? at}) {
    final l10n = context.l10n;
    final decoded = decodeGuideText(encodeGuideText(_guide));
    final messenger = ScaffoldMessenger.of(context);
    if (!decoded.runnable) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.guideStartNotRunnable,
          ),
        ),
      );
      return;
    }
    if (_steps.any((step) => guideStepRoute(_steps, step) == null)) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.guideHostDestinationMissing,
          ),
        ),
      );
      return;
    }
    if (!ref.read(guideSessionProvider.notifier).start(decoded.guide!)) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.guideStartRefused,
          ),
        ),
      );
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (at != null) ref.read(guideSessionProvider.notifier).visit(at.id);
    final route = _steps.isEmpty
        ? null
        : guideStepRoute(_steps, at ?? _steps.first);
    Navigator.of(context).popUntil((route) => route.isFirst);
    // Of a record page the list opens: the reader chooses the record.
    final entry = route == null ? null : guideEntryOf(route);
    if (router != null && entry != null) router.go(entry);
  }

  /// Puts the draft in the library: a new guide, or the changes of the
  /// one being edited. The guide is kept on this device for this account
  /// and can be started again from the task wizard.
  Future<void> _addToLibrary() async {
    final store = ref.read(guideStoreProvider);
    final l10n = context.l10n;
    if (store == null || _saving) return;
    setState(() => _saving = true);
    try {
      final id = _libraryId;
      if (id == null) {
        _libraryId = await store.add(_guide);
      } else {
        await store.replace(id, _guide);
      }
      ref.invalidate(myGuidesProvider);
      if (!mounted) return;
      AppSnack.success(
        context,
        l10n.taskWizardGuideAdded,
      );
      Navigator.of(context).pop();
    } on Object catch (caught, caughtStack) {
      TraceLogger.instance.log(TraceLevel.info, 'task_recorder', 'guide_draft_screen: Object handled', error: caught, stackTrace: caughtStack);
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.error(
        context,
        l10n.taskWizardGuideNotSaved,
      );
    }
  }

  Future<void> _save() async {
    final text = encodeGuideText(_guide);
    final valid = decodeGuideText(text).accepted;
    await saveAndTell(
      context,
      ref,
      bytes: valid ? Uint8List.fromList(utf8.encode(text)) : null,
      fileName: 'deskilo-guide.json',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: pageBar(context, title: l10n.taskGuideTitle),
      body: ListView(
        padding: AppSpacing.gutterAll,
        children: [
          Text(
            l10n.taskGuideIntro,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            key: const ValueKey('guide-title-field'),
            controller: _title,
            maxLength: const GuideLimits().maxTitleLength,
            label: l10n.taskWizardGuideName,
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final step in _steps)
            _StepCard(
              step: step,
              onEdit: () => _editText(step),
              onOpen:
                  guideStepRoute(_steps, step) == null ||
                      GoRouter.maybeOf(context) == null
                  ? null
                  : () => _start(at: step),
              destination: guideStepRoute(_steps, step),
              onDestination: (value) =>
                  _replace(step.copyWith(destination: value)),
              onOptional: (v) => _replace(step.copyWith(optional: v)),
            ),
          const SizedBox(height: AppSpacing.md),
          if (ref.watch(guideStoreProvider) != null) ...[
            FilledButton.icon(
              key: const ValueKey('guide-add-library'),
              onPressed: _saving ? null : _addToLibrary,
              icon: const Icon(Icons.library_add_outlined),
              label: Text(
                _libraryId == null
                    ? (l10n.taskWizardAddToGuides)
                    : (l10n.taskWizardSaveChanges),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          OutlinedButton.icon(
            key: const ValueKey('guide-start'),
            onPressed: _start,
            icon: const Icon(Icons.assistant_navigation),
            label: Text(l10n.guideStart),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            key: const ValueKey('guide-save'),
            onPressed: _save,
            icon: const Icon(Icons.download),
            label: Text(l10n.taskGuideSave),
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.step,
    required this.onEdit,
    required this.onOptional,
    required this.destination,
    required this.onDestination,
    required this.onOpen,
  });

  final GuideStep step;
  final VoidCallback? onEdit;
  final ValueChanged<bool> onOptional;
  final String? destination;
  final ValueChanged<String> onDestination;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = guideStepText(l10n, step);
    final waits = step.isCommand
        ? l10n.taskGuideWaitsFor(
                step.expectedOutcomes
                    .map((o) => outcomeLabel(l10n, o) ?? o)
                    .join(' / '),
              )
        : null;
    final recovery = step.recovery.isEmpty
        ? null
        : l10n.taskGuideRecovery;
    return Card(
      key: ValueKey('guide-step-${step.id}'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (onEdit != null)
                  IconButton(
                    key: ValueKey('guide-edit-${step.id}'),
                    tooltip: l10n.taskGuideEditText,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: onEdit,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            AppDropdownField<String>(
              key: ValueKey('guide-destination-${step.id}-$destination'),
              value: destination,
              label: l10n.guideHostDestination,
              helper: destination == null
                  ? (l10n.guideHostDestinationMissing)
                  : null,
              items: [
                for (final page in ({
                  ...uiRoutes.where(isGuideDestination),
                  ...guideMeDestinations,
                }.toList()..sort()))
                  (page, guideDestinationLabel(l10n, page)),
              ],
              onChanged: (value) {
                if (value != null) onDestination(value);
              },
            ),
            if (onOpen != null)
              TextButton.icon(
                key: ValueKey('guide-preview-${step.id}'),
                onPressed: onOpen,
                icon: const Icon(Icons.open_in_new),
                label: Text(l10n.guideHostShowMe),
              ),
            ?(waits == null ? null : Text(waits)),
            ?(recovery == null ? null : Text(recovery)),
            AppSwitchRow(
              key: ValueKey('guide-optional-${step.id}'),
              title: l10n.taskGuideOptional,
              value: step.optional,
              onChanged: onOptional,
            ),
          ],
        ),
      ),
    );
  }
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.initial});

  final String initial;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    return TaskChoice(
      title: l10n.taskGuideEditText,
      content: AppTextField(
        key: const ValueKey('guide-text-field'),
        controller: _text,
        label: l10n.taskGuideTextLabel,
        autofocus: true,
        maxLines: 4,
        maxLength: const GuideLimits().maxTextLength,
      ),
      actions: [
        TextButton(
          key: const ValueKey('guide-draft-text-button'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('guide-draft-filled-button'),
          onPressed: () => Navigator.of(context).pop(_text.text),
          child: Text(material.okButtonLabel),
        ),
      ],
    );
  }
}
