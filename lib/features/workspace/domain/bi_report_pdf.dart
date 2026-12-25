// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Business analytics report as a PDF: the dashboard on paper. It
// renders the same [BiDashboardContent] the screen renders — the figure,
// how it moved, the evolution with its projection (dashed, its range
// shaded, labelled an estimate), how now compares with the past, and what
// it is made of — so the report and the screen cannot disagree. A gap in
// the data is a gap in the line; a running period is marked.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:deskilo_document_model/report_blocks.dart';
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:deskilo_document_pdf/report_block_widgets.dart';
import 'package:deskilo_document_pdf/report_flow_page.dart';
import 'package:deskilo_document_pdf/report_style.dart';
import 'package:deskilo_document_pdf/report_watermark.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'bi_analysis.dart';
import 'bi_report_content.dart';
import 'bi_report_definition.dart';
import 'bi_report_print.dart';

/// The report: a header, what of the page is [notInIt], one section per analysis, a closing note.
Future<Uint8List> buildBiReportPdf({
  required String title,
  required String workspaceName,
  required String subtitle,
  required String producedOn,
  required String estimateNote,
  String? notInIt,
  required List<BiDashboardContent> sections,
  required pw.Font baseFont,
  required pw.Font boldFont,
  RenderedReport? report,
  Map<String, Uint8List> images = const {},
  String pageLabel = 'Page',
  String watermark = '',
}) async {
  final document = pw.Document(title: title);
  final content = report ?? RenderedReport(
    header: [ReportHeading(title), ReportText(workspaceName),
      ReportMuted('$subtitle · $producedOn')],
    body: const [], footer: const []);
  document.addPage(reportFlowPage(
    pageTheme: pw.PageTheme(pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: baseFont, bold: boldFont),
        margin: const pw.EdgeInsets.fromLTRB(48, 44, 48, 44),
        buildForeground: reportWatermarkForeground(watermark)),
    documentTitle: title, pageLabel: pageLabel,
    firstHeader: (context) => reportBlockWidgets(content.header, images: images),
    continuation: content.continuation.isEmpty ? null :
        (context) => reportBlockWidgets(content.continuation, images: images),
    footer: (context) => reportBlockWidgets(content.footer, images: images),
    body: (context) => [
      ...reportBlockWidgets(content.body, images: images),
      ...biReportBodyWidgets(sections, estimateNote, notInIt: notInIt),
    ],
  ));
  return document.save();
}

/// Authoritative dashboard figures and charts remain present even when
/// the owner personalizes the report's surrounding text and images. What of the page is [notInIt] is said before them.
List<pw.Widget> biReportBodyWidgets(List<BiDashboardContent> sections, String estimateNote, {String? notInIt}) => [
  if (notInIt != null) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 8), child: PdfText(notInIt)),
  for (final section in sections) ..._section(section),
  pw.SizedBox(height: 8),
  PdfText(estimateNote, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
];

const _accent = PdfColors.deepOrange800;
const _projection = PdfColors.teal700;

