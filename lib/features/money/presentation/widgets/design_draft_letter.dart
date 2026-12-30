// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A design that is not stored, as the letter it would print: the open draft of the report editor, and the version of a
// document that somebody else saved meanwhile.
import 'package:deskilo_document_model/layout_units.dart' show LayoutException;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/language_words.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/design_part.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/invoice_report.dart';
import '../../domain/report_kind.dart';
import '../../domain/report_layout/layout_render.dart';
import '../invoice_documents.dart';
import '../prepared_letter.dart';
import '../printed_design.dart';
import '../report_defaults.dart';
import '../report_kind_labels.dart';
import '../report_layout_actions.dart';
import 'report_band_words.dart';
import 'template_live_data.dart';

/// A design as a document, and whether sample data fills it.
typedef DesignLetter = ({PreparedLetter letter, bool simulated});

/// Showing a design that is not stored.
extension ShownDesignLetter on DesignLetter {
  /// Shows it on the screen, without a file.
  Future<void> show(BuildContext context, WidgetRef ref) => letter.show(context, ref, simulated: simulated);
}

/// Which document of a [template] is printed, in which language and with which texts of the business.
typedef DesignDraft = ({String lang, String doc, InvoicePdfTemplate template, Map<String, String> texts, int reminderLevels});

/// The [draft] as the document it prints. A design that cannot be filled answers null, once the person was told
/// why: in the designer the reason is worth more than the design that would print instead.
DesignLetter? prepareDesignLetter(BuildContext context, WidgetRef ref, DesignDraft draft) {
  final (:lang, :doc, :template, :texts, :reminderLevels) = draft;
  final words = lang.isEmpty ? context.l10n : wordsInMemory(lang);
  final live = liveReportData(context, ref, doc);
  final data = withOwnerTexts(live ?? sampleReportData(words), texts);
  final design = workspaceDesignOf(ref, doc, language: lang, l10n: words, draft: template);
  final refusal = _refusalOf(context, doc, design, data);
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
      kind: doc,
      title: reportKindLabel(words, reportKindById(doc, reminderLevels: reminderLevels)!),
      data: data,
      design: design,
      report: report.numberedFor(doc),
      pageLabel: words.invoicePdfPage,
      paper: kindPaperOf(ref, doc, reminderLevels: reminderLevels),
      watermark: development.isEmpty ? sample : development,
    ),
  );
}

/// Why [design] of the document [doc] cannot be filled with [data], or null when it can.
String? _refusalOf(BuildContext context, String doc, PrintedDesign design, Map<String, Object?> data) {
  switch (design) {
    case BandDesign(:final bands):
      final fault = reportBandsError(bands: bands, data: data);
      return fault == null ? null : reportBandFaultText(fault, context.l10n);
    case LayoutDesign(:final xml):
      try {
        renderLayoutDocument(xml, data);
        return null;
      } on LayoutException catch (e, st) {
        traceRefusedDesign('report draft for $doc', e, st, instead: 'saying why');
        return layoutRefusalText(e);
      }
  }
}

/// The document of [part] as it prints with [designs]; null like [prepareDesignLetter]. [reminderLevels] are the levels
/// the business reminds in.
DesignLetter? preparePartLetter(
  BuildContext context,
  WidgetRef ref,
  DesignPart part,
  InvoicePdfTemplate designs, {
  int reminderLevels = 0,
}) => prepareDesignLetter(context, ref, (
  lang: part.lang,
  doc: part.name,
  template: designs,
  texts: designs.forLocale(part.lang).texts,
  reminderLevels: reminderLevels,
));
