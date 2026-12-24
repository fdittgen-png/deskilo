// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A name typed decomposed ("Zoe" + U+0308, "c" + U+0327) prints
// composed in both engines, with the fonts the documents already embed. A
// character those fonts cannot draw (a Hebrew letter) is never dropped
// silently: the render traces its code point, never the words around it, and
// the quick preview names it.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/trace/trace_hooks.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/money/domain/invoice_pdf.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/pinned_pdf.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/presentation/report_sample_data.dart';
import 'package:deskilo/features/money/presentation/widgets/report_preview_glyph_gaps.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_text.dart';

pw.Font _ttf(String path) =>
    pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));

const _decomposed = 'Zoe\u0308 Franc\u0327ois';
const _composed = 'Zoë François';

/// Renders [name] in every band of a banded letter, with the shipped fonts.
Future<Uint8List> _banded(String name) => buildBandedLetterPdf(
  report: renderReportBands(
    bands: ReportBands(
      header: '# Statement\n$name',
      body: 'Dear $name',
      footer: '> $name',
    ),
    data: const {},
  )!,
  pageLabel: 'Page',
  documentTitle: 'Statement',
  baseFont: _ttf('assets/fonts/Roboto-Regular.ttf'),
  boldFont: _ttf('assets/fonts/Roboto-Bold.ttf'),
);

/// Renders [name] as the recipient of the default positioned usage letter.
Future<Uint8List> _positioned(String name) {
  final data = {...sampleReportData(englishL10n), 'client_name': name};
  final xml = defaultLetterLayoutXml('usage', const LetterStrings());
  return buildLayoutPdf(
    document: renderLayoutDocument(xml, data),
    data: data,
    documentTitle: 'Usage',
    pageLabel: 'Page',
    baseFont: _ttf('assets/fonts/Roboto-Regular.ttf'),
    boldFont: _ttf('assets/fonts/Roboto-Bold.ttf'),
  );
}

void main() {
  tearDown(() => PdfGlyphGaps.onGap = null);

  test(
    'text is composed to NFC; text with nothing to compose is unchanged',
    () {
      expect(pdfText(_decomposed), _composed);
      expect(pdfText('c\u0327'), 'ç');
      const plain = 'Gaspard MOREAU, 12 rue des Exemples';
      expect(identical(pdfText(plain), plain), isTrue);
    },
  );

  for (final (engine, render) in [
    ('banded', _banded),
    ('positioned', _positioned),
  ]) {
    test('the $engine engine prints a decomposed name composed', () async {
      final text = pdfPageLines(await render(_decomposed)).join(' ');
      expect(text, contains('Zoë'));
      expect(text, contains('François'));
      expect(
        text,
        isNot(contains('Zoe ')),
        reason: 'the diaeresis used to be dropped',
      );
    });
  }

  test('a character no font draws is traced once by its code point, without '
      'the words around it', () async {
    final logger = TraceLogger();
    installPdfGlyphGapTrace(logger);
    await _banded('Zoë \u05D0vi');
    final gaps = logger.entries.where((e) => e.area == 'documents').toList();
    expect(gaps, hasLength(1), reason: 'once per document and code point');
    expect(gaps.single.level, TraceLevel.warn);
    expect(gaps.single.message, contains('U+05D0'));
    expect(gaps.single.message, isNot(contains('Zo')));
    expect(gaps.single.message, isNot(contains('vi')));

    final second = TraceLogger();
    installPdfGlyphGapTrace(second);
    await _banded(_decomposed);
    expect(
      second.entries.where((e) => e.area == 'documents'),
      isEmpty,
      reason: 'composed, every character has its glyph',
    );
  });

  test('tracing changes nothing in the printed document', () async {
    final at = DateTime.utc(2026, 12, 20);
    final quiet = pinnedPdf(await _positioned('Zoë \u05D0vi'), at);
    expect(
      pinnedPdf(await _positioned('Zoë \u05D0vi'), at),
      quiet,
      reason: 'the render is reproducible',
    );
    installPdfGlyphGapTrace(TraceLogger());
    expect(
      pinnedPdf(await _positioned('Zoë \u05D0vi'), at),
      quiet,
      reason: 'the same bytes, traced or not',
    );
  });

  group('the quick preview', () {
    Future<void> pump(WidgetTester tester, String name) async {
      final report = RenderedReport(
        header: [ReportText(name)],
        body: const [],
        footer: const [],
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: PreviewGlyphGapNotice(reports: [report])),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    testWidgets('names a character the PDF cannot draw', (tester) async {
      await pump(tester, 'Zoë \u05D0vi');
      expect(
        find.byKey(const ValueKey('report-preview-glyph-gaps')),
        findsOneWidget,
      );
      expect(find.textContaining('\u05D0 (U+05D0)'), findsOneWidget);
    });

    testWidgets('says nothing when composing is enough', (tester) async {
      await pump(tester, _decomposed);
      expect(
        find.byKey(const ValueKey('report-preview-glyph-gaps')),
        findsNothing,
      );
    });
  });
}
