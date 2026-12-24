// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The task wizard's "Add a guide": from one of the person's recordings, or from a task file or package (the local
// workbench reads it; a guide file opens as a draft). #4746 -- apart from the wizard screen.
import 'dart:async';

import 'package:deskilo_task_recording/recording_edit.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/trace/trace_logger.dart';
import '../../../../../core/ui/app_snack.dart';
import '../../../../../core/ui/kit/choice_menu.dart';
import '../../../../../core/ui/read_failure_words.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../application/workbench_import.dart';
import '../../../domain/stored_recording.dart';
import '../../../guide/guide_compiler.dart';
import '../../../providers/recorder_providers.dart';
import '../../../providers/recording_left_out.dart';
import '../../recorder_pages.dart';
import '../../widgets/guide_steps_choice.dart';
import '../guide_draft_screen.dart';
import '../task_workbench_screen.dart' show refusalText;
import 'task_wizard_rules.dart';

/// The two ways to add a guide.
/// [fromFile] takes a task file through the picker: it stays beside the screen's drop zone (#3623).
/// #4795 slice 7 -- both choices open as a menu under [anchor] (the control that asked) at the desk, a sheet on a
/// phone.
Future<void> addGuide(
  BuildContext context,
  WidgetRef ref, {
  required Future<void> Function() fromFile,
  BuildContext? anchor,
}) async {
  final l10n = context.l10n;
  final choice = await showChoiceMenu<_AddChoice>(context, anchor: anchor, [
    MenuChoice<_AddChoice>(
      key: const ValueKey('task-wizard-add-from-recording'),
      label: l10n.taskWizardFromRecording,
      subtitle: l10n.taskWizardFromRecordingHint,
      value: _AddChoice.recording,
      leading: const Icon(Icons.list_alt),
    ),
    MenuChoice<_AddChoice>(
      key: const ValueKey('task-wizard-add-from-file'),
      label: l10n.taskWizardFromFile,
      subtitle: l10n.taskWizardFromFileHint,
      value: _AddChoice.file,
      leading: const Icon(Icons.inventory_2_outlined),
    ),
  ]);
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case _AddChoice.recording:
      await _pickRecording(context, ref, anchor);
    case _AddChoice.file:
      await fromFile();
  }
}

enum _AddChoice { recording, file }

Future<void> _pickRecording(BuildContext context, WidgetRef ref, BuildContext? anchor) async {
  final l10n = context.l10n;
  final List<StoredRecording> recordings;
  try {
    recordings = [
      for (final r in await ref.read(myRecordingsProvider.future))
        if (r.recording != null) r,
    ];
  } on Object catch (e, st) {
    TraceLogger.instance.warn('recorder', 'recordings not read (${e.runtimeType})', error: e, stackTrace: st);
    if (context.mounted) AppSnack.error(context, readFailureWords(l10n, e).text);
    return;
  }
  if (!context.mounted) return;
  if (recordings.isEmpty) {
    AppSnack.error(
      context,
      l10n.taskRecorderNoRecordings,
    );
    return;
  }
  // The menu follows the choice it came from, so it needs no title of its own.
  final picked = await showChoiceMenu<StoredRecording>(context, anchor: anchor, [
    for (final r in recordings)
      MenuChoice<StoredRecording>(
        key: ValueKey('task-wizard-pick-${r.id}'),
        label: r.recording!.title ?? l10n.taskRecorderUntitled,
        subtitle: l10n.taskRecorderStepCount(r.recording!.steps.length),
        value: r,
        leading: const Icon(Icons.list_alt),
      ),
  ]);
  if (picked == null || !context.mounted) return;
  await makeGuide(context, ref, picked);
}

/// A recording becomes a guide in the library at once, with the steps its
/// review left in; the person can edit it from the library whenever they
/// like. The message is shown wherever the person is by then.
Future<void> makeGuide(
  BuildContext context,
  WidgetRef ref,
  StoredRecording stored,
) async {
  final l10n = context.l10n;
  final source = stored.recording;
  final store = ref.read(guideStoreProvider);
  if (source == null || store == null) return;
  final leftOut = ref.read(recordingLeftOutProvider)[stored.id] ?? const {};
  final recording = leftOut.isEmpty ? source : editedCopy(source, leftOut);
  // Both outlive the page the person started this from.
  final providers = ProviderScope.containerOf(context, listen: false);
  final app = Navigator.of(context, rootNavigator: true).context;
  try {
    final guide = await guideWithinLimit(context, compileGuide(recording));
    if (guide == null) return;
    final id = await store.add(guide);
    providers.invalidate(myGuidesProvider);
    if (!app.mounted) return;
    ScaffoldMessenger.of(app).showSnackBar(
      SnackBar(
        key: const ValueKey('task-wizard-guide-added'),
        content: Text(l10n.taskWizardGuideAdded),
        action: SnackBarAction(
          key: const ValueKey('task-wizard-guide-added-edit'),
          label: l10n.taskWizardEdit,
          onPressed: () {
            if (!app.mounted) return;
            unawaited(
              guideDraftPage.open<void>(
                app,
                GuideDraftScreen(guide: guide, libraryId: id),
              ),
            );
          },
        ),
      ),
    );
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'recorder',
      'guide not made (${e.runtimeType})',
      stackTrace: st,
    );
    if (!app.mounted) return;
    AppSnack.error(
      app,
      l10n.taskWizardGuideNotSaved,
    );
  }
}

/// What "add from file" takes: the same group for the picker and the drop.
XTypeGroup taskFileTypes(AppLocalizations l10n) => XTypeGroup(
  label: l10n.taskWorkbenchFileType,
  extensions: workbenchExtensions,
);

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
  guide = await guideWithinLimit(context, guide);
  if (guide == null || !context.mounted) return;
  final draft = guide;
  // Opened as a draft first: the person names it and keeps it.
  await guideDraftPage.open<void>(context, GuideDraftScreen(guide: draft));
  ref.invalidate(myGuidesProvider);
}
