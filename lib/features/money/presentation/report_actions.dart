// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_banner.dart';
import '../../../core/share/file_sharer.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/trace/workspace_context_not_ready.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/app_snack.dart';
import 'invoice_actions.dart';
import 'prepared_letter.dart';
import 'sheet_document.dart';

export 'prepared_letter.dart';
export 'sheet_document.dart';

/// #514 — EVERY report exit offers the same triad: see it on screen
/// BEFORE committing to a PDF, save it locally, or hand it to any app
/// (WhatsApp, mail, …). One sheet, one contract — a new report only has
/// to hand over its [document], and it inherits the three actions.
Future<void> runReportActions(
  BuildContext context,
  WidgetRef ref, {
  required String keyPrefix,
  required SheetDocument document,
  String logMessage = 'report pdf failed',

  /// The address the document is meant for, said under the share action so it is the one written to first (an order
  /// confirmation's contact); null says none.
  String? shareTo,
}) async {
  final l10n = context.l10n;
  final choice = await showAppSheet<_ReportOutput>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (document.view != null)
            ListTile(
              key: ValueKey('$keyPrefix-quick'),
              leading: const Icon(Icons.bolt_outlined),
              title: Text(l10n.reportQuickView),
              onTap: () => Navigator.of(sheetContext).pop(_ReportOutput.quick),
            ),
          ListTile(
            key: ValueKey('$keyPrefix-download'),
            leading: const Icon(Icons.download_outlined),
            title: Text(l10n.invoiceTemplateDownload),
            onTap: () => Navigator.of(sheetContext).pop(_ReportOutput.download),
          ),
          ListTile(
            key: ValueKey('$keyPrefix-share'),
            leading: const Icon(Icons.share_outlined),
            title: Text(l10n.invoiceTemplateShare),
            subtitle: shareTo == null ? null : Text(l10n.reportShareTo(shareTo), key: ValueKey('$keyPrefix-share-to')),
            onTap: () => Navigator.of(sheetContext).pop(_ReportOutput.share),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == _ReportOutput.quick) {
    // the view shows the document itself, with the true people
    if (documentRefusedWhileRecording(context, ref)) return;
    final PreparedLetter? letter;
    try {
      letter = document.view!();
    } on WorkspaceContextNotReady catch (caught, caughtStack) {
      TraceLogger.instance.log(TraceLevel.info, 'money', 'report_actions: WorkspaceContextNotReady handled', error: caught, stackTrace: caughtStack);
      AppSnack.error(context, l10n.workspaceTaxContextNotReady);
      return;
    }
    if (letter == null) {
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
      return;
    }
    await showPreparedLetter(context, ref, letter);
    return;
  }
  await runGuarded(
    context,
    domain: 'money',
    message: logMessage,
    errorText: l10n.workspaceGenericError,
    action: () async {
      final pdf = await document.file();
      if (!context.mounted) return;
      if (choice == _ReportOutput.download) {
        await savePdfToDownloads(context, ref,
            bytes: pdf.bytes, fileName: pdf.fileName);
      } else {
        await ref.read(fileSharerProvider)(
          bytes: pdf.bytes,
          fileName: pdf.fileName,
          mimeType: 'application/pdf',
        );
      }
    },
  );
}

/// #4418 -- what the report sheet offers to do with a document.
enum _ReportOutput { quick, download, share }
