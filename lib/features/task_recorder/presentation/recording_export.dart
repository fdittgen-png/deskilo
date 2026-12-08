// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1872 — saving a recording, its package or a generated output, and
// saying truthfully what the save achieved. Shared by the review screen
// and the workbench, so both name a saved file, a private copy, a
// browser request and a failure the same way.

import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_task_recording/task_recording.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_saver.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/task_recording_codec.dart';
import '../package/storyboard_review.dart';
import '../package/task_package.dart';
import 'recorder_labels.dart';
import 'recorder_target_vocabulary.dart';

/// The bytes of [recording] as plain JSON or as a package; null when the
/// validator would refuse them (never offered then).
Uint8List? recordingExportBytes(
  AppLocalizations l10n,
  TaskRecording recording, {
  required bool package,
  List<TaskPackageAsset> assets = const [],
  StoryboardReview? storyboard,
  required RecorderTargetVocabulary vocabulary,
}) {
  final text = encodeRecordingText(recording);
  if (!decodeRecordingText(text).accepted) return null;
  return package
      ? writeTaskPackage(
          recording,
          transcript: recordingTranscript(
            l10n,
            recording,
            vocabulary: vocabulary,
          ),
          assets: assets,
          storyboard: storyboard,
        )
      : Uint8List.fromList(utf8.encode(text));
}

Future<bool> _confirmValues(BuildContext context) async {
  final l10n = context.l10n;
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(
        l10n.taskRecorderExportValuesTitle,
      ),
      content: Text(
        l10n.taskRecorderExportValuesBody,
      ),
      actions: [
        TextButton(
          key: const ValueKey('export-values-cancel'),
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('export-values-confirm'),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.taskRecorderExportValuesConfirm),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Saves [bytes] as [fileName] and tells the person what happened.
Future<void> saveAndTell(
  BuildContext context,
  WidgetRef ref, {
  required Uint8List? bytes,
  required String fileName,
  bool containsValues = false,
}) async {
  final l10n = context.l10n;
  // A recording that captured values leaves the app only after the person
  // has been told it holds them.
  if (containsValues && bytes != null && !await _confirmValues(context)) return;
  if (!context.mounted) return;
  final failed = l10n.taskRecorderSaveFailed;
  if (bytes == null) {
    AppSnack.error(context, failed);
    return;
  }
  final SaveOutcome outcome;
  try {
    outcome = await ref.read(typedFileSaverProvider)(
      bytes: bytes,
      fileName: fileName,
    );
  } on Object catch (e, st) {
    TraceLogger.instance.warn('recorder', 'export not saved', stackTrace: st);
    if (context.mounted) AppSnack.error(context, failed);
    return;
  }
  if (!context.mounted) return;
  switch (outcome) {
    case SavedFile(:final path):
      AppSnack.success(
        context,
        l10n.taskRecorderSaved(path),
      );
    case SavedPrivately(:final path):
      AppSnack.info(
        context,
        l10n.taskRecorderSavedPrivately(path),
      );
    case DownloadRequested():
      AppSnack.info(
        context,
        l10n.taskRecorderSaveNoPath,
      );
    case SaveFailed():
      AppSnack.error(context, failed);
    case SaveCancelled():
      // #3613 — the person closed the save dialog: nothing to say.
      break;
  }
}
