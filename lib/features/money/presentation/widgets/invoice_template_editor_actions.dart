// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the actions of the invoice report editor: save, the markup and image
// inserts. The drafts and their history are in report_draft_actions.dart, the
// preview and the PDF in report_draft_documents.dart, the files in
// report_file_editor_actions.dart.
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/save_designs.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/report_kind.dart';
import '../design_trial.dart';
import '../report_defaults.dart';
import '../../providers/own_prices_provider.dart';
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

  /// Stores what was changed on this page over the designs as they are stored now, so that what somebody else saved while
  /// the page was open stays. Every changed design is printed before; when one cannot print, or the save fails, nothing is
  /// stored, the person is told, and the draft stays open.
  Future<void> editorSave() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    editorUpdate(() => editorBusy = true);
    final trials = await editorTrials();
    if (!mounted) return;
    final change = editorChange(editorReminderLevels);
    final save = ref.read(saveDesignsProvider);
    UnprintableDesign? refused;
    final problem = await guardSave(
      domain: 'money',
      message: 'set invoice template failed',
      saves: SavedTables(ref, const ['workspaces']),
      action: () async {
        refused = await tryDesigns(trials);
        if (refused == null) await save(workspace.id, change);
      },
      problem: (e) => guardedFailureText(l10n, e, otherwise: l10n.reportDesignNotSaved),
    );
    if (!mounted) return;
    editorUpdate(() => editorBusy = false);
    if (refused case final design?) editorGoTo(design.lang, design.kind.id);
    if (problem ?? refused?.sentence(l10n) case final why?) {
      AppSnack.error(context, why);
      return;
    }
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
    // the preview of the agreement shows the person's own prices as soon as they answered, and keeps them
    if (ReportDocument.fromId(editorDoc) == ReportDocument.agreement) {
      if (ref.watch(myMemberProvider).value case final me?) ref.watch(agreementFactsProvider(me.id));
    }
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
