// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The work list of a project drawn as a PDF: the paper lies on its side, the headings stand again on every page, the totals
// follow the last row and each page has its number. The words arrive ready in [ProjectWorkSheet].
import 'dart:typed_data';

import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:deskilo_document_pdf/report_flow_page.dart';
import 'package:deskilo_document_pdf/report_style.dart';
import 'package:deskilo_document_pdf/report_watermark.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'project_work_columns.dart';
import 'project_work_sheet.dart';

const _margin = 36.0;
const _title = pw.TextStyle(fontSize: 16);
const _cell = pw.TextStyle(fontSize: reportSmallSize);
const _muted = pw.TextStyle(fontSize: reportSmallSize, color: reportMuted);

/// [style] in bold.
pw.TextStyle _bold(pw.TextStyle style) => style.copyWith(fontWeight: pw.FontWeight.bold);

/// [sheet] as a PDF on [paper], in the two [fonts]; [mark] stands across every page of a business that only tries things out.
Future<Uint8List> projectWorkPdf(
  ProjectWorkSheet sheet, {
  required PdfPageFormat paper,
  required ({pw.Font base, pw.Font bold}) fonts,
  required String pageLabel,
  String mark = '',
}) {
  final document = pw.Document(title: sheet.title)
    ..addPage(
      reportFlowPage(
        pageTheme: pw.PageTheme(
          pageFormat: paper.landscape,
          margin: const pw.EdgeInsets.all(_margin),
          theme: pw.ThemeData.withFont(base: fonts.base, bold: fonts.bold),
          buildForeground: reportWatermarkForeground(mark),
        ),
        documentTitle: sheet.title,
        pageLabel: pageLabel,
        numberFirstPage: true,
        firstHeader: (_) => [
          PdfText(sheet.business, style: _muted),
          PdfText(sheet.title, style: _bold(_title)),
          pw.SizedBox(height: reportSpacerSize),
        ],
        footer: (_) => const [],
        body: (_) => [
          _pairs(sheet.head),
          pw.SizedBox(height: reportSpacerSize),
          _rows(sheet.table),
          pw.SizedBox(height: reportSpacerSize),
          // the totals are read together: they go to the next page rather than part
          pw.Inseparable(child: _pairs(sheet.totals, figures: true)),
          for (final note in sheet.notes) PdfText(note, style: _muted),
        ],
      ),
    );
  return document.save();
}

/// Lines with a name and a value each; [figures] stand under each other at their last digit.
pw.Widget _pairs(List<(String, String)> pairs, {bool figures = false}) => pw.Table(
  columnWidths: {
    0: const pw.IntrinsicColumnWidth(),
    1: figures ? const pw.IntrinsicColumnWidth() : const pw.FlexColumnWidth(),
    if (figures) 2: const pw.FlexColumnWidth(),
  },
  children: [
    for (final (name, value) in pairs)
      pw.TableRow(
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.only(right: 12, bottom: 2),
            child: PdfText(name, style: _bold(_cell)),
          ),
          PdfText(value, style: figures ? _bold(_cell) : _cell, textAlign: figures ? pw.TextAlign.right : null),
          if (figures) pw.SizedBox(),
        ],
      ),
  ],
);

/// The rows of [table] under their headings, which every page repeats.
pw.Widget _rows(ProjectWorkTable table) {
  /// One line of the table, a heading when [heading].
  pw.TableRow line(List<String> cells, {bool heading = false}) => pw.TableRow(
    repeat: heading,
    decoration: heading ? const pw.BoxDecoration(color: PdfColors.grey200) : null,
    children: [
      for (final (i, text) in cells.indexed)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
          child: PdfText(
            text,
            style: heading ? _bold(_cell) : _cell,
            textAlign: _isFigure(table.columns[i]) ? pw.TextAlign.right : pw.TextAlign.left,
          ),
        ),
    ],
  );
  return pw.Table(
    border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: reportHairline, width: 0.5)),
    columnWidths: {for (final (i, column) in table.columns.indexed) i: pw.FlexColumnWidth(_share(column))},
    children: [line(table.headings, heading: true), for (final row in table.rows) line(row)],
  );
}

/// [column] holds time or money, which is read from the right.
bool _isFigure(ProjectWorkColumn column) => switch (column) {
  ProjectWorkColumn.minutes ||
  ProjectWorkColumn.price ||
  ProjectWorkColumn.priceWithVat ||
  ProjectWorkColumn.net ||
  ProjectWorkColumn.cost ||
  ProjectWorkColumn.costWithVat => true,
  _ => false,
};

/// How much of the width [column] takes beside the others. With all of them an amount of six digits before the comma and the
/// longest word of a heading still stand on one line in each language; the description takes as many lines as it needs.
double _share(ProjectWorkColumn column) => switch (column) {
  ProjectWorkColumn.description => 2.6,
  ProjectWorkColumn.price ||
  ProjectWorkColumn.priceWithVat ||
  ProjectWorkColumn.net ||
  ProjectWorkColumn.cost ||
  ProjectWorkColumn.costWithVat ||
  ProjectWorkColumn.person ||
  ProjectWorkColumn.milestone ||
  ProjectWorkColumn.supplier => 1.55,
  ProjectWorkColumn.minutes => 1.6,
  ProjectWorkColumn.quantity => 1.2,
  _ => 1.45,
};
