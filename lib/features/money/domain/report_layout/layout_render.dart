// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 — the positioned engine: a [LayoutDocument] to a PDF.
//
// The banded engine let position fall out of flow. Here every zone and
// every element resolves its own lengths against the box it sits in,
// so a design that says `x="110mm" y="45mm"` lands there, and the
// conformance harness can measure that it did. The four zones keep the
// #872 contract — header on page one, continuation after, footer on
// every page, body the only thing that flows — because the design says
// so, not because the engine assumed it.
//
// #2592 — the drawing lives in packages/deskilo_document_pdf. What stays
// here is Deskilo's: the Liquid pass with the invoice placeholders, the
// recipient read from the invoice data map, and the band-markup bridge.
import 'dart:typed_data';

import 'package:deskilo_document_model/layout_model.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/layout_xml.dart';
import 'package:deskilo_document_model/markup_guard.dart';
import 'package:deskilo_document_pdf/deskilo_document_pdf.dart' as doc;
import 'package:pdf/widgets.dart' as pw;

import '../invoice_pdf_template.dart';
import '../invoice_report.dart';
import 'bounded_template.dart';

export 'package:deskilo_document_pdf/deskilo_document_pdf.dart'
    show layoutImageNames;

/// The Liquid pass, then the XML parse — the same order the bands use.
///
/// String VALUES are guarded and XML-escaped before Liquid sees them, so a member
/// called "Smith & Sons" cannot turn the document into something that
/// is no longer XML. The template itself is never escaped: it IS the
/// XML. Placeholders are seeded first (#875), so an absent one is empty
/// rather than nil and a guarded element vanishes cleanly.
///
/// [strict] is for checking a design, never for printing one: see [parseLayoutXml] and [boundedTemplate], which refuses a
/// design that asks for endless work either way.
LayoutDocument renderLayoutDocument(
  String xml,
  Map<String, Object?> data, {
  bool strict = false,
}) {
  final seeded = mapReportTexts({
    ...InvoicePdfTemplate.placeholderDefaults,
    ...data,
  }, (value) => _escaped(guardMarkup(value)), wording: _escaped)! as Map<String, Object?>;
  final fill = boundedTemplate(xml, strict: strict);
  final String rendered;
  try {
    rendered = fill(seeded);
  } on LayoutException {
    // a design that asks for endless work is refused with its own place, and no tag of it is tried by itself
    rethrow;
  } catch (e, st) {
    throw LayoutException(LayoutError.liquid, '$e', place: brokenTagOf(xml, seeded), cause: e, stackTrace: st);
  }
  return parseLayoutXml(rendered, strict: strict);
}

/// Every placeholder and condition of a layout; one that is not closed runs to the end of its line.
final RegExp _tags = RegExp(r'\{\{[\s\S]*?\}\}|\{%[\s\S]*?%\}|\{[{%][^\n]*');

/// The first placeholder or condition of [xml], a layout or a band, that Liquid cannot read. The engine names line 1 for every fault, so each
/// one is tried by itself.
String brokenTagOf(String xml, Map<String, Object?> data) {
  for (final tag in _tags.allMatches(xml)) {
    try {
      boundedTemplate(tag[0]!)(data);
    } on Object {
      // trace-exempt: the failure is the answer; the engine's own error travels with the refusal.
      return layoutExcerpt(tag[0]!);
    }
  }
  return LayoutXml.root;
}

/// [text] as the text of an element or of a quoted attribute.
String _escaped(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Renders [document] to pages of its paper (#3852).
///
/// [data] is the unescaped map the recipient block reads its name and
/// address from. The legal chrome the bands never templated — the
/// watermark and the digital signature — stays non-templated here too:
/// it is passed in, never designed.
Future<Uint8List> buildLayoutPdf({
  required LayoutDocument document,
  required Map<String, Object?> data,
  required String documentTitle,
  required String pageLabel,
  required pw.Font baseFont,
  required pw.Font boldFont,
  Map<String, Uint8List> images = const {},
  String watermark = '',
  String signatureLabel = '',
  String signature = '',
  bool numberFirstPage = false,
  List<pw.Widget> leadingBody = const [],
  List<pw.Widget> additionalBody = const [],
  // the file the pages go into, when it is more than a title and pages
  pw.Document Function()? newDocument,
  // #2360 — a page after the document's own (the Swiss QR-bill).
  pw.Page? lastPage,
}) => doc.buildLayoutPdf(
  document: document,
  // #886 — the full name, else the display name.
  recipientName: layoutRecipientOf(data).name,
  recipientAddress: layoutRecipientOf(data).address,
  documentTitle: documentTitle,
  pageLabel: pageLabel,
  baseFont: baseFont,
  boldFont: boldFont,
  images: images,
  watermark: watermark,
  signatureLabel: signatureLabel,
  signature: signature,
  numberFirstPage: numberFirstPage,
  leadingBody: leadingBody,
  additionalBody: additionalBody,
  newDocument: newDocument,
  lastPage: lastPage,
  markup: (source, images) =>
      doc.reportBlockWidgets(parseReportMarkup(source), images: images),
);

/// Whom a layout filled with [data] is addressed to, on paper and on screen.
({String name, String address}) layoutRecipientOf(Map<String, Object?> data) => (
  name: '${_nonEmpty(data['client_name']) ?? data['member'] ?? ''}',
  address: '${data['client_address'] ?? ''}',
);

/// [v], or null where it says nothing.
Object? _nonEmpty(Object? v) => v == null || '$v'.isEmpty ? null : v;

/// #2898 — every image a rendered [document] names: its `<image>`
/// elements and the `![name]` lines of its `<markup>`, which is band
/// markup and prints a band's pictures.
Set<String> layoutDocumentImageNames(LayoutDocument document) {
  final names = {...doc.layoutImageNames(document)};
  void walk(List<LayoutElement> elements) {
    for (final element in elements) {
      if (element is LayoutMarkup) {
        names.addAll(reportImageRefs(InvoiceReport(
            header: const [],
            body: parseReportMarkup(element.source),
            footer: const [])));
      } else if (element is LayoutBox) {
        walk(element.children);
      } else if (element is LayoutColumns) {
        element.columns.forEach(walk);
      }
    }
  }

  for (final zone in [
    document.header,
    document.continuation,
    document.body,
    document.footer,
  ]) {
    walk(zone.children);
  }
  return names;
}
