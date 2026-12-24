// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a design can print, tried before it is stored. It is printed as the documents are and the pages are thrown
// away: what a page has no room for shows nowhere else.
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/invoice_pdf.dart' show buildBandedLetterPdf;
import '../domain/invoice_pdf_template.dart';
import '../domain/invoice_report.dart';
import '../domain/report_kind.dart';
import '../domain/report_layout/bounded_template.dart';
import '../domain/report_layout/layout_render.dart';
import 'report_kind_labels.dart';
import 'report_layout_actions.dart' show traceRefusedDesign;
import 'report_layout_design_actions.dart' show layoutErrorText;
import 'widgets/report_editor_dialogs.dart' show reportLanguageName;

/// A changed design of the document [kind] in the language [lang]: its [bands] and its [layout], each empty when it was
/// not changed or taken away, the [paper] it prints on, and every set of [data] it is tried with.
typedef DesignTrial = ({
  ReportKind kind,
  String lang,
  ReportBands bands,
  String layout,
  Paper? paper,
  List<Map<String, Object?>> data,
});

/// The bands of a design, as places of a fault: the strip is the one at the top of every page after the first.
enum DesignBand { header, body, footer, strip }

/// A design that cannot print: which one, where in it, and why.
class UnprintableDesign {
  const UnprintableDesign({required this.kind, required this.lang, this.band, this.refusal});

  /// The document.
  final ReportKind kind;

  /// The language of the design; '' is the default one.
  final String lang;

  /// The band at fault; null in a layout, and where no single band is.
  final DesignBand? band;

  /// Why, with the place; null when the page could not be built for a reason that names none.
  final LayoutException? refusal;

  /// The sentence a person reads: the document, the language, the place and the cause.
  String sentence(AppLocalizations l10n) {
    final why = refusal;
    final cause = why == null ? l10n.reportDesignCauseUnknown : layoutErrorText(l10n, why);
    final place = switch (band) {
      DesignBand.header => l10n.reportDesignPlaceHeader,
      DesignBand.body => l10n.reportDesignPlaceBody,
      DesignBand.footer => l10n.reportDesignPlaceFooter,
      DesignBand.strip => l10n.reportDesignPlaceStrip,
      null => null,
    };
    return l10n.reportDesignCannotPrint(
      reportKindLabel(l10n, kind),
      reportLanguageName(l10n, lang),
      place == null ? cause : l10n.reportDesignCauseIn(place, cause),
    );
  }
}

/// Prints every design of [trials] with each of its data and keeps no page. Answers the first one that cannot print, or
/// null when all of them can.
///
/// Pictures are left out: they come over the network, and one that does not answer says nothing about the design.
Future<UnprintableDesign?> tryDesigns(Iterable<DesignTrial> trials) async {
  if (trials.isEmpty) return null;
  final fonts = (
    base: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf')),
  );
  for (final trial in trials) {
    for (final data in trial.data) {
      final refused = (trial.layout.isEmpty ? null : await _tryLayout(trial, data, fonts)) ??
          (trial.bands.hasBands ? await _tryBands(trial, data, fonts) : null);
      if (refused != null) return refused;
    }
  }
  return null;
}

/// The two fonts of every document, loaded once for all trials.
typedef _Fonts = ({pw.Font base, pw.Font bold});

/// Reads the layout of [trial] strictly, filled with [data], and prints it.
Future<UnprintableDesign?> _tryLayout(DesignTrial trial, Map<String, Object?> data, _Fonts fonts) => _printed(trial, () {
      final read = renderLayoutDocument(trial.layout, data, strict: true);
      final paper = trial.paper;
      return buildLayoutPdf(
        document: paper == null ? read : read.onPaper(paper),
        data: data,
        documentTitle: trial.kind.id,
        pageLabel: '',
        baseFont: fonts.base,
        boldFont: fonts.bold,
        numberFirstPage: trial.kind.numbersFirstPage,
      );
    });

/// Fills the bands of [trial] with [data] and prints them.
Future<UnprintableDesign?> _tryBands(DesignTrial trial, Map<String, Object?> data, _Fonts fonts) async {
  // Asked before the bands are filled for printing, which traces the engine's own words when it fails.
  final broken = _brokenBand(trial, {...InvoicePdfTemplate.placeholderDefaults, ...data});
  if (broken != null) return broken;
  final report = renderReportBands(bands: trial.bands, data: data);
  if (report == null) return UnprintableDesign(kind: trial.kind, lang: trial.lang);
  final paper = trial.paper;
  final numbered = report.numberedFor(trial.kind.id);
  return _printed(
    trial,
    () => buildBandedLetterPdf(
      report: paper == null ? numbered : numbered.onPaper(paper),
      pageLabel: '',
      documentTitle: trial.kind.id,
      baseFont: fonts.base,
      boldFont: fonts.bold,
    ),
  );
}

/// Runs [print]. Whatever it throws means that the design of [trial] cannot print.
Future<UnprintableDesign?> _printed(DesignTrial trial, Future<Object?> Function() print) async {
  try {
    await print();
    return null;
  } on LayoutException catch (e, st) {
    traceRefusedDesign('the trial of ${trial.kind.id}', e, st, instead: 'saying why');
    return UnprintableDesign(kind: trial.kind, lang: trial.lang, refusal: e);
  } on Object catch (e, st) {
    // The type alone: the text of an error may quote what the document says.
    TraceLogger.instance.warn('money', 'the trial of ${trial.kind.id} could not be printed', error: e.runtimeType, stackTrace: st);
    return UnprintableDesign(kind: trial.kind, lang: trial.lang);
  }
}

/// Which band of [trial] cannot be filled with [data], and the placeholder in it that is at fault. Null when all can.
UnprintableDesign? _brokenBand(DesignTrial trial, Map<String, Object?> data) {
  final bands = trial.bands;
  for (final (band, source) in [
    (DesignBand.header, bands.header),
    (DesignBand.body, bands.body),
    (DesignBand.footer, bands.footer),
    (DesignBand.strip, bands.continuation),
  ]) {
    if (_fillRefusalOf(source, data) case final refusal?) {
      return UnprintableDesign(kind: trial.kind, lang: trial.lang, band: band, refusal: refusal);
    }
  }
  return null;
}

/// Why the text [source] of a band cannot be filled with [data], with the placeholder at fault as the place. Null when
/// it can.
LayoutException? _fillRefusalOf(String source, Map<String, Object?> data) {
  try {
    boundedTemplate(source)(Map.of(data));
    return null;
  } on LayoutException catch (e, st) {
    traceRefusedDesign('the trial of a band', e, st, instead: 'saying why');
    return e;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the trial of a band could not be filled', error: e.runtimeType, stackTrace: st);
    return LayoutException(LayoutError.liquid, '$e', place: brokenTagOf(source, data), cause: e, stackTrace: st);
  }
}
