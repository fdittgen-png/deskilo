// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the actions of the invoice report editor: save, the markup and image
// inserts. The drafts and their history are in report_draft_actions.dart, the
// preview and the PDF in report_draft_documents.dart, the files in
// report_file_editor_actions.dart.
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/report_kind.dart';
import '../../providers/money_providers.dart';
import '../report_defaults.dart';
import '../report_kind_labels.dart';
import '../report_layout_actions.dart' show kindPaperOf;
import 'report_draft_actions.dart';
import 'report_draft_documents.dart';
import 'report_editor_dialogs.dart';
import 'report_image_picker.dart';
import 'report_markup_guide.dart';
import 'report_page_designer.dart';
import 'report_template_toolbar.dart';
import 'template_live_data.dart';

/// What the report editor does with the open draft beside showing and printing it: saving, and what is inserted into it.
mixin ReportTemplateEditorActions on ReportDraftActions, ReportDraftDocuments {
  abstract TextEditingController? editorFocusedBand;
  bool get editorVisual;

  /// The business whose documents are edited: its name, and the country that says how they are printed. Both are empty
  /// while the workspace is not there yet.
  ({String name, String countryCode}) get editorBusiness {
    final workspace = ref.read(currentWorkspaceProvider).value;
    return (name: workspace?.name ?? '', countryCode: workspace?.countryCode ?? '');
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

  /// Presets and the reset replace the bands of a document: asks first when it has some of its own.
  Future<bool> editorConfirmReplace() async =>
      !editorHasOwnBands(editorDraft) || await confirmReportReplace(context);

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
