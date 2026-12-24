// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 — the block renderer, extracted from invoice_pdf.dart; #4160 — and from
// the app into this package, beside the model of the blocks it draws.
//
// The banded engine parses a band into [ReportBlock]s and drew them
// through a private function. The positioned engine's `<markup>`
// element embeds exactly that markup, and must draw it EXACTLY the same
// way, or a design that moves one element at a time into a layout
// would change its look on every step. One renderer, two callers.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:deskilo_document_model/report_blocks.dart';
import 'package:pdf/widgets.dart' as pw;

import 'page_flow.dart';
import 'pdf_text.dart';
import 'report_style.dart';

/// The widgets that draw [blocks], one for each, with their pictures from [images].
List<pw.Widget> reportBlockWidgets(
  List<ReportBlock> blocks, {
  Map<String, Uint8List> images = const {},

  /// #923 — the tallest an unsized image may be here.
  ///
  /// The envelope standard fixes the sender block at 25 mm, and a
  /// letterhead with a logo in it is taller than that: left alone the
  /// band overflowed and was clipped, and the logo — first in the band —
  /// was what disappeared, while the text lines under it survived. So a
  /// caller with a hard band says how tall a picture may be there.
  /// Null anywhere else: outside such a band an image keeps its size.
  double? maxImageHeight,
}) =>
    [
      for (final (i, block) in blocks.indexed)
        placedAt('${_wordFor(block)}[${i + 1}]', _reportBlockWidget(block, images, maxImageHeight: maxImageHeight)),
    ];

/// What the message of a refused design calls [block].
String _wordFor(ReportBlock block) => switch (block) {
      ReportTableRow() => 'row',
      ReportColumns() => 'columns',
      ReportImage() => 'image',
      _ => 'text',
    };

/// The widget that draws one [block].
pw.Widget _reportBlockWidget(
  ReportBlock block,
  Map<String, Uint8List> images, {
  double? maxImageHeight,
}) =>
    switch (block) {
      ReportHeading(:final text) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: PdfText(text,
              style: pw.TextStyle(
                  fontSize: reportHeadingSize,
                  fontWeight: pw.FontWeight.bold,
                  color: reportInk)),
        ),
      ReportSubheading(:final text) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6, bottom: 3),
          child: PdfText(text.toUpperCase(),
              style: pw.TextStyle(
                  fontSize: reportSubheadingSize,
                  color: reportMuted,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: reportSubheadingTracking)),
        ),
      ReportText(:final text) => PdfText(text,
          style: const pw.TextStyle(fontSize: reportBodySize, color: reportInk)),
      ReportMuted(:final text) => PdfText(text,
          style:
              const pw.TextStyle(fontSize: reportSmallSize, color: reportMuted)),
      ReportDivider() => pw.Container(
          margin: const pw.EdgeInsets.symmetric(vertical: 8),
          height: reportRuleThickness,
          color: reportAccent),
      ReportSpacer() => pw.SizedBox(height: reportSpacerSize),
      ReportTableRow(:final cells, :final bold) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: _tableRow(cells, bold: bold),
        ),
      // #482 — side-by-side columns: equal widths, top-aligned; an
      // empty first column pushes the second to the right.
      ReportColumns(:final columns) => PageColumns([
          for (final column in columns)
            reportBlockWidgets(column, images: images, maxImageHeight: maxImageHeight),
        ]),
      // #488 — a library image (the logo…); unresolved → nothing.
      ReportImage(:final name, :final size, :final align) =>
        images[name] == null
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Image(
                  pw.MemoryImage(images[name]!),
                  // #822 — `![name|size|align]`. #923 — a band with a
                  // fixed height CAPS it: the default medium is 64 pt,
                  // which alone overruns the envelope's 25 mm sender
                  // band before a single line of identity is under it.
                  height: maxImageHeight == null
                      ? size.height
                      : math.min(size.height, maxImageHeight),
                  alignment: switch (align) {
                    ReportImageAlign.left => pw.Alignment.centerLeft,
                    ReportImageAlign.center => pw.Alignment.center,
                    ReportImageAlign.right => pw.Alignment.centerRight,
                  },
                ),
              ),
    };

/// How much of a row's width the cells after the first take together at most; the rest is the first cell's.
const double _laterCellsShare = 0.7;

/// The [cells] of one row of a band: the first takes the room the others leave, the others stand at the right, as wide as
/// their words up to an equal part of [_laterCellsShare], and break their lines beyond it.
pw.Widget _tableRow(List<String> cells, {required bool bold}) {
  final style = pw.TextStyle(
      fontSize: reportBodySize,
      color: reportInk,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal);
  return pw.LayoutBuilder(
    builder: (context, constraints) {
      // a row gives such a cell all the width it asks for, so the paper's edge has to be told here
      final widest = constraints!.maxWidth * _laterCellsShare / math.max(1, cells.length - 1);
      return pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final (i, cell) in cells.indexed)
            if (i == 0)
              pw.Expanded(child: PdfText(cell, style: style))
            else
              pw.ConstrainedBox(
                constraints: pw.BoxConstraints(maxWidth: widest),
                child: pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 12),
                  child: PdfText(cell, textAlign: pw.TextAlign.right, style: style),
                ),
              ),
        ],
      );
    },
  );
}
