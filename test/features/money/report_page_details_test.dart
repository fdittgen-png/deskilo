// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a printed page owes to every design: a long cell stays on the paper.
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/banded_letter_pdf.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late pw.Font font;
  setUpAll(() async => font = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')));

  /// The pages of a letter whose body is the band [body].
  Future<Uint8List> letter(String body) => BandedLetter(
        report: RenderedReport(
            header: parseReportMarkup('# Business'), body: parseReportMarkup(body), footer: parseReportMarkup('> foot')),
        pageLabel: 'Page', documentTitle: 't', baseFont: font, boldFont: font).toPdf();

  group('a row of a band', () {
    final words = List.generate(45, (i) => 'word$i').join(' ');

    test('breaks a long cell and keeps it on the paper', () async {
      for (final row in ['Label | $words', 'Label | $words | $words']) {
        final placed = textPositions(await letter(row));
        final cells = row.split('|').length - 1;
        expect(placed.length, greaterThanOrEqualTo(45 * cells + 1), reason: 'every word is printed');
        final right = placed.map((run) => run.xMm).reduce((a, b) => a > b ? a : b);
        expect(right, lessThan(210 - 17), reason: 'the last word starts before the right margin');
      }
    });

    test('that is taller than a page is refused, not cut', () async {
      await expectLater(
          letter('Label | ${List.filled(6000, 'word').join(' ')}'),
          throwsA(isA<LayoutException>().having((e) => e.error, 'error', LayoutError.tooTall)));
    });
  });
}
