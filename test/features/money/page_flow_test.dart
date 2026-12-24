// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Content taller than a page goes on to the next one or is refused with its place in the design; no document runs on
// for ever. The PDF library alone does neither: it refuses such content, or opens pages without an end.
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/banded_letter_pdf.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_pdf/page_flow.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late pw.Font font;
  setUpAll(() async => font = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')));

  /// The pages of a layout whose body holds [inner].
  Future<Uint8List> layout(String inner, {String zones = ''}) => buildLayoutPdf(
        document: renderLayoutDocument('<report-layout margin="20mm">$zones<body>$inner</body></report-layout>', const {}),
        data: const {}, documentTitle: 't', pageLabel: 'Page', baseFont: font, boldFont: font);

  /// The pages of a letter whose body is the band [body].
  Future<Uint8List> letter(String body, {pw.Widget? code}) => BandedLetter(
        report: RenderedReport(
            header: parseReportMarkup('# Business'), body: parseReportMarkup(body), footer: parseReportMarkup('> foot')),
        pageLabel: 'Page', documentTitle: 't', baseFont: font, boldFont: font, paymentCode: code).toPdf();

  /// Where the refusal of [inner] says the fault is.
  Future<String> refusal(String inner, {String zones = ''}) async {
    try {
      await layout(inner, zones: zones);
      return 'printed';
    } on LayoutException catch (e) {
      return '${e.error.name}: ${e.detail}';
    }
  }

  int words(Uint8List pdf, String word) =>
      pdfPageLines(pdf).fold(0, (sum, page) => sum + RegExp(word).allMatches(page).length);

  final many = List.generate(80, (i) => '<text>line$i</text>').join();
  final lines = List.generate(80, (i) => 'line$i').join('\n');
  final long = 'word ' * 6000;

  for (final (name, inner) in [
    ('columns', '<columns><column>$many</column><column><text>right</text></column></columns>'),
    ('columns in a box', '<box><columns><column>$many</column><column><text>right</text></column></columns></box>'),
    ('columns of a band', '<markup>:::\n$lines\n|||\nright\n:::</markup>'),
    ('columns of a band in a box', '<box><markup>:::\n$lines\n|||\nright\n:::</markup></box>'),
    ('a table in a column, the first one empty', '<columns><column/><column><table>${List.generate(80, (i) => '<row><cell>line$i</cell></row>').join()}</table><text>right</text></column></columns>'),
  ]) {
    test('$name longer than a page go on to the next page', () async {
      final pdf = await layout('<text>before</text>$inner<text>after</text>');
      expect(_pages(pdf), inInclusiveRange(2, 3));
      expect([words(pdf, 'line'), words(pdf, 'right'), words(pdf, 'before'), words(pdf, 'after')], [80, 1, 1, 1]);
    });
  }

  test('a text longer than a page goes on, at whichever side it stands', () async {
    for (final align in ['left', 'right']) {
      expect(words(await layout('<text align="$align">$long</text>'), 'word'), 6000);
    }
  });

  test('a space, a height and a picture are at most a page tall', () async {
    for (final inner in ['<spacer size="280mm"/>', '<box><spacer size="280mm"/></box>', '<box><box h="280mm"><text>x</text></box></box>', '<box><text x="0" y="250mm">x</text></box>']) {
      final pdf = await layout('$inner<text>after</text>', zones: '<footer><text>foot</text></footer>');
      expect(_pages(pdf), lessThan(3), reason: inner);
      expect(words(pdf, 'after'), 1, reason: inner);
    }
  });

  test('what cannot be divided is refused with its place', () async {
    final row = '<row><cell>$long</cell></row>';
    expect(await refusal('<text>x</text><table><row><cell>x</cell></row>$row</table>'),
        'tooTall: body/table[2]/row[2] is taller than a page');
    expect(await refusal('<box><table>$row</table></box>'), 'tooTall: body/box[1]/table[1]/row[1] is taller than a page');
    expect(await refusal('<columns><column><text>x</text></column><column><text>$long</text></column></columns>'),
        'tooTall: body/columns[1]/column[2]/text[1] is taller than a page');
    expect(await refusal('<text>x</text>', zones: '<footer>$many</footer>'), 'tooTall: footer is taller than a page');
  });

  test('a table of 2,000 rows prints whole', () async {
    final pdf = await layout('<table>${List.generate(2000, (i) => '<row><cell>line$i</cell></row>').join()}</table>');
    expect(words(pdf, 'line'), 2000);
  });

  test('a letter of bands goes on too, and so do terms of a page beside the payment code', () async {
    final pdf = await letter(':::\n$lines\n|||\nright\n:::');
    expect([_pages(pdf), words(pdf, 'line'), words(pdf, 'right')], [2, 80, 1]);
    final terms = await letter(List.generate(80, (i) => '> line$i').join('\n'), code: pw.SizedBox(width: 60, height: 60));
    expect(words(terms, 'line'), 80);
  });

  test('a text at the right stands there in the body and in a column, as in a box', () async {
    const text = '<text align="right">right</text>';
    Future<double> left(String inner) async => textPositions(await layout(inner)).first.xMm;
    expect(await left(text), closeTo(await left('<box>$text</box>'), 0.1));
    expect(await left('<columns><column>$text</column><column/></columns>'), inInclusiveRange(90, 105));
  });

  test('a body without an end is stopped by the count of its pages', () {
    final flow = PageFlow(width: 500, height: 700);
    void draw() => pw.Document().addPage(pw.MultiPage(
        pageFormat: const PdfPageFormat(540, 740, marginAll: 20),
        theme: pw.ThemeData.withFont(base: font, bold: font),
        maxPages: endlessPages,
        header: (context) {
          flow.turn(context);
          return pw.SizedBox(height: 50);
        },
        // taller than what the header leaves, which nobody told the flow
        build: (context) => flow.fit(context, [pw.SizedBox(height: 690)]),
      ));
    expect(draw, throwsA(isA<LayoutException>()));
  });
}

/// How many pages [pdf] has.
int _pages(Uint8List pdf) => pdfPageTexts(pdf).length;