List<pw.Widget> _section(BiDashboardContent c) => [
  pw.Container(
    padding: const pw.EdgeInsets.only(bottom: 4),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey400)),
    ),
    child: PdfText([c.title, ?c.scope].join(' · '), style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
  ),
  pw.SizedBox(height: 6),
  PdfText(c.period, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
  PdfText(c.figure, style: pw.TextStyle(fontSize: 26, fontWeight: pw.FontWeight.bold)),
  if (c.basis.isNotEmpty) PdfText(c.basis, style: const pw.TextStyle(fontSize: 9)),
  pw.SizedBox(height: 4),
  if (c.chips.isEmpty)
    PdfText(c.noComparisonLabel, style: const pw.TextStyle(fontSize: 9))
  else
    pw.Wrap(
      spacing: 10,
      children: [
        for (final chip in c.chips)
          PdfText(
            chip.label,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
      ],
    ),
  if (c.narrative != null) PdfText(c.narrative!, style: const pw.TextStyle(fontSize: 10)),
  if (c.provisionalNote != null)
    PdfText(
      c.provisionalNote!,
      style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
    ),
  if (c.runRate != null) PdfText(c.runRate!, style: const pw.TextStyle(fontSize: 10)),
  pw.SizedBox(height: 8),
  PdfText(c.evolutionTitle, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
  pw.SizedBox(height: 4),
  _evolution(c),
  pw.SizedBox(height: 3),
  PdfText(c.projectionBasis, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
  if (c.projectionNext != null)
    PdfText(c.projectionNext!, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
  pw.SizedBox(height: 8),
  PdfText(c.compareTitle, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
  pw.SizedBox(height: 4),
  ..._bars(c),
  for (final comp in c.compositions) ..._composition(comp),
  for (final note in c.notes)
    pw.Padding(
      padding: const pw.EdgeInsets.only(top: 3),
      child: PdfText(note, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
    ),
  pw.SizedBox(height: 18),
];

pw.Widget _evolution(BiDashboardContent c) {
  final points = c.series.points;
  final fc = c.forecast?.points ?? const <BiForecastPoint>[];
  final values = <double>[
    for (final p in points)
      if (p.value != null) p.value!.toDouble(),
    for (final f in fc) ...[f.low, f.high],
  ];
  if (values.isEmpty) {
    return PdfText(c.noDataLabel, style: const pw.TextStyle(fontSize: 9));
  }
  final lo = math.min(0.0, values.reduce(math.min));
  var hi = values.reduce(math.max);
  if (hi <= lo) hi = lo + 1;
  final count = points.length + fc.length;
  const height = 120.0;
  final labels = [
    for (final p in points) c.shortLabel(p.period),
    for (final f in fc) c.shortLabel(f.period),
  ];
  final every = math.max(1, (count / 8).ceil());
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 52,
            height: height,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                PdfText(c.format(hi), style: const pw.TextStyle(fontSize: 7)),
                PdfText(c.format(lo), style: const pw.TextStyle(fontSize: 7)),
              ],
            ),
          ),
          pw.SizedBox(width: 4),
          pw.Expanded(
            child: pw.CustomPaint(
              size: const PdfPoint(double.infinity, height),
              painter: (canvas, size) {
                double x(int i) => size.x * i / math.max(1, count - 1);
                double y(double v) => size.y * (v - lo) / (hi - lo);
                canvas
                  ..setStrokeColor(PdfColors.grey300)
                  ..setLineWidth(0.5);
                for (var t = 0; t <= 2; t++) {
                  final gy = size.y * t / 2;
                  canvas
                    ..moveTo(0, gy)
                    ..lineTo(size.x, gy)
                    ..strokePath();
                }
                final current = points.length - 1;
                if (fc.isNotEmpty) {
                  canvas.setFillColor(PdfColors.teal100);
                  final anchor = points[current].value;
                  final start = anchor == null ? fc.first.value : anchor.toDouble();
                  canvas.moveTo(x(current), y(start));
                  for (var k = 0; k < fc.length; k++) {
                    canvas.lineTo(x(current + 1 + k), y(fc[k].high));
                  }
                  for (var k = fc.length - 1; k >= 0; k--) {
                    canvas.lineTo(x(current + 1 + k), y(fc[k].low));
                  }
                  canvas
                    ..closePath()
                    ..fillPath()
                    ..setStrokeColor(_projection)
                    ..setLineWidth(1.6)
                    ..setLineDashPattern([4, 3])
                    ..moveTo(x(current), y(start));
                  for (var k = 0; k < fc.length; k++) {
                    canvas.lineTo(x(current + 1 + k), y(fc[k].value));
                  }
                  canvas
                    ..strokePath()
                    ..setLineDashPattern();
                }
                canvas
                  ..setStrokeColor(_accent)
                  ..setLineWidth(1.8);
                var open = false;
                for (var i = 0; i < points.length; i++) {
                  final v = points[i].value;
                  if (v == null) {
                    if (open) canvas.strokePath();
                    open = false;
                    continue;
                  }
                  if (!open) {
                    canvas.moveTo(x(i), y(v.toDouble()));
                    open = true;
                  } else {
                    canvas.lineTo(x(i), y(v.toDouble()));
                  }
                }
                if (open) canvas.strokePath();
                for (var i = 0; i < points.length; i++) {
                  final v = points[i].value;
                  if (v == null) continue;
                  canvas
                    ..setFillColor(points[i].partial ? PdfColors.white : _accent)
                    ..setStrokeColor(_accent)
                    ..setLineWidth(1.2)
                    ..drawEllipse(x(i), y(v.toDouble()), 2.4, 2.4)
                    ..fillAndStrokePath();
                }
              },
            ),
          ),
        ],
      ),
      pw.Padding(
        padding: const pw.EdgeInsets.only(left: 56, top: 2),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < labels.length; i++)
              if (i % every == 0 || i == points.length - 1)
                PdfText(labels[i], style: const pw.TextStyle(fontSize: 7)),
          ],
        ),
      ),
    ],
  );
}

