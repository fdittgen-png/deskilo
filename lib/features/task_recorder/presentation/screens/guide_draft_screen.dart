// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1867 — the guide draft editor, inside the local workbench.
//
// The author sees each step as the reader will, writes the words of
// instructions and manual steps, marks steps optional, and saves the
// guide as a file. Actions, expected outcomes and recovery come from the
// compiler and are not editable here: a draft cannot be made to expect
// an outcome its action does not have, or to skip a command silently.
// Every change of the steps has a way back, and stays with the open drafts
// (guide_drafts.dart) until it is kept or given up.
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
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../guide/guide_codec.dart';
import '../../guide/guide_destination.dart';
import '../../guide/guide_edits.dart';
import '../../providers/guide_drafts.dart';
import '../../providers/recorder_providers.dart';
import '../guide_host/guide_step_text.dart' show guideStepText;
import '../recording_export.dart';
import '../start_guide.dart';
import '../widgets/guide_step_card.dart';

/// The editor of a guide.
class GuideDraftScreen extends ConsumerStatefulWidget {
  const GuideDraftScreen({
    super.key,
    required this.guide,
    this.libraryId,
    this.draftId,
  });

  /// Goes on with [draft] where its author left it.
  GuideDraftScreen.open(GuideDraft draft, {Key? key})
    : this(
        key: key,
        guide: draft.kept,
        libraryId: draft.libraryId,
        draftId: draft.id,
      );

  final TaskGuide guide;

  /// The id of the library guide being edited; null for a new draft.
  final String? libraryId;

  /// The id of the open draft to go on with; null looks for one of
  /// [libraryId].
  final String? draftId;

  @override
  ConsumerState<GuideDraftScreen> createState() => _GuideDraftScreenState();
}

class _GuideDraftScreenState extends ConsumerState<GuideDraftScreen> {
  static const _limits = GuideLimits();

  late List<GuideStep> _steps;
  late final TextEditingController _title;
  late String? _libraryId = widget.libraryId;

  /// Where the open draft of this guide is remembered.
  late final String _draftId;

  /// The steps before each change, the latest last.
  final List<List<GuideStep>> _before = [];

  /// A new guide that was already tried: leaving it would lose the guide
  /// itself, changed or not.
  late final bool _onlyHere;
  bool _saving = false;

  /// The draft waits with the open drafts while its guide is followed:
  /// leaving the page loses nothing, so nothing is asked.
  bool _parked = false;

  @override
  void initState() {
    super.initState();
    final drafts = ref.read(guideDraftsProvider);
    final open = drafts[widget.draftId ?? widget.libraryId];
    _draftId =
        open?.id ??
        widget.libraryId ??
        ref.read(guideDraftsProvider.notifier).newId();
    _onlyHere = open != null && widget.libraryId == null;
    final guide = open?.guide ?? widget.guide;
    _steps = guide.steps;
    _title = TextEditingController(text: guide.title ?? '')
      ..addListener(_remember);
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

  /// Whether something here is kept nowhere else.
  bool get _changed =>
      _onlyHere || encodeGuideText(_guide) != encodeGuideText(widget.guide);

  GuideDraft get _draft => GuideDraft(
    id: _draftId,
    libraryId: _libraryId,
    guide: _guide,
    kept: widget.guide,
  );

  /// Puts the present state with the open drafts, or takes it away when
  /// nothing differs any more.
  void _remember() {
    final drafts = ref.read(guideDraftsProvider.notifier);
    _changed ? drafts.hold(_draft) : drafts.drop(_draftId);
  }

  /// Makes [steps] the guide's steps, with a way back. [said] names a change
  /// that takes something off its place and offers "Undo" beside it.
  void _change(List<GuideStep> steps, {String? said}) {
    setState(() {
      _before.add(_steps);
      _steps = steps;
    });
    _remember();
    if (said == null) {
      // An older "Undo" would take back this change instead of its own.
      ScaffoldMessenger.of(context).clearSnackBars();
      return;
    }
    AppSnack.info(
      context,
      said,
      replace: true,
      action: SnackBarAction(
        key: const ValueKey('guide-undo-last'),
        label: context.l10n.kitCommitUndo,
        onPressed: _undo,
      ),
    );
  }

  /// Takes the latest change of the steps back.
  void _undo() {
    if (!mounted || _before.isEmpty) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => _steps = _before.removeLast());
    _remember();
  }

  /// Puts [step] in the place of the one with its id.
  void _replace(GuideStep step, {String? said}) => _change([
    for (final s in _steps)
      if (s.id == step.id) step else s,
  ], said: said);

  /// Asks for the author's words; null when they changed their mind.
  Future<String?> _askText(String initial, {String? title}) async {
    final text = await showTask<String>(
      context,
      size: TaskSize.short,
      builder: (_) => GuideTextDialog(initial: initial, title: title),
    );
    return mounted ? text?.trim() : null;
  }

  Future<void> _editText(GuideStep step) async {
    final clean = await _askText(step.text ?? '');
    if (clean == null || clean == (step.text ?? '')) return;
    _replace(_withText(step, clean));
  }

