// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1865 — "Record this task": the start disclosure, the live controls
// and this account's private recordings on this device.
//
// Recording only ever starts from the Start button below the disclosure:
// no auto-start, no remote activation. Starting needs the taskRecorder
// feature in the active workspace; reading, exporting and deleting the
// recordings already on this device never does, so switching the
// feature off never strands a person's own files.

import 'dart:async';

import 'package:deskilo_task_recording/task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/app_recorder.dart';
import '../../domain/stored_recording.dart';
import '../../providers/recorder_alive.dart';
import '../../providers/recorder_providers.dart';
import '../recorder_labels.dart';
import '../recorder_pages.dart';
import 'recording_review_screen.dart';

class TaskRecorderScreen extends ConsumerStatefulWidget {
  const TaskRecorderScreen({super.key});

  @override
  ConsumerState<TaskRecorderScreen> createState() => _TaskRecorderScreenState();
}

class _TaskRecorderScreenState extends ConsumerState<TaskRecorderScreen> {
  // The person's choice for THIS recording; off every time, never remembered.
  bool _captureValues = false;

  // #3068 — the name is asked BEFORE the recording starts: the title is
  // written into the store header at that moment and nothing renames it
  // afterwards.
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // The indicator starts listening from here on, never before.
    unawaited(Future.microtask(() {
      if (mounted) ref.read(recorderOpenedProvider.notifier).open();
    }));
  }

  Future<void> _start() async {
    final l10n = context.l10n;
    final scope = ref.read(recorderScopeProvider);
    // Empty is the explicit skip: the recording is then named after the
    // moment it starts, never left without a title.
    final typed = _name.text.trim();
    final title = typed.isNotEmpty
        ? typed
        : l10n.taskRecorderDefaultName(
            appFormatOf(context).dateTime(ref.read(realClockProvider).now()),
          );
    final started =
        scope != null &&
        await ref
            .read(recorderControllerProvider)
            .start(
              scope: scope,
              title: title,
              prerequisites: const [Prerequisite('signed_in')],
              captureValues: _captureValues,
            );
    // The choice belonged to THAT recording: the next one starts off again.
    if (mounted && started) {
      _name.clear();
      setState(() => _captureValues = false);
    }
    if (!mounted || started) return;
    AppSnack.error(
      context,
      l10n.taskRecorderStartFailed,
    );
  }

  Future<void> _stop() async {
    await ref.read(recorderControllerProvider).stop();
    ref.invalidate(myRecordingsProvider);
  }

  Future<void> _discard() async {
    await ref.read(recorderControllerProvider).discard();
    ref.invalidate(myRecordingsProvider);
  }

  Future<void> _note() async {
    final note = await showTask<String>(
      context,
      size: TaskSize.short,
      builder: (context) => const _NoteDialog(),
    );
    if (note != null) ref.read(recorderControllerProvider).annotate(note);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final controller = ref.watch(recorderControllerProvider);
    ref.watch(recorderStatusProvider);
    final state = controller.state;
    final signedIn = ref.watch(recorderScopeProvider) != null;
    final available = ref.watch(taskRecorderAvailableProvider);
    final live =
        state == RecorderState.recording || state == RecorderState.paused;
    return Scaffold(
      appBar: pageBar(context, title: l10n.taskRecorderTitle),
      // #4795 -- the recording in hand above, the person's recordings a section of the page.
      body: SectionedPage(
        id: 'task-recorder',
        header: [
          if (live)
            _LiveControls(
              paused: state == RecorderState.paused,
              steps: controller.status.stepCount,
              capturesValues: controller.capturesValues,
              onPause: controller.pause,
              onResume: controller.resume,
              onStop: _stop,
              onDiscard: _discard,
              onNote: _note,
            )
          else
            _Disclosure(
              canStart: signedIn && available,
              reason: !signedIn
                  ? (l10n.taskRecorderSignedOut)
                  : !available
                  ? (l10n.taskRecorderUnavailable)
                  : null,
              name: _name,
              captureValues: _captureValues,
              onCaptureValues: (v) => setState(() => _captureValues = v),
              onStart: _start,
            ),
        ],
        sections: [
          PageSection(
            id: 'recordings',
            title: l10n.taskRecorderMyRecordings,
            children: const [_RecordingsList()],
          ),
        ],
      ),
    );
  }
}

class _Disclosure extends StatelessWidget {
  const _Disclosure({
    required this.canStart,
    required this.reason,
    required this.name,
    required this.captureValues,
    required this.onCaptureValues,
    required this.onStart,
  });

