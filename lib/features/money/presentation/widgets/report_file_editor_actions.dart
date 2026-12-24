// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The open document as a file: its design and its positioned layout, out with the export and back with the import or a
// dropped file. What comes in is a step of the draft; nothing is stored before Save.
import 'package:file_selector/file_selector.dart' show XFile;

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/report_kind.dart';
import '../invoice_documents.dart' show l10nForLanguage;
import '../report_design_actions.dart';
import '../report_layout_defaults.dart';
import '../report_layout_design_actions.dart';
import 'invoice_template_editor_actions.dart';
import 'report_editor_dialogs.dart';

/// What the report editor does with files, over its drafts.
mixin ReportFileEditorActions on ReportTemplateEditorActions {
  /// What "Export XML" writes for the open document: the layout it is printed with, else the standard letter, in the
  /// language that is edited and with the window of the business. Null when the document has neither.
  String? get editorLayoutToExport {
    final own = editorLayoutOfDoc;
    if (own != null) return own;
    return resolveLayoutXmlFor(
      // The chosen window alone: with bands of its own the document would have no letter, and a file is asked for.
      template: InvoicePdfTemplate(addressWindow: widget.initial.addressWindow),
      kindId: editorDoc,
      letterStandard: true,
      l10n: editorLang.isEmpty ? context.l10n : l10nForLanguage(editorLang),
      countryCode: editorBusiness.countryCode,
    );
  }

  /// Writes [editorLayoutToExport] out. The file names the document it belongs to, so importing it into another one is
  /// refused.
  Future<void> editorExportLayout() async {
    final kind = reportKindById(editorDoc, reminderLevels: editorReminderLevels);
    final xml = editorLayoutToExport;
    if (kind == null || xml == null) return; // the panel does not offer the export then
    await exportReportLayout(context, ref,
        kind: kind,
        language: editorLang,
        workspaceName: editorBusiness.name,
        layoutXml: xml,
        texts: editorCurrentTexts,
        exportedAt: ref.read(clockProvider).now());
  }

  /// Reads a layout file into the draft of the language that is edited. [dropped] is a file dropped on the panel, which
  /// takes the same way as a picked one. A layout that stands there already is replaced after a question, and the question
  /// comes once the file is known to be good.
  Future<void> editorImportLayout([XFile? dropped]) async {
    final kind = reportKindById(editorDoc, reminderLevels: editorReminderLevels);
    if (kind == null) return;
    final file = await importReportLayout(context, ref,
        kind: kind, reminderLevels: editorReminderLevels, dropped: dropped);
    if (file == null || !mounted) return;
    final l10n = context.l10n;
    if (editorDraft.layout.isNotEmpty && !await confirmReportReplace(context, body: l10n.reportLayoutReplaceBody)) return;
    if (!mounted) return;
    editorStep(editorDraft.withLayout(file.layoutXml, brought: file.texts, present: editorTextsFor(editorLang)));
    AppSnack.success(context, l10n.reportLayoutImported);
  }

  /// Takes the layout of the language that is edited away, after a question.
  Future<void> editorRemoveLayout() async {
    final l10n = context.l10n;
    final sure = await confirmReportReplace(context,
        title: l10n.reportLayoutRemoveTitle, body: l10n.reportLayoutRemoveBody, action: l10n.reportLayoutRemoveConfirm);
    if (sure && mounted) editorStep(editorDraft.withLayout(''));
  }

  /// #864 — write the open design out, its strip of page 2 included. The file names the report it
  /// belongs to, so importing it into another one is refused rather
  /// than silently retargeted.
  Future<void> editorExportDesign() async {
    final kind = reportKindById(editorDoc, reminderLevels: editorReminderLevels);
    if (kind == null) return;
    await exportReportDesign(
      context,
      ref,
      kind: kind,
      language: editorLang,
      workspaceName: editorBusiness.name,
      bands: editorCurrentBands,
      exportedAt: ref.read(clockProvider).now(),
    );
  }

  /// #864 — read one back into the document being edited. It lands in
  /// the editor, not in the workspace: nothing is stored until Save,
  /// which is what makes an import reviewable before it counts.
  Future<void> editorImportDesign([XFile? dropped]) async {
    final l10n = context.l10n;
    final kind = reportKindById(editorDoc, reminderLevels: editorReminderLevels);
    if (kind == null) return;
    final bands = await importReportDesign(
      context,
      ref,
      kind: kind,
      reminderLevels: editorReminderLevels,
      dropped: dropped,
    );
    if (bands == null || !mounted) return;
    // asked only now: a file that is refused replaces nothing
    if (!await editorConfirmReplace() || !mounted) return;
    editorApply(bands);
    AppSnack.info(
        context,
        l10n.reportDesignImported);
  }
}
