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
import '../../domain/report_template_assembly.dart';
import '../invoice_documents.dart' show l10nForLanguage;
import '../report_design_actions.dart';
import '../report_edit_history.dart' show ReportDraft;
import '../report_layout_defaults.dart';
import '../report_layout_design_actions.dart';
import 'invoice_template_editor_actions.dart';
import 'report_editor_dialogs.dart';

/// What the report editor does with files, over its drafts.
mixin ReportFileEditorActions on ReportTemplateEditorActions {
  /// Opens [named], the language a file names, so that what the file brings lands there; a file that names none is for the
  /// language on the screen. False when it must not: the person said no, or the editor does not offer that language, which
  /// is said.
  ///
  /// At most one question is asked. On the screen's own language it is [replaceBody], and only when there [isTaken] the
  /// place the file goes to. For another language it is [question] with its name, followed by [replaced] when the place
  /// is taken there.
  Future<bool> _openLanguageOfFile(
    String? named, {
    required bool Function(ReportDraft draft) isTaken,
    required String replaceBody,
    required String Function(String language) question,
    required String replaced,
  }) async {
    final l10n = context.l10n;
    final language = named ?? editorLang;
    if (language.isNotEmpty && !reportTemplateLanguages.contains(language)) {
      AppSnack.error(context, l10n.reportFileLanguageNotOffered(reportLanguageName(l10n, language)));
      return false;
    }
    final taken = isTaken(editorDraftOf(language, editorDoc));
    if (language == editorLang) {
      return !taken || (await confirmReportReplace(context, body: replaceBody) && mounted);
    }
    final sure = await confirmReportReplace(context,
        title: l10n.reportFileLanguageTitle,
        body: [question(reportLanguageName(l10n, language)), if (taken) replaced].join('\n\n'),
        action: l10n.reportFileLanguageConfirm);
    if (!sure || !mounted) return false;
    editorSwitchLang(language);
    return true;
  }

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

  /// Reads a layout file into the draft of the language it names, which is opened for it. [dropped] is a file dropped on the panel, which
  /// takes the same way as a picked one. A layout that stands there already is replaced after a question, and the question
  /// comes once the file is known to be good.
  Future<void> editorImportLayout([XFile? dropped]) async {
    final kind = reportKindById(editorDoc, reminderLevels: editorReminderLevels);
    if (kind == null) return;
    final file = await importReportLayout(context, ref,
        kind: kind, reminderLevels: editorReminderLevels, dropped: dropped);
    if (file == null || !mounted) return;
    final l10n = context.l10n;
    final open = await _openLanguageOfFile(file.language,
        isTaken: (draft) => draft.layout.isNotEmpty,
        replaceBody: l10n.reportLayoutReplaceBody,
        question: l10n.reportLayoutFileLanguageBody,
        replaced: l10n.reportLayoutFileLanguageReplaces);
    if (!open || !mounted) return;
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

  /// #864 — read one back into the document being edited, in the
  /// language the file names, which is opened for it. It lands in the editor, not in the workspace: nothing is stored until Save,
  /// which is what makes an import reviewable before it counts.
  Future<void> editorImportDesign([XFile? dropped]) async {
    final l10n = context.l10n;
    final kind = reportKindById(editorDoc, reminderLevels: editorReminderLevels);
    if (kind == null) return;
    final file = await importReportDesign(
      context,
      ref,
      kind: kind,
      reminderLevels: editorReminderLevels,
      dropped: dropped,
    );
    if (file == null || !mounted) return;
    // asked only now: a file that is refused replaces nothing
    final open = await _openLanguageOfFile(file.language,
        isTaken: (draft) => bandsThatPrint(draft.bands).hasBands,
        replaceBody: l10n.reportDesignerReplaceBody,
        question: l10n.reportDesignFileLanguageBody,
        replaced: l10n.reportDesignFileLanguageReplaces);
    if (!open || !mounted) return;
    editorApply(file.bands);
    AppSnack.info(
        context,
        l10n.reportDesignImported);
  }
}
