// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../l10n/context_l10n.dart';
import '../links/link_launcher.dart';
import '../ui/app_snack.dart';
import 'file_delivery.dart';
import 'file_saver.dart';

/// The sentence that says what [delivery] achieved, for a notice
/// ([announceFileDelivery]) and for a place that says it itself, such as an
/// open task; null for a save dialog the person closed: they know, and nothing
/// happened that needs saying.
String? fileDeliveryText(AppLocalizations l10n, FileDelivery delivery) => switch (delivery) {
  LocalSave(outcome: SavedFile(:final path)) => l10n.commonSavedTo(path),
  LocalSave(outcome: SavedPrivately(:final path)) => l10n.fileKeptInApp(_nameOf(path)),
  LocalSave(outcome: DownloadRequested(:final fileName)) => l10n.fileDownloadRequested(fileName),
  // The replaced file could not be written back: where its earlier content is,
  // said in full, so the person can take it back.
  LocalSave(outcome: SaveFailed(recoveryPath: final kept?)) => l10n.fileSaveFailedEarlierKept(kept),
  LocalSave(outcome: SaveFailed(:final reason)) || DeliveryFailed(:final reason) => _failure(l10n, reason),
  HandedToShareSheet(:final fileName) => l10n.fileHandedToShareSheet(fileName),
  DeliveryCancelled() => l10n.fileDeliveryCancelled,
  LocalSave(outcome: SaveCancelled()) => null,
};

/// Tells the person what [delivery] achieved, in the platform's own terms
/// ([fileDeliveryText]): "Saved to" only for a file they can open, a private
/// copy named as such, a browser request as a request, the share sheet as a
/// hand-over, a refusal as a refusal. [retry] is offered on a browser request,
/// whose hand-over a browser may have blocked: the action is the user gesture
/// that lets it through.
void announceFileDelivery(
  BuildContext context,
  FileDelivery delivery, {
  VoidCallback? retry,
}) {
  final l10n = context.l10n;
  final text = fileDeliveryText(l10n, delivery);
  if (text == null) return;
  switch (delivery) {
    case LocalSave(outcome: SavedFile(:final path, atChosenPlace: true)):
      _announceAtChosenPlace(context, l10n, path, text);
    case LocalSave(outcome: SavedFile()):
      AppSnack.success(context, text);
    case LocalSave(outcome: DownloadRequested()):
      AppSnack.info(
        context,
        text,
        action: retry == null
            ? null
            : SnackBarAction(
                key: const ValueKey('file-download-again'),
                label: l10n.fileDownloadAgain,
                onPressed: retry,
              ),
      );
    case LocalSave(outcome: SaveFailed()) || DeliveryFailed():
      AppSnack.error(context, text);
    case LocalSave() || HandedToShareSheet() || DeliveryCancelled():
      AppSnack.info(context, text);
  }
}

/// #3613 — a desktop save the person placed and the write acknowledged:
/// [text] ("Saved to"), with Open and Show in folder through the app's one way out
/// to the system ([linkLauncherProvider]). Show in folder opens the folder
/// that holds the file.
void _announceAtChosenPlace(
  BuildContext context,
  AppLocalizations l10n,
  String path,
  String text,
) {
  final launch = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(linkLauncherProvider);
  final file = Uri.file(path);
  AppSnack.success(
    context,
    text,
    action: SnackBarAction(
      key: const ValueKey('file-open'),
      label: l10n.fileOpenSaved,
      onPressed: () => unawaited(launch(file)),
    ),
    secondaryAction: SnackBarAction(
      key: const ValueKey('file-show-in-folder'),
      label: l10n.fileShowInFolder,
      onPressed: () => unawaited(launch(file.resolve('.'))),
    ),
  );
}

/// The file's own name: an app-private path means nothing to the person
/// and is not a place they can go.
String _nameOf(String path) => path.split('/').last;

String _failure(AppLocalizations l10n, SaveFailure reason) => switch (reason) {
  SaveFailure.noStorage => l10n.fileSaveFailedBecause(
    l10n.fileSaveFailureNoStorage,
  ),
  SaveFailure.writeFailed => l10n.fileSaveFailedBecause(
    l10n.fileSaveFailureWrite,
  ),
  SaveFailure.shareUnavailable => l10n.fileSaveFailedBecause(
    l10n.fileSaveFailureShare,
  ),
  SaveFailure.chosenFolderRefused => l10n.fileSaveFailedBecause(
    l10n.fileSaveFailureChosenFolder,
  ),
  // Only ever answered with its recovery path, said above; without one
  // nothing more than "not saved" is known.
  SaveFailure.replacedFileNotRestored || SaveFailure.unknown =>
    l10n.commonSaveFailed,
};
