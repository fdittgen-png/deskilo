// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1865 — review one private recording, leave steps out of the export,
// preview the exact file, save it, or delete the recording.
//
// The export is the plain JSON of task_recording_codec.dart — the same
// text the preview shows, byte for byte, re-read through the validator
// before it is offered. Saving goes through the app's file saver, which
// may hand the file to a browser or a system dialog: when it does not
// say where the file went, the screen says exactly that and never claims
// a confirmed file. Nothing is sent anywhere.

import 'package:deskilo_task_recording/recording_edit.dart';
import 'package:deskilo_task_recording/task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_saver.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/stored_recording.dart';
import '../../domain/task_recording_codec.dart';
import '../../export/docx_export.dart';
import '../../package/task_package.dart';
import '../../providers/recorder_providers.dart';
import '../../providers/recording_left_out.dart';
import '../recorder_labels.dart';
import '../recorder_page.dart';
import '../recorder_target_vocabulary.dart';
import '../recording_export.dart';
import '../widgets/recording_steps_view.dart';
import 'task_wizard/task_wizard_add_guide.dart' show makeGuide;

class RecordingReviewScreen extends ConsumerStatefulWidget implements RecorderPage {
  const RecordingReviewScreen({super.key, required this.stored});

  final StoredRecording stored;

  @override
  ConsumerState<RecordingReviewScreen> createState() =>
      _RecordingReviewScreenState();
}

class _RecordingReviewScreenState extends ConsumerState<RecordingReviewScreen> {
  late final Set<int> _leftOut = {
    ...?ref.read(recordingLeftOutProvider)[widget.stored.id],
  };

  TaskRecording? get _source => widget.stored.recording;

  TaskRecording? get _export {
    final source = _source;
    return source == null ? null : editedCopy(source, _leftOut);
  }

  void _toggle(int seq) => setState(() {
    final source = _source;
    if (source == null) return;
    final group = dependentsOf(source, seq);
    if (_leftOut.contains(seq)) {
      _leftOut.removeAll(group);
    } else {
      _leftOut.addAll(group);
    }
    ref.read(recordingLeftOutProvider.notifier).set(widget.stored.id, _leftOut);
  });

  Future<void> _save({bool package = false}) async {
    final export = _export;
    if (export == null) return;
    final stem = 'deskilo-task-${widget.stored.id.substring(0, 8)}';
    await saveAndTell(
      context,
      ref,
      bytes: recordingExportBytes(
        context.l10n,
        export,
        package: package,
        vocabulary: ref.read(recorderTargetVocabularyProvider),
      ),
      fileName: package ? '$stem$taskPackageExtension' : '$stem.json',
      containsValues: export.capturesValues,
    );
  }

  /// #1866 — the same edited copy as a Word document; the saver's
  /// answer is reported as it is, and a refusal saves nothing.
  Future<void> _saveWord() async {
    final l10n = context.l10n;
    final export = _export;
    if (export == null) return;
    final result = await ref.read(taskDocxExporterProvider).save(export, l10n);
    if (!mounted) return;
    switch (result) {
      case TaskDocxSaved(outcome: SavedFile(:final path)):
        AppSnack.success(context, l10n.taskExportSaved(path));
      case TaskDocxSaved(outcome: SavedPrivately(:final path)):
        AppSnack.info(context, l10n.taskRecorderSavedPrivately(path));
      case TaskDocxSaved():
        AppSnack.info(context, l10n.taskRecorderSaveNoPath);
      case TaskDocxRefused():
        AppSnack.error(context, l10n.taskExportRefused);
      case TaskDocxSaveFailed():
        AppSnack.error(context, l10n.taskExportSaveFailed);
      case TaskDocxSaveCancelled():
        // #3613 — the person closed the save dialog: nothing to say.
        break;
    }
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(
          l10n.taskRecorderDeleteConfirm,
        ),
        actions: [
          TextButton(
            key: const ValueKey('recording-review-text-button'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('task-recording-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.taskRecorderDelete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(recorderStoreProvider)?.delete(widget.stored.id);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'recorder',
        'recording not deleted',
        stackTrace: st,
      );
    }
    ref.invalidate(myRecordingsProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final source = _source;
    final export = _export;
    final title =
        source?.title ?? (l10n.taskRecorderUntitled);
    return Scaffold(
      appBar: pageBar(context,
        title: title,
        actions: [
          IconButton(
            key: const ValueKey('task-recording-delete'),
            tooltip: l10n.taskRecorderDelete,
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: source == null || export == null
          ? Padding(
              padding: AppSpacing.gutterAll,
              child: Text(
                l10n.taskRecorderUnreadable,
              ),
            )
          : ListView(
              padding: AppSpacing.gutterAll,
              children: [
                Text(
                  '${completenessLabel(l10n, source.completeness)} · '
                  '${endReasonLabel(l10n, source.endReason)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                RecordingStepsView(
                  recording: source,
                  leftOut: _leftOut,
                  onToggle: _toggle,
                ),
                const SizedBox(height: AppSpacing.lg),
                ExpansionTile(
                  key: const ValueKey('task-recording-preview'),
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    l10n.taskRecorderExportPreview,
                  ),
                  children: [
                    SelectableText(
                      encodeRecordingText(export),
                      key: const ValueKey('task-recording-preview-text'),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontFamily: 'monospace'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  key: const ValueKey('task-recording-make-guide'),
                  onPressed: () => makeGuide(context, ref, widget.stored),
                  icon: const Icon(Icons.route_outlined),
                  label: Text(l10n.taskWizardMakeGuide),
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.icon(
                  key: const ValueKey('task-recording-export'),
                  onPressed: _save,
                  icon: const Icon(Icons.download),
                  label: Text(l10n.taskRecorderExport),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  key: const ValueKey('task-recording-export-package'),
                  onPressed: () => _save(package: true),
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: Text(
                    l10n.taskRecorderExportPackage,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  key: const ValueKey('task-recording-export-word'),
                  onPressed: _saveWord,
                  icon: const Icon(Icons.description_outlined),
                  label: Text(
                    l10n.taskExportWordButton,
                  ),
                ),
              ],
            ),
    );
  }
}
