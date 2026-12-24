// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The positioned layout of the open document as a file: out with "Export XML", back with "Import XML" or a dropped file.
import 'package:file_selector/file_selector.dart' show XFile;

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/report_kind.dart';
import '../invoice_documents.dart' show l10nForLanguage;
import '../report_layout_defaults.dart';
import '../report_layout_design_actions.dart';
import 'invoice_template_editor_actions.dart';

/// What the layout panel of the report editor does with files, over the drafts of the editor.
mixin ReportLayoutEditorActions on ReportTemplateEditorActions {
  /// What "Export XML" writes for the open document: its own layout, else the standard letter it is printed with, in the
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

  /// Reads a layout file into the editor; Save stores it. [dropped] is a file dropped on the panel, which takes the same
  /// way as a picked one.
  Future<void> editorImportLayout([XFile? dropped]) async {
    final kind = reportKindById(editorDoc, reminderLevels: editorReminderLevels);
    if (kind == null) return;
    final file = await importReportLayout(context, ref,
        kind: kind, reminderLevels: editorReminderLevels, dropped: dropped);
    if (file == null || !mounted) return;
    editorUpdate(() {
      editorLayoutDrafts[editorDoc] = file.layoutXml;
      // the file's texts land on the language being edited
      if (file.texts.isNotEmpty) {
        editorTextDrafts[editorLang] = {...editorTextsFor(editorLang), ...file.texts};
      }
    });
    AppSnack.success(context, context.l10n.reportLayoutImported);
  }
}
