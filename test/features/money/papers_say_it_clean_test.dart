// SPDX-License-Identifier: AGPL-3.0-or-later
//
// No paper prints the marks of its own design: no empty brackets, no heading
// mark, and no character its font draws as a crossed box. Asked of every kind
// of paper a business prints, in every language, with full and with scarce data.
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart' show TtfParser;

/// Every text [blocks] print, in order.
List<String> _texts(List<ReportBlock> blocks) => [
  for (final block in blocks)
    ...switch (block) {
      ReportHeading(:final text) || ReportSubheading(:final text) || ReportText(:final text) || ReportMuted(:final text) => [text],
      ReportTableRow(:final cells) => cells,
      ReportColumns(:final columns) => columns.expand(_texts),
      ReportDivider() || ReportSpacer() || ReportImage() => const <String>[],
    },
];

/// What a paper of a business knows at the least: who writes, to whom, and when.
const _scarce = <String, Object?>{
  'workspace': 'Atelier du Port', 'workspace_address': '3 quai du Port', 'issued': '4 janv. 2027',
  'client_name': 'Claire Morel', 'client_address': '12 rue des Lilas', 'lines': <Object?>[], 'rows': <Object?>[],
};

void main() {
  final fonts = [
    for (final weight in ['Regular', 'Bold'])
      TtfParser(File('assets/fonts/Roboto-$weight.ttf').readAsBytesSync().buffer.asByteData()),
  ];

  for (final language in AppLocalizations.supportedLocales.map((l) => l.languageCode).toSet()) {
    test('no paper in $language prints an empty bracket, a heading mark or a crossed box', () {
      final words = lookupAppLocalizations(Locale(language));
      for (final kind in reportKinds(reminderLevels: 2)) {
        for (final (name, data) in [('full', sampleReportData(words)), ('scarce', _scarce)]) {
          final report = renderReportBands(bands: defaultBandsForDoc(kind.id, words), data: data);
          expect(report, isNotNull, reason: '${kind.id}, $name');
          final said = [report!.header, report.body, report.footer, report.continuation].expand(_texts).toList();
          for (final text in said) {
            expect(text, isNot(anyOf(contains('()'), contains('###'), startsWith('#'), contains('{{'))), reason: '${kind.id}, $name');
            expect(text, isNot(matches(RegExp(r'\b20\d\d-\d\d\b(?!-)'))), reason: 'a month in words: ${kind.id}, $name');
          }
          expect(
            reportGlyphGaps(report, (rune) => fonts.every((font) => font.charToGlyphIndexMap.containsKey(rune))).map(String.fromCharCode),
            isEmpty,
            reason: '${kind.id}, $name',
          );
        }
      }
    });
  }

  test('a heading of the third order in an own design is a heading, not its marks', () {
    final report = renderReportBands(bands: const ReportBands(body: '### Adhérents'), data: const {});
    expect(report!.body.single, isA<ReportSubheading>().having((b) => b.text, 'text', 'Adhérents'));
  });
}