List<pw.Widget> _bars(BiDashboardContent c) {
  final top = c.bars
      .map((b) => b.bar.value?.abs().toDouble() ?? 0)
      .fold<double>(0, math.max);
  return [
    for (final b in c.bars)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            PdfText(
              '${c.kindLabel(b.bar.kind)} · ${c.periodLabel(b.bar.period)} — '
              '${b.bar.value == null ? c.noDataLabel : c.format(b.bar.value!)}'
              '${b.bar.partial ? ' · ${c.partialLabel}' : ''}'
              '${b.change == null ? '' : '  (${b.change})'}',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.SizedBox(height: 2),
            pw.Stack(
              children: [
                pw.Container(height: 7, color: PdfColors.grey200),
                pw.LayoutBuilder(
                  builder: (context, constraints) => pw.Container(
                    height: 7,
                    width:
                        (constraints?.maxWidth ?? 0) *
                        (b.bar.value == null || top == 0
                            ? 0
                            : (b.bar.value!.abs() / top).clamp(0.0, 1.0)),
                    color: b.bar.kind == BiBarKind.current ? _accent : PdfColors.blueGrey400,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
  ];
}

List<pw.Widget> _composition(BiCompositionContent comp) {
  final widgets = <pw.Widget>[
    pw.SizedBox(height: 6),
    PdfText(comp.title, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
    pw.SizedBox(height: 4),
  ];
  if (comp.none != null) {
    return [...widgets, PdfText(comp.none!, style: const pw.TextStyle(fontSize: 9))];
  }
  const palette = [
    PdfColors.deepOrange700,
    PdfColors.teal600,
    PdfColors.indigo400,
    PdfColors.amber700,
    PdfColors.pink400,
    PdfColors.lightGreen700,
    PdfColors.blueGrey400,
  ];
  PdfColor colorOf(int i) =>
      comp.shares[i].isOther ? PdfColors.grey500 : palette[i % palette.length];
  return [
    ...widgets,
    PdfText(
      '${comp.centreValue} ${comp.centreLabel}',
      style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
    ),
    pw.SizedBox(height: 3),
    // The whole as one bar: each part's width is its share.
    pw.Row(
      children: [
        for (var i = 0; i < comp.shares.length; i++)
          pw.Expanded(
            flex: math.max(1, (comp.shares[i].share * 1000).round()),
            child: pw.Container(height: 10, color: colorOf(i)),
          ),
      ],
    ),
    pw.SizedBox(height: 4),
    for (var i = 0; i < comp.shares.length; i++)
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(
          children: [
            pw.Container(width: 8, height: 8, color: colorOf(i)),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: PdfText(comp.shares[i].label, style: const pw.TextStyle(fontSize: 9)),
            ),
            PdfText(
              comp.formatShare!(comp.shares[i].share),
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(width: 8),
            PdfText(
              comp.formatValue!(comp.shares[i].value),
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ],
        ),
      ),
  ];
}

/// The page margin of each named margin, in points (a layout size).
const biPrintMargins = {'narrow': 28.0, 'normal': 48.0, 'wide': 72.0};

/// The sheet of [style]: its paper, turned for landscape.
PdfPageFormat biPrintFormat(BiPrintStyle style) {
  final paper = style.paper == 'Letter' ? PdfPageFormat.letter : PdfPageFormat.a4;
  return style.landscape ? paper.landscape : paper.portrait;
}

/// The PDF of [doc]. [letterhead] is the workspace's own header and footer
/// of the analytics report (its body is not used: the figures are the
/// document's).
Future<Uint8List> buildBiPrintPdf(
  BiPrintDocument doc, {
  required ({pw.Font base, pw.Font bold}) fonts,
  required String pageLabel,
  RenderedReport? letterhead,
  Map<String, Uint8List> images = const {},
  String watermark = '',
}) async {
  final margin = biPrintMargins[doc.style.margin] ?? biPrintMargins['normal']!;
  final document = pw.Document(title: doc.title);
  final header = doc.style.header;
  final footer = doc.style.footer;
  const small = _printSmall, heading = _printHeading;
  document.addPage(
    reportFlowPage(
      pageTheme: pw.PageTheme(
        pageFormat: biPrintFormat(doc.style),
        margin: pw.EdgeInsets.all(margin),
        theme: pw.ThemeData.withFont(base: fonts.base, bold: fonts.bold),
        buildForeground: reportWatermarkForeground(watermark),
      ),
      documentTitle: doc.title,
      pageLabel: pageLabel,
      numberFirstPage: true,
      firstHeader: (context) => [
        ...reportBlockWidgets(letterhead?.header ?? const [], images: images),
        if (header.isNotEmpty) small(header),
        heading(doc.title, 16),
        pw.SizedBox(height: 6),
      ],
      continuation: (context) => [
        if (header.isNotEmpty) small(header),
        heading(doc.title, 10),
        pw.Divider(color: reportHairline),
      ],
      footer: (context) => [
        if (footer.isNotEmpty) small(footer),
        small(doc.sourceLine),
        ...reportBlockWidgets(letterhead?.footer ?? const [], images: images),
      ],
      body: (context) => biPrintBodyWidgets(doc),
    ),
  );
  return document.save();
}

/// The figures of [doc] as they print under any header: its provenance and
/// its sections. [title] also heads them, for a positioned layout whose
/// own header does not name the report.
List<pw.Widget> biPrintBodyWidgets(BiPrintDocument doc, {bool title = false}) => [
  if (title) ...[_printHeading(doc.title, 16), pw.SizedBox(height: 6)],
  ..._printProvenance(doc, _printSmall),
  for (final section in doc.sections) ..._printSection(section, _printHeading, _printSmall),
];

pw.Widget _printSmall(String text) =>
    PdfText(text, style: const pw.TextStyle(fontSize: reportSmallSize, color: reportMuted));

pw.Widget _printHeading(String text, double size) =>
    PdfText(text, style: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold));

List<pw.Widget> _printProvenance(BiPrintDocument doc, pw.Widget Function(String) small) => [
  pw.Table(
    columnWidths: const {0: pw.IntrinsicColumnWidth(), 1: pw.FlexColumnWidth()},
    children: [
      for (final line in doc.provenance)
        pw.TableRow(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.only(right: 8, bottom: 2),
              child: PdfText(line.label, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            ),
            PdfText(line.value, style: const pw.TextStyle(fontSize: 9)),
          ],
        ),
    ],
  ),
  pw.SizedBox(height: 4),
  PdfText(doc.qualification, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
  if (doc.management != null) PdfText(doc.management!, style: const pw.TextStyle(fontSize: 9)),
  for (final line in doc.sources) small(line),
  pw.SizedBox(height: 10),
];

List<pw.Widget> _printSection(
  BiPrintSection section,
  pw.Widget Function(String, double) heading,
  pw.Widget Function(String) small,
) => [
  if (section.newSheet) pw.NewPage(),
  heading(section.title, 13),
  pw.SizedBox(height: 4),
  for (final block in section.blocks) ...switch (block) {
    BiPrintFigure() => [
      PdfText(block.title, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
      PdfText(block.value, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
      if (block.note.isNotEmpty) small(block.note),
      pw.SizedBox(height: 8),
    ],
    BiPrintTable() => [
      PdfText(block.title, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 2),
      pw.TableHelper.fromTextArray( // cells as PdfText, styled and aligned as the helper's own Text
        headers: [for (final h in block.headings) PdfText(h, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))],
        data: block.rows,
        cellBuilder: (column, cell, _) => PdfText('$cell',
            style: const pw.TextStyle(fontSize: 9),
            textAlign: column == 1 || column == 2 ? pw.TextAlign.right : pw.TextAlign.left),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellAlignments: const {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
        border: pw.TableBorder.all(color: reportHairline, width: 0.5),
      ),
      pw.SizedBox(height: 8),
    ],
    BiPrintText() => [
      PdfText(block.text, style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 8),
    ],
  },
];
