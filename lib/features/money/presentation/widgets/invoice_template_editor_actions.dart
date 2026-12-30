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
import '../../domain/design_part.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/report_kind.dart';
import '../../providers/own_prices_provider.dart';
import '../design_trial.dart';
import '../report_defaults.dart';
import '../report_kind_labels.dart';
import '../report_layout_actions.dart' show kindPaperOf;
import 'design_moved_question.dart';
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

  /// Stores what was changed on this page and leaves what somebody else saved while it was open. Every changed design is
  /// printed before; when one cannot print, or the save fails, nothing is stored, the person is told, and the draft stays
  /// open. A document somebody else changed too is asked about: with the other version taken the page stays open, so that
  /// this step can be undone.
  Future<void> editorSave() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final theirs = <DesignPart>{};
    while (true) {
      final moved = await _saveOnce(workspace.id);
      if (moved == null || !mounted) return;
      if (moved.isEmpty) break;
      final answers = await askAboutMovedDesigns(context, moved, look: editorLookAt);
      if (answers == null || !mounted) return;
      theirs.addAll(_decide(moved, answers));
    }
    if (theirs.isNotEmpty) {
      editorUpdate(editorKeptOpen);
      final undone = theirs.every((part) => part.sort == DesignPartSort.document);
      AppSnack.info(context, undone ? l10n.designMovedTaken : l10n.designMovedTakenText);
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

  /// One attempt to save. Answers what somebody else changed meanwhile, nothing when it is saved, and null once the person
  /// was told why it is not.
  Future<List<MovedDesign>?> _saveOnce(String workspaceId) async {
    final l10n = context.l10n;
    editorUpdate(() => editorBusy = true);
    final trials = await editorTrials();
    if (!mounted) return null;
    final edit = editorEdit(editorReminderLevels);
    final save = ref.read(saveDesignsProvider);
    UnprintableDesign? refused;
    var moved = const <MovedDesign>[];
    final problem = await guardSave(
      domain: 'money',
      message: 'set invoice template failed',
      saves: SavedTables(ref, const ['workspaces']),
      action: () async {
        refused = await tryDesigns(trials);
        if (refused == null) moved = await movedDesignsOf(() => save(workspaceId, edit));
      },
      problem: (e) => guardedFailureText(l10n, e, otherwise: l10n.reportDesignNotSaved),
    );
    if (!mounted) return null;
    editorUpdate(() => editorBusy = false);
    if (refused case final design?) editorGoTo(design.lang, design.kind.id);
    if (problem ?? refused?.sentence(l10n) case final why?) {
      AppSnack.error(context, why);
      return null;
    }
    return moved;
  }

  /// Carries out the [answers] about what [moved]: each part counts as seen as it is stored now, so that the draft goes
  /// over that version, and where the other version was taken it becomes the draft. Answers the parts it was taken of.
  List<DesignPart> _decide(List<MovedDesign> moved, Map<DesignPart, DesignAnswer> answers) {
    for (final (:part, :value) in moved) {
      editorSaw(part, value.now);
    }
    final theirs = [for (final MapEntry(key: part, value: answer) in answers.entries) if (answer == DesignAnswer.theirs) part];
    for (final part in theirs) {
      editorTakeSeen(part);
    }
    editorRedraw();
    return theirs;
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
