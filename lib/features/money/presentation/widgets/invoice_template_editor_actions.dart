// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the actions of the invoice report editor: save, preview and PDF, the
// markup and image inserts. The drafts and their history are in
// report_draft_actions.dart, the files in report_file_editor_actions.dart.
import 'dart:typed_data';

import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/files/file_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/share/file_sharer.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/invoice_pdf.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/invoice_report.dart';
import '../../domain/report_kind.dart';
import '../../providers/money_providers.dart';
import '../invoice_actions.dart';
import '../invoice_documents.dart';
import '../report_defaults.dart';
import '../report_kind_labels.dart';
import '../report_layout_actions.dart' show kindPaperOf;
import 'report_draft_actions.dart';
import 'report_editor_dialogs.dart';
import 'report_image_picker.dart';
import 'report_layout_preview_dialog.dart';
import 'report_markup_guide.dart';
import 'report_page_designer.dart';
import 'report_preview.dart';
import 'report_template_toolbar.dart';
import 'template_live_data.dart';

/// What the report editor does with the open draft: preview, PDF, saving, and what is inserted into it.
mixin ReportTemplateEditorActions on ReportDraftActions {
  abstract bool editorBusy;
  Map<String, String> get editorCurrentTexts;
  abstract TextEditingController? editorFocusedBand;
  bool get editorVisual;

  /// The business whose documents are edited: its name, and the country that says how they are printed. Both are empty
  /// while the workspace is not there yet.
  ({String name, String countryCode}) get editorBusiness {
    final workspace = ref.read(currentWorkspaceProvider).value;
    return (name: workspace?.name ?? '', countryCode: workspace?.countryCode ?? '');
  }

  /// Shows the layout of the open document as a page, with live data where there is some.
  Future<void> editorPreviewLayout() async {
    final xml = editorLayoutOfDoc;
    if (xml == null) return;
    await showLayoutQuickPreview(context, ref,
        layoutXml: xml,
        paper: kindPaperOf(ref, editorDoc, reminderLevels: editorReminderLevels),
        data: withOwnerTexts(
            liveReportData(context, ref, editorDoc) ?? sampleReportData(context.l10n),
            editorCurrentTexts));
  }

  Future<void> editorSave() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    editorUpdate(() => editorBusy = true);
    try {
      // #3742 — the reminder kinds come from the business's own rules.
      final levels = (await ref.read(dunningRulesProvider.future)).levels;
      await ref
          .read(reportTemplateRepositoryProvider)
          .setInvoicePdfTemplate(workspace.id, editorAssemble(levels));
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'set invoice template failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      editorUpdate(() => editorBusy = false);
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
      return;
    }
    ref.invalidate(invoicePdfTemplateProvider);
    if (!mounted) return;
    editorDirty = false;
    Navigator.of(context).pop();
    AppSnack.info(
      context,
      l10n.invoiceTemplateSaved,
      replace: true,
    );
  }

  /// #822 — presets and reset REPLACE a layout: ask when there is one.
  Future<bool> editorConfirmReplace() async =>
      !editorCurrentBands.hasBands || await confirmReportReplace(context);

  /// INSTANT preview (#474): the report engine's output rendered as
  /// widgets — real newest-invoice data when one exists, simulated
  /// sample data otherwise. No PDF round-trip.

  Future<void> editorQuickPreview() async {
    final l10n = context.l10n;
    final live = liveReportData(context, ref, editorDoc);
    final simulated = live == null;
    final data = withOwnerTexts(live ?? sampleReportData(l10n), editorCurrentTexts);
    final bands = editorCurrentBands.hasBands
        ? editorCurrentBands
        : defaultBandsForDoc(editorDoc, l10n);
    // #4119 -- the sheet of the paper the document is printed on.
    final report = renderReportBands(bands: bands, data: data)?.onPaper(
      kindPaperOf(ref, editorDoc, reminderLevels: editorReminderLevels),
    );
    final images = await resolveReportImages(ref, report);
    if (!mounted) return;
    if (report == null) {
      // #822 — the engine's own message, not a generic shrug.
      final why = reportBandsError(bands: bands, data: data) ?? '';
      AppSnack.error(
        context,
        l10n.reportDesignerError(why),
      );
      return;
    }
    await showReportQuickPreview(context,
        report: report, simulated: simulated, images: images,
        // #5221 -- the designer previews the newest invoice: the one path that title is true of
        named: simulated ? null : (title: l10n.reportPreviewTitle, download: null));
  }

  /// Renders the selected DOCUMENT through the UNSAVED bands as a PDF —
  /// the invoice as a watermarked copy, a reminder as its letter — and
  /// either DOWNLOADS it or hands it to the share sheet (#474).
  Future<void> editorPdf({required bool download}) async {
    final l10n = context.l10n;
    final invoices = await ref.read(invoicesProvider.future);
    if (!mounted) return;
    if (invoices.isEmpty) {
      AppSnack.info(
        context,
        l10n.invoiceTemplateNoPreview,
        replace: true,
      );
      return;
    }
    final reference = workspaceTaxReference(ref);
    if (reference == null) {
      AppSnack.error(context, l10n.workspaceTaxContextNotReady, replace: true);
      return;
    }
    editorUpdate(() => editorBusy = true);
    try {
      final l10nSync = context.l10n;
      final ({List<int> bytes, String fileName}) pdf;
      final document = ReportDocument.fromId(editorDoc);
      if (document.isInvoiceDocument) {
        final invoicePdf = await buildInvoicePdfFile(
          context,
          invoices.first, InvoicePdfFileOptions(reference: reference, proforma: document == ReportDocument.proforma,
          copy: true,
          template: document == ReportDocument.proforma
              ? InvoicePdfTemplate(proforma: editorCurrentBands)
              : InvoicePdfTemplate(
                  header: editorCurrentBands.header,
                  body: editorCurrentBands.body,
                  footer: editorCurrentBands.footer,
                  // #872 — or the preview drops the page-2 strip.
                  continuation: editorCurrentBands.continuation,
                ),
          workspace: ref.read(currentWorkspaceProvider).value,
          reportImage: (name) =>
              ref.read(reportImageBytesProvider(name).future)));
        pdf = (bytes: invoicePdf.bytes, fileName: invoicePdf.fileName);
      } else if (document == ReportDocument.statement ||
          reportKindById(editorDoc, reminderLevels: editorReminderLevels)?.slot
              is ReportDocSlot) {
        // The letter documents: my own live data, or the sample.
        final data = withOwnerTexts(
            liveReportData(context, ref, editorDoc) ?? sampleReportData(l10nSync), editorCurrentTexts);
        final bands = editorCurrentBands.hasBands
            ? editorCurrentBands
            : defaultBandsForDoc(editorDoc, l10nSync);
        final report = renderReportBands(bands: bands, data: data) ??
            renderReportBands(
                bands: defaultBandsForDoc(editorDoc, l10nSync), data: data)!;
        Future<pw.Font> font(String asset) async =>
            pw.Font.ttf(await rootBundle.load(asset));
        final bytes = await buildBandedLetterPdf(
          report: report,
          reportImages: await resolveReportImages(ref, report),
          pageLabel: l10nSync.invoicePdfPage,
          documentTitle: l10nSync.billPdfTitle,
          baseFont: await font('assets/fonts/Roboto-Regular.ttf'),
          boldFont: await font('assets/fonts/Roboto-Bold.ttf'),
        );
        pdf = (
          bytes: bytes,
          fileName:
              '${safeFileSlug(l10nSync.billPdfTitle)}.pdf',
        );
      } else {
        final letter = await buildReminderPdfFile(
          context,
          ref,
          invoices.first,
          level: int.tryParse(editorDoc.substring(1)) ?? 1,
          draftBands: editorCurrentBands,
          reference: reference,
        );
        pdf = (bytes: letter.bytes, fileName: letter.fileName);
      }
      if (!mounted) return;
      if (download) {
        await savePdfToDownloads(
          context,
          ref,
          bytes: Uint8List.fromList(pdf.bytes),
          fileName: pdf.fileName,
        );
      } else {
        await ref.read(fileSharerProvider)(
          bytes: Uint8List.fromList(pdf.bytes),
          fileName: pdf.fileName,
          mimeType: 'application/pdf',
        );
      }
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'template pdf failed',
          error: e, stackTrace: st);
      if (mounted) {
        AppSnack.error(
          context,
          l10n.workspaceGenericError,
        );
      }
    } finally {
      if (mounted) editorUpdate(() => editorBusy = false);
    }
  }

  Future<void> editorInsertImage() async {
    final name = await showReportImagePicker(context, ref);
    if (name == null || !mounted) return;
    final designer = editorDesignerKey.currentState;
    if (editorVisual && designer != null) {
      // #822 — after the selected element, or at the header's end.
      designer.insertImage(name);
      return;
    }
    // Appended to the band a logo most likely belongs to; move it
    // anywhere afterwards.
    editorHeader.text =
        editorHeader.text.isEmpty ? '![$name]' : '${editorHeader.text}\n![$name]';
    editorUpdate(editorBumpEpoch);
  }

  void editorInsertMarkup(String markup) {
    final controller = editorFocusedBand ?? editorHeader;
    controller.value = insertMarkupAt(controller.value, markup);
  }

  /// #864 — the chips come from the registry, so a report kind added
  /// there appears here without this list being remembered.
  List<(String, String)> editorDocs(AppLocalizations l10n) => [
        for (final kind in reportKinds(reminderLevels: editorReminderLevels))
          (kind.id, reportKindLabel(l10n, kind)),
      ];

  Widget editorEditorArea(AppLocalizations l10n, {required bool sideBySide}) {
    if (editorVisual) {
      // #548 — the page-true design surface: one A4 page, the
      // document's margins, band strips, page-break guides, zoom, and
      // a Design ↔ Preview toggle (or both pages at once — #822).
      return ReportPageDesigner(
        key: editorDesignerKey,
        header: editorHeader,
        body: editorBody,
        footer: editorFooter,
        continuation: editorCurrentBands.continuation,
        headerLabel: l10n.invoiceTemplateHeaderLabel,
        bodyLabel: l10n.invoiceTemplateBodyLabel,
        footerLabel: l10n.invoiceTemplateFooterLabel,
        editorKeyPrefix: 'visual-$editorDoc-$editorVisualEpoch',
        previewData: () =>
            withOwnerTexts(liveReportData(context, ref, editorDoc) ?? sampleReportData(l10n), editorCurrentTexts),
        textKeys: editorCurrentTexts.keys.toList(),
        sideBySide: sideBySide,
        paper: kindPaperOf(ref, editorDoc, reminderLevels: editorReminderLevels) ?? Paper.a4,
      );
    }
    return ReportMarkupBands(
      header: editorHeader,
      body: editorBody,
      footer: editorFooter,
      onFocus: (band) => editorFocusedBand = band,
    );
  }
}
