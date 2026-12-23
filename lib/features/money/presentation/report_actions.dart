// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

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
import '../domain/invoice_report.dart';
import 'invoice_actions.dart';
import 'invoice_documents.dart';
import 'widgets/report_preview.dart';

/// #514 — EVERY report exit offers the same triad: see it on screen
/// BEFORE committing to a PDF, save it locally, or hand it to any app
/// (WhatsApp, mail, …). One sheet, one contract — a new report only has
/// to say how it renders and how its PDF builds, and it inherits the
/// three actions.
Future<void> runReportActions(
  BuildContext context,
  WidgetRef ref, {
  required String keyPrefix,
  required Future<({Uint8List bytes, String fileName})> Function() buildPdf,

  /// The report-engine render for the quick view; omit for legacy
  /// (non-engine) PDFs — the sheet then offers save and share only.
  InvoiceReport? Function()? render,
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
          if (render != null)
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
    final InvoiceReport? report;
    try {
      report = render!();
    } on WorkspaceContextNotReady catch (caught, caughtStack) {
      TraceLogger.instance.log(TraceLevel.info, 'money', 'report_actions: WorkspaceContextNotReady handled', error: caught, stackTrace: caughtStack);
      AppSnack.error(context, l10n.workspaceTaxContextNotReady);
      return;
    }
    if (report == null) {
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
      return;
    }
    final images = await resolveReportImages(ref, report);
    if (!context.mounted) return;
    await showReportQuickPreview(context,
        report: report, simulated: false, images: images);
    return;
  }
  await runGuarded(
    context,
    domain: 'money',
    message: logMessage,
    errorText: l10n.workspaceGenericError,
    action: () async {
      final pdf = await buildPdf();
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
