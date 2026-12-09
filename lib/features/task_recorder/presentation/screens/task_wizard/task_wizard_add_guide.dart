// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The task wizard's "Add a guide": from one of the person's recordings, or from a task file or package (the local
// workbench reads it; a guide file opens as a draft). #4746 -- apart from the wizard screen.
import 'dart:async';

import 'package:deskilo_task_recording/task_guide.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/files/file_picker.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/trace/trace_logger.dart';
import '../../../../../core/ui/app_sheet.dart';
import '../../../../../core/ui/app_snack.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../application/workbench_import.dart';
import '../../../domain/stored_recording.dart';
import '../../../guide/guide_compiler.dart';
import '../../../providers/recorder_providers.dart';
import '../../recorder_pages.dart';
import '../guide_draft_screen.dart';
import '../task_workbench_screen.dart' show refusalText;
import 'task_wizard_rules.dart';

/// The two ways to add a guide.
Future<void> addGuide(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final choice = await showAppSheet<_AddChoice>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const ValueKey('task-wizard-add-from-recording'),
            leading: const Icon(Icons.list_alt),
            title: Text(
              l10n.taskWizardFromRecording,
            ),
            subtitle: Text(
              l10n.taskWizardFromRecordingHint,
            ),
            onTap: () => Navigator.of(sheet).pop(_AddChoice.recording),
          ),
          ListTile(
            key: const ValueKey('task-wizard-add-from-file'),
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(
              l10n.taskWizardFromFile,
            ),
            subtitle: Text(
              l10n.taskWizardFromFileHint,
            ),
            onTap: () => Navigator.of(sheet).pop(_AddChoice.file),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case _AddChoice.recording:
      await _pickRecording(context, ref);
    case _AddChoice.file:
      await _addFromFile(context, ref);
  }
}

enum _AddChoice { recording, file }

Future<void> _pickRecording(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final recordings =
      (ref.read(myRecordingsProvider).value ?? const <StoredRecording>[])
          .where((r) => r.recording != null)
          .toList();
  if (recordings.isEmpty) {
    AppSnack.error(
      context,
      l10n.taskRecorderNoRecordings,
    );
    return;
  }
  final picked = await showAppSheet<StoredRecording>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: AppSpacing.gutterH,
            child: Text(
              l10n.taskWizardFromRecording,
              style: Theme.of(sheet).textTheme.titleMedium,
            ),
          ),
          for (final r in recordings)
            ListTile(
              key: ValueKey('task-wizard-pick-${r.id}'),
              leading: const Icon(Icons.list_alt),
              title: Text(
                r.recording!.title ??
                    (l10n.taskRecorderUntitled),
              ),
              subtitle: Text(
                l10n.taskRecorderStepCount(r.recording!.steps.length),
              ),
              onTap: () => Navigator.of(sheet).pop(r),
            ),
        ],
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  await makeGuide(context, ref, picked);
}

/// A recording becomes a guide in the library at once; the person can edit
/// it from the library whenever they like.
Future<void> makeGuide(
  BuildContext context,
  WidgetRef ref,
  StoredRecording stored,
) async {
  final l10n = context.l10n;
  final recording = stored.recording;
  final store = ref.read(guideStoreProvider);
  if (recording == null || store == null) return;
  try {
    final guide = compileGuide(recording);
    final id = await store.add(guide);
    ref.invalidate(myGuidesProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        key: const ValueKey('task-wizard-guide-added'),
        content: Text(l10n.taskWizardGuideAdded),
        action: SnackBarAction(
          key: const ValueKey('task-wizard-guide-added-edit'),
          label: l10n.taskWizardEdit,
          onPressed: () => guideDraftPage.open<void>(
            context,
            GuideDraftScreen(guide: guide, libraryId: id),
          ),
        ),
      ),
    );
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'recorder',
      'guide not made (${e.runtimeType})',
      stackTrace: st,
    );
    if (!context.mounted) return;
    AppSnack.error(
      context,
      l10n.taskWizardGuideNotSaved,
    );
  }
}

/// What "add from file" takes: the same group for the picker and the drop.
XTypeGroup taskFileTypes(AppLocalizations l10n) => XTypeGroup(
  label: l10n.taskWorkbenchFileType,
  extensions: workbenchExtensions,
);

Future<void> _addFromFile(BuildContext context, WidgetRef ref) async {
  if (ref.read(guideStoreProvider) == null) return;
  final XFile? file;
  try {
    file = await ref.read(filePickerProvider)(taskFileTypes(context.l10n));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('recorder', 'picker failed', stackTrace: st);
    return;
  }
  if (file == null || !context.mounted) return;
  await openGuideFromTaskFile(context, file, ref);
}

/// #3818 — what a picked or a dropped task file comes to: a guide draft,
/// or the reason it is refused.
Future<void> openGuideFromTaskFile(
  BuildContext context,
  XFile file,
  WidgetRef ref,
) async {
  final l10n = context.l10n;
  TaskGuide? guide;
  WorkbenchRefusal? refusal;
  try {
    if (await file.length() > workbenchMaxBytes) {
      refusal = WorkbenchRefusal.tooLarge;
    } else {
      final bytes = await file.readAsBytes();
      // A guide file first (the format marker is on its first line), else
      // a recording or package, compiled the same way a recording is.
      guide = guideInTaskFile(bytes);
      if (guide == null) {
        switch (openTaskFile(bytes)) {
          case final WorkbenchOpened opened:
            guide = compileGuide(opened.recording);
          case WorkbenchRefused(:final reason):
            refusal = reason;
        }
      }
    }
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'recorder',
      'task file not read (${e.runtimeType})',
      stackTrace: st,
    );
    refusal = WorkbenchRefusal.unsupported;
  }
  if (!context.mounted) return;
  if (guide == null) {
    AppSnack.error(
      context,
      refusalText(l10n, refusal ?? WorkbenchRefusal.unsupported),
    );
    return;
  }
  // Opened as a draft first: the person names it and keeps it.
  await guideDraftPage.open<void>(context, GuideDraftScreen(guide: guide));
  ref.invalidate(myGuidesProvider);
}
