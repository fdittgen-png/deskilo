// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice REPORTING engine (#470) — a rebuild of the classic banded
// report model (JasperReports/Crystal Reports): a header band, a detail
// band carrying the invoice lines, and a footer band. Each band is a
// LIQUID template (the template language built for end users —
// `{{ field }}`, `{% if %}`, `{% for %}`, filters), rendered against
// the invoice data; the rendered text then maps line-by-line onto PDF
// blocks through a small markup:
//
//   `# text`   → document title        `## text` → section heading
//   `> text`   → small muted text      `---`     → accent divider
//   `a | b`    → table row, cells after the first right-aligned
//   `= a | b`  → bold table row (headers, totals)
//   blank line → vertical spacing      anything else → body text
//   `![name]` → an image from the workspace's report-image library
//   (#488) — the logo, a stamp, a signature scan; unresolved names
//   render as nothing. `![name|size|align]` (#822) sizes it S/M/L and
//   aligns it left/center/right; a bare `![name]` stays medium, left.
//   XL (#2898) is a picture the page is about — a level's plan.
//   `:::` … `|||` … `:::` → side-by-side columns (#482): the fenced
//   region is split at `|||` into equal-width columns, each parsed with
//   the same markup. An empty first column pushes the second to the
//   right — the classic seller-left/client-right address row and the
//   right-aligned totals block of a French facture.
//
// A band that fails to parse or render NEVER blocks an invoice: the
// caller falls back to the built-in layout.
//
// #4160 -- the block vocabulary, the markup parser and the rendered bands moved
// to the neutral document model (package:deskilo_document_model/report_blocks.dart);
// what stays here is the LIQUID expansion, the invoice placeholder defaults
// and the report-kind policy. This file re-exports the neutral names so the
// in-repository callers keep working.
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/markup_guard.dart';
import 'package:deskilo_document_model/report_blocks.dart';

import '../../../core/trace/trace_logger.dart';
import 'invoice_pdf_template.dart';
import 'report_kind.dart';
import 'report_layout/bounded_template.dart';

export 'package:deskilo_document_model/report_blocks.dart';

/// The rendered bands of one invoice document (the neutral [RenderedReport]).
typedef InvoiceReport = RenderedReport;

/// The report-kind policy over the neutral bands.
extension InvoiceReportKind on RenderedReport {
  /// This report with page 1 numbered when the kind [kindId] asks for it.
  RenderedReport numberedFor(String kindId) =>
      withNumberFirstPage(reportKindById(kindId)?.numbersFirstPage ?? false);
}

/// [data] of a report with every value in it passed through [change], the values inside lists and rows too; whatever is
/// no text stays as it is. The owner's own wording is a part of the design and no value: it passes through [wording], or
/// stays as it was typed.
Object? mapReportTexts(
  Object? data,
  String Function(String value) change, {
  String Function(String text)? wording,
}) => switch (data) {
      final OwnerTexts texts => wording == null ? texts : texts.mapValues(wording),
      final String text => change(text),
      final List<dynamic> list => [for (final entry in list) mapReportTexts(entry, change, wording: wording)],
      final Map<dynamic, dynamic> row => <String, Object?>{
          for (final entry in row.entries) '${entry.key}': mapReportTexts(entry.value, change, wording: wording),
        },
      _ => data,
    };

/// Renders ONE band set (#472: the invoice's own, or a reminder
/// level's). Same contract: null on empty or broken bands.
RenderedReport? renderReportBands({
  required ReportBands bands,
  required Map<String, Object?> data,
}) {
  if (!bands.hasBands) return null;
  try {
    final fields = _fieldsOf(data);
    List<ReportBlock> band(String source) => _printedBand(source, fields);
    return RenderedReport(
      header: band(bands.header),
      body: band(bands.body),
      footer: band(bands.footer),
      continuation: band(bands.continuation),
    );
  } on Object catch (e, st) {
    // The type alone: the words of the engine may quote what the document says.
    TraceLogger.instance.warn(
        'money', 'report bands failed — using the built-in layout',
        error: e.runtimeType, stackTrace: st);
    return null;
  }
}

/// What the bands of a document read: [data], and every known field that is missing in it as an empty one.
Map<String, Object?> _fieldsOf(Map<String, Object?> data) {
  // An absent field must be EMPTY, not nil, or `{% if x != "" %}` passes and
  // the band prints a bare label. The caller's data always wins.
  // A value is never markup: a customer called "A | B" is no table row.
  return mapReportTexts({
    ...InvoicePdfTemplate.placeholderDefaults,
    ...data,
  }, guardMarkup)! as Map<String, Object?>;
}

/// The blocks the band [source] prints with [fields]; throws what the template engine throws.
List<ReportBlock> _printedBand(String source, Map<String, Object?> fields) =>
    parseReportMarkup(boundedTemplate(source)(Map.of(fields)));

/// The parts of a document a design writes: the three bands of the page and the strip at the top of page 2.
enum ReportBandPart { header, body, footer, continuation }

/// A mistake in a design: the [band] it is in, and why it cannot be filled, with the placeholder at fault as the place.
/// The band is no word a person reads; the designer says its name.
typedef ReportBandFault = ({ReportBandPart band, LayoutException refusal});

/// Why [renderReportBands] answers null for [bands] with [data], for the designer to show. Null when every band renders.
/// It fills the bands as the renderer does, so that a field without a value is no mistake here and none there.
ReportBandFault? reportBandsError({
  required ReportBands bands,
  required Map<String, Object?> data,
}) {
  final fields = _fieldsOf(data);
  for (final (band, source) in [
    (ReportBandPart.header, bands.header),
    (ReportBandPart.body, bands.body),
    (ReportBandPart.footer, bands.footer),
    (ReportBandPart.continuation, bands.continuation),
  ]) {
    try {
      _printedBand(source, fields);
    } on Object catch (e, st) {
      final refusal = e is LayoutException
          ? e
          : LayoutException(LayoutError.liquid, '$e',
              place: brokenTagOf(source, fields) ?? layoutExcerpt(source), cause: e, stackTrace: st);
      // The place is the design's own text. Of the engine's fault only its kind is named: its words may quote what the document says.
      TraceLogger.instance.warn('money', 'report band ${band.name} failed at ${refusal.place}',
          error: e.runtimeType, stackTrace: refusal.stackTrace ?? st);
      return (band: band, refusal: refusal);
    }
  }
  return null;
}
