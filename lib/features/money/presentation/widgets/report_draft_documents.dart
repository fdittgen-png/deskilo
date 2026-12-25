// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The documents of the open draft in the report editor: its quick preview and
// its PDF. Both are made from one prepared letter, so the person who designs a
// document looks at what it will print.
import 'dart:typed_data';

import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/language_words.dart';
import '../../../../core/share/file_sharer.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/invoice_report.dart';
import '../../domain/report_kind.dart';
import '../../domain/report_layout/layout_render.dart';
import '../../domain/report_template_assembly.dart' show reportDraftKey, reportTemplateLanguages;
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import '../design_trial.dart';
import '../document_pictures.dart';
import '../invoice_actions.dart';
import '../invoice_documents.dart';
import '../prepared_letter.dart';
import '../printed_design.dart';
import '../report_defaults.dart';
import '../report_facts_of.dart' show invoicePrintPeopleOf;
import '../report_kind_labels.dart';
import '../report_layout_actions.dart';
import 'report_band_words.dart';
import 'report_draft_actions.dart';
import 'template_live_data.dart';

/// The open draft as a document, and whether sample data fills it.
typedef _DraftDocument = ({PreparedLetter letter, bool simulated});

/// Shows and prints what the open draft makes of its document.
mixin ReportDraftDocuments on ReportDraftActions {
  /// Whether the editor saves or prints, and takes nothing else meanwhile.
  abstract bool editorBusy;

  /// The texts of the business in the language that is edited, unsaved ones included.
  Map<String, String> get editorCurrentTexts;

  /// Shows the open document at once, without a file: with live data where there is some, else with a sample.
  Future<void> editorQuickPreview() async {
    final document = _prepare();
    if (document == null) return;
    final (:letter, :simulated) = document;
    // Only these documents show the newest invoice; the others are named by what they are.
    final ofInvoice = editorKind.isReminder || editorKind.document.isInvoiceDocument;
    await letter.show(context, ref,
        simulated: simulated,
        named: simulated || !ofInvoice ? null : (title: context.l10n.reportPreviewTitle, download: null));
  }

  /// Prints the open document from the unsaved draft, and either downloads the file or hands it to another app.
  Future<void> editorPdf({required bool download}) async {
    final l10n = context.l10n;
    editorUpdate(() => editorBusy = true);
    try {
      await readDocumentPolicies(ref);
      final invoices = await ref.read(invoicesProvider.future);
      if (!mounted) return;
      final pdf = await _file(invoices.firstOrNull);
      if (pdf == null || !mounted) return;
      final bytes = Uint8List.fromList(pdf.bytes);
      if (download) {
        await savePdfToDownloads(context, ref, bytes: bytes, fileName: pdf.fileName);
      } else {
        await ref.read(fileSharerProvider)(bytes: bytes, fileName: pdf.fileName, mimeType: 'application/pdf');
      }
    } on LayoutException catch (e, st) {
      // Bands that a page has no room for: what to change in them is what the person needs to know here.
      traceRefusedDesign('report draft for $editorDoc', e, st, instead: 'saying why');
      if (mounted) AppSnack.error(context, l10n.reportDesignerError(layoutRefusalText(e)));
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'template pdf failed', error: e, stackTrace: st);
      if (mounted) AppSnack.error(context, l10n.biPdfFailed);
    } finally {
      if (mounted) editorUpdate(() => editorBusy = false);
    }
  }

  /// The file of the open document. An invoice, a proforma and a reminder are about the [newest] invoice; without one,
  /// and for every other document, the prepared letter itself is printed. Null when the person was told why there is none.
  Future<({List<int> bytes, String fileName})?> _file(Invoice? newest) async {
    final document = _prepare();
    if (document == null) return null;
    final kind = editorKind;
    if (newest == null || !(kind.isReminder || kind.document.isInvoiceDocument)) {
      return preparedLetterPdf(ref, document.letter);
    }
    final reference = workspaceTaxReference(ref);
    if (reference == null) {
      AppSnack.error(context, context.l10n.workspaceTaxContextNotReady, replace: true);
      return null;
    }
    // The invoice keeps its own language. The design a person has open is printed all the same, whichever language it is
    // made for, or the file would show another one than the page does.
    final open = editorAssemble(editorReminderLevels).onlyIn(editorLang);
    if (kind.slot case ReportReminderSlot(:final level)) {
      final letter = await buildReminderPdfFile(context, ref, newest, level: level, reference: reference, draft: open);
      return (bytes: letter.bytes, fileName: letter.fileName);
    }
    return buildInvoicePdfFile(context, newest, InvoicePdfFileOptions(
      reference: reference,
      proforma: kind.document == ReportDocument.proforma,
      copy: true,
      template: open,
      workspace: ref.read(currentWorkspaceProvider).value,
      reportImage: DocumentPictures(ref, of: newest.workspaceId).named,
      people: invoicePrintPeopleOf(ref, newest),
    ));
  }

  /// The open draft as the document it prints. A design that cannot be filled answers null, once the person was told
  /// why: in the designer the reason is worth more than the design that would print instead.
  _DraftDocument? _prepare() {
    final words = editorWords;
    final live = liveReportData(context, ref, editorDoc);
    final data = withOwnerTexts(live ?? sampleReportData(words), editorCurrentTexts);
    final design = workspaceDesignOf(ref, editorDoc,
        language: editorLang, l10n: words, draft: editorAssemble(editorReminderLevels));
    final refusal = _refusalOf(design, data);
    if (refusal != null) {
      AppSnack.error(context, context.l10n.reportDesignerError(refusal));
      return null;
    }
    final BandDesign(:bands, :shipped) = design.onBands;
    final report = renderReportBands(bands: bands, data: data) ?? renderReportBands(bands: shipped, data: data)!;
    // One word runs across a page: that nothing of a development business is real comes before what fills the page.
    final development = developmentMark(context, ref);
    final sample = live == null ? words.setupGrowSampleNumber : '';
    return (
      simulated: live == null,
      letter: PreparedLetter(
        kind: editorDoc,
        title: reportKindLabel(words, editorKind),
        data: data,
        design: design,
        report: report.numberedFor(editorDoc),
        pageLabel: words.invoicePdfPage,
        paper: kindPaperOf(ref, editorDoc, reminderLevels: editorReminderLevels),
        watermark: development.isEmpty ? sample : development,
      ),
    );
  }

  /// Why [design] cannot be filled with [data], or null when it can.
  String? _refusalOf(PrintedDesign design, Map<String, Object?> data) {
    switch (design) {
      case BandDesign(:final bands):
        final fault = reportBandsError(bands: bands, data: data);
        return fault == null ? null : reportBandFaultText(fault, context.l10n);
      case LayoutDesign(:final xml):
        try {
          renderLayoutDocument(xml, data);
          return null;
        } on LayoutException catch (e, st) {
          traceRefusedDesign('report draft for $editorDoc', e, st, instead: 'saying why');
          return layoutRefusalText(e);
        }
    }
  }

  /// Every design changed here with what it is tried on: the newest document of its kind where there is one, the sample
  /// with every field filled, and no data at all.
  Future<List<DesignTrial>> editorTrials() async {
    final (:bands, :layouts) = editorChanged(editorReminderLevels);
    final keys = {...bands.keys, ...layouts.keys};
    if (keys.isEmpty) return const [];
    // The newest invoice may not have been read yet. Somebody who cannot read it still saves: the sample stands in.
    await runGuarded(context,
        domain: 'money', message: 'read invoices for the trial of designs failed', action: () => ref.read(invoicesProvider.future));
    if (!mounted) return const [];
    return [
      for (final lang in ['', ...reportTemplateLanguages])
        for (final kind in reportKinds(reminderLevels: editorReminderLevels))
          if (reportDraftKey(lang, kind.id) case final key when keys.contains(key))
            (
              kind: kind,
              lang: lang,
              bands: bands[key] ?? ReportBands.empty,
              layout: layouts[key] ?? '',
              paper: kindPaperOf(ref, kind.id, reminderLevels: editorReminderLevels),
              data: [
                for (final data in [
                  ?liveReportData(context, ref, kind.id),
                  sampleReportData(lang.isEmpty ? context.l10n : wordsInMemory(lang)),
                  const <String, Object?>{},
                ])
                  withOwnerTexts(data, {
                    ...editorTextsFor(''),
                    for (final MapEntry(key: name, :value) in editorTextsFor(lang).entries)
                      if (value.isNotEmpty) name: value,
                  }),
              ],
            ),
    ];
  }
}