  /// [step] with [text]; without words it reads as the app words it.
  GuideStep _withText(GuideStep step, String text) => GuideStep(
    id: step.id,
    kind: step.kind,
    action: step.action,
    expectedOutcomes: step.expectedOutcomes,
    text: text.isEmpty ? null : text,
    optional: step.optional,
    recovery: step.recovery,
    manualCategory: step.manualCategory,
    target: step.target,
    label: step.label,
    destination: step.destination,
    anchor: step.anchor,
  );

  /// Adds the author's words as a step below the one at [index].
  Future<void> _addNote(int index) async {
    final l10n = context.l10n;
    if (_steps.length >= _limits.maxSteps) {
      AppSnack.error(context, l10n.guideEditFull(_limits.maxSteps), replace: true);
      return;
    }
    final text = await _askText('', title: l10n.guideEditAddNote);
    if (text == null || text.isEmpty) return;
    _change(withNote(_steps, index, text), said: l10n.guideEditNoteAdded);
  }

  /// Joins the step at [index] with the next one, with the words of both.
  void _join(int index) {
    final l10n = context.l10n;
    final text = [
      for (final s in _steps.skip(index).take(2)) guideStepText(l10n, s),
    ].join('\n');
    if (text.length > _limits.maxTextLength) {
      AppSnack.error(
        context,
        l10n.guideEditTooLong(_limits.maxTextLength),
        replace: true,
      );
      return;
    }
    _change(joinedSteps(_steps, index, text), said: l10n.guideEditJoined);
  }

  Future<void> _addAdvice(GuideStep step) async {
    final text = await _askText('', title: context.l10n.guideAdviceAdd);
    if (text == null || text.isEmpty) return;
    _replace(withAdvice(step, text));
  }

  Future<void> _editAdvice(GuideStep step, GuideStep advice) async {
    final l10n = context.l10n;
    final clean = await _askText(
      guideStepText(l10n, advice),
      title: l10n.guideAdviceEdit,
    );
    if (clean == null || clean.isEmpty) return;
    _replace(
      step.copyWith(
        recovery: [
          for (final a in step.recovery)
            if (a.id == advice.id) _withText(a, clean) else a,
        ],
      ),
    );
  }

  void _deleteAdvice(GuideStep step, GuideStep advice) => _replace(
    step.copyWith(
      recovery: [
        for (final a in step.recovery)
          if (a.id != advice.id) a,
      ],
    ),
    said: context.l10n.guideAdviceDeleted,
  );

  /// Everything the author can do to the step at [index].
  GuideStepEdits _editsOf(int index) {
    final l10n = context.l10n;
    final step = _steps[index];
    final last = index == _steps.length - 1;
    void move(int to) =>
        _change(movedStep(_steps, index, to), said: l10n.guideEditMoved);
    return (
      onText: () => _editText(step),
      onUp: index == 0 ? null : () => move(index - 1),
      onDown: last ? null : () => move(index + 1),
      onNote: () => _addNote(index),
      onJoin: last || !canJoin(step, _steps[index + 1])
          ? null
          : () => _join(index),
      // A guide has at least one step.
      onDelete: _steps.length == 1
          ? null
          : () => _change(
              withoutStep(_steps, step.id),
              said: l10n.guideEditDeleted,
            ),
      onOpen:
          guideStepRoute(_steps, step) == null ||
              GoRouter.maybeOf(context) == null
          ? null
          : () => _start(at: step),
      onOptional: (v) => _replace(step.copyWith(optional: v)),
      onDestination: (page) => _replace(step.copyWith(destination: page)),
      onAdviceAdd: step.recovery.length >= _limits.maxRecoverySteps
          ? null
          : () => _addAdvice(step),
      onAdviceEdit: (advice) => _editAdvice(step, advice),
      onAdviceDelete: (advice) => _deleteAdvice(step, advice),
    );
  }

  /// Follows this draft on the live app. The draft stays open, with what was
  /// not kept yet: the task wizard lists it to go on with.
  Future<void> _start({GuideStep? at}) async {
    await startGuide(
      context,
      ref,
      _guide,
      at: at,
      beforeLeaving: () {
        if (_changed || _libraryId == null) {
          ref.read(guideDraftsProvider.notifier).hold(_draft);
        }
        _parked = true;
      },
    );
    // Still here: another page kept the person from leaving.
    if (mounted) _parked = false;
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
      ref
        ..invalidate(myGuidesProvider)
        ..read(guideDraftsProvider.notifier).drop(_draftId);
      if (!mounted) return;
      _parked = true;
      AppSnack.success(context, l10n.taskWizardGuideAdded, replace: true);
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
    return UnsavedChangesGuard(
      isDirty: () => !_parked && _changed,
      refreshOn: _title,
      onDiscard: () => ref.read(guideDraftsProvider.notifier).drop(_draftId),
      child: Scaffold(
        appBar: pageBar(
          context,
          title: l10n.taskGuideTitle,
          actions: [
            IconButton(
              key: const ValueKey('guide-undo'),
              tooltip: l10n.kitCommitUndo,
              icon: const Icon(Icons.undo),
              onPressed: _before.isEmpty ? null : _undo,
            ),
          ],
        ),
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
            for (final (index, step) in _steps.indexed)
              GuideStepCard(
                step: step,
                destination: guideStepRoute(_steps, step),
                edits: _editsOf(index),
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
      ),
    );
  }
}