  final bool canStart;
  final String? reason;
  final TextEditingController name;
  final bool captureValues;
  final ValueChanged<bool> onCaptureValues;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const limits = RecordingLimits();
    final title = l10n.taskRecorderDisclosureTitle;
    final body =
        l10n.taskRecorderDisclosureBody;
    final limitText =
        l10n.taskRecorderLimits(
          limits.maxSteps,
          limits.maxDuration.inMinutes,
          limits.retention.inDays,
        );
    final why = reason;
    return Card(
      child: Padding(
        padding: AppSpacing.lgAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(body),
            const SizedBox(height: AppSpacing.sm),
            Text(limitText, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpacing.lg),
            if (why != null) ...[
              Text(why),
              const SizedBox(height: AppSpacing.sm),
            ],
            AppTextField(
              key: const ValueKey('task-recorder-name-field'),
              controller: name,
              label: l10n.taskRecorderNameLabel,
              helper: l10n.taskRecorderNameHint,
              enabled: canStart,
              maxLength: const RecordingLimits().maxTitleLength,
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: AppSpacing.sm),
            // Off by default: a recording keeps no value unless the person
            // asks for it, for this recording only.
            AppSwitchRow(
              key: const ValueKey('task-recorder-capture-values'),
              title: l10n.taskRecorderCaptureValues,
              subtitle: l10n.taskRecorderCaptureValuesHint,
              value: captureValues,
              onChanged: canStart ? onCaptureValues : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              key: const ValueKey('task-recorder-start'),
              onPressed: canStart ? onStart : null,
              icon: const Icon(Icons.fiber_manual_record),
              label: Text(l10n.taskRecorderStart),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveControls extends StatelessWidget {
  const _LiveControls({
    required this.paused,
    required this.steps,
    required this.capturesValues,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onDiscard,
    required this.onNote,
  });

  final bool paused;
  final int steps;
  final bool capturesValues;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;
  final VoidCallback onDiscard;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final heading = paused
        ? (l10n.memberStatusPaused)
        : (l10n.taskRecorderRecording);
    final count = l10n.taskRecorderStepCount(steps);
    return Card(
      child: Padding(
        padding: AppSpacing.lgAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(heading, style: Theme.of(context).textTheme.titleMedium),
            Text(count),
            if (capturesValues)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Row(
                  key: const ValueKey('task-recorder-values-on'),
                  children: [
                    const Icon(Icons.data_object, size: 18),
                    const SizedBox(width: AppSpacing.xs),
                    Text(l10n.taskRecorderValuesOn),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('task-recorder-pause'),
                  onPressed: paused ? onResume : onPause,
                  icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                  label: Text(
                    paused
                        ? (l10n.taskRecorderResume)
                        : (l10n.taskRecorderPause),
                  ),
                ),
                FilledButton.icon(
                  key: const ValueKey('task-recorder-stop'),
                  onPressed: onStop,
                  icon: const Icon(Icons.stop),
                  label: Text(l10n.taskRecorderStop),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('task-recorder-note'),
                  onPressed: onNote,
                  icon: const Icon(Icons.edit_note),
                  label: Text(l10n.taskRecorderAddNote),
                ),
                TextButton.icon(
                  key: const ValueKey('task-recorder-discard'),
                  onPressed: onDiscard,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l10n.taskRecorderDiscard),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordingsList extends ConsumerWidget {
  const _RecordingsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<List<StoredRecording>>.part(
      value: ref.watch(myRecordingsProvider),
      onRetry: () => ref.invalidate(myRecordingsProvider),
      isEmpty: (recordings) => recordings.isEmpty,
      data: (recordings) => _list(l10n, recordings),
    );
  }

  /// The recordings, or the words that there are none.
  Widget _list(AppLocalizations l10n, List<StoredRecording> recordings) {
    if (recordings.isEmpty) {
      return EmptyState(
        icon: Icons.history,
        title:
            l10n.taskRecorderNoRecordings,
      );
    }
    return Column(
      children: [
        for (final stored in recordings) _RecordingTile(stored: stored),
      ],
    );
  }
}

class _RecordingTile extends ConsumerWidget {
  const _RecordingTile({required this.stored});

  final StoredRecording stored;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final recording = stored.recording;
    final title =
        recording?.title ?? (l10n.taskRecorderUntitled);
    final subtitle = recording == null
        ? (l10n.taskRecorderUnreadable)
        : '${l10n.taskRecorderStepCount(recording.steps.length)}'
              ' · ${completenessLabel(l10n, recording.completeness)}';
    return ListTile(
      key: ValueKey('task-recording-${stored.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(recording == null ? Icons.error_outline : Icons.list_alt),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        await recordingReviewPage.open<void>(
          context,
          RecordingReviewScreen(stored: stored),
        );
        ref.invalidate(myRecordingsProvider);
      },
    );
  }
}

/// The note dialog owns its text controller, so the field outlives the
/// closing animation.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog();

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _text = TextEditingController();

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
      title: l10n.taskRecorderAddNote,
      content: AppTextField(
        key: const ValueKey('task-recorder-note-field'),
        controller: _text,
        label: l10n.taskRecorderNoteLabel,
        hint: l10n.taskRecorderNoteHint,
        autofocus: true,
        maxLines: 4,
        maxLength: const RecordingLimits().maxNoteLength,
      ),
      actions: [
        TextButton(
          key: const ValueKey('task-recorder-text-button'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('task-recorder-filled-button'),
          onPressed: () => Navigator.of(context).pop(_text.text),
          child: Text(material.okButtonLabel),
        ),
      ],
    );
  }
}
