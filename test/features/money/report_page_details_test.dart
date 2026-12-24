// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a printed page owes to every design: a long cell stays on the paper, a document without content still has a page,
// the pages are numbered as the kind asks for, and a roll carries the mark and the signature the other papers carry.
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/banded_letter_pdf.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_layout/pdf_geometry.dart';
import 'package:deskilo/features/money/domain/report_till_layouts.dart';
import 'package:deskilo/features/money/presentation/document_pictures.dart';
import 'package:deskilo/features/money/presentation/letter_doc_pdf.dart';
import 'package:deskilo/features/money/presentation/printed_design.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late pw.Font font;
  setUpAll(() async => font = pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')));

  /// The pages of a letter whose body is the band [body].
  Future<Uint8List> letter(String body) => BandedLetter(
        report: RenderedReport(
            header: parseReportMarkup('# Business'), body: parseReportMarkup(body), footer: parseReportMarkup('> foot')),
        pageLabel: 'Page', documentTitle: 't', baseFont: font, boldFont: font).toPdf();

  /// The pages of a layout on [page] whose body holds [inner], with the mark and the signature every page is due.
  Future<Uint8List> layout(String inner, {String page = 'A4', String mark = '', String signature = ''}) => buildLayoutPdf(
        document: renderLayoutDocument(
            '<report-layout page="$page" margin="5mm"><header><text>Business</text></header>'
            '<body>$inner</body><footer><text>foot</text></footer></report-layout>', const {}),
        data: const {}, documentTitle: 't', pageLabel: 'Page', baseFont: font, boldFont: font,
        watermark: mark, signatureLabel: 'Signature', signature: signature);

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

  test('a document without content is one page, with its letterhead and its footer', () async {
    for (final pdf in [await letter(''), await layout('')]) {
      final pages = pdfPageLines(pdf);
      expect(pages, hasLength(1));
      expect(pages.single, allOf(contains('Business'), contains('foot')));
    }
  });

  test('a roll says that it is no real document at the top and at the end, and prints the signature', () async {
    final page = pdfPageLines(await layout('<text>Coffee</text>', page: 'Roll80', mark: 'DEVELOPMENT', signature: 'abc123')).single;
    expect(RegExp('DEVELOPMENT').allMatches(page), hasLength(2));
    expect(page.indexOf('DEVELOPMENT'), lessThan(page.indexOf('Business')));
    expect(page.lastIndexOf('DEVELOPMENT'), greaterThan(page.indexOf('foot')));
    expect(page, allOf(contains('Signature'), contains('abc123')));
    final plain = pdfPageLines(await layout('<text>Coffee</text>', page: 'Roll80')).single;
    expect(plain, isNot(contains('Signature')));
  });

  testWidgets('a layout numbers its first page for the kinds that ask for it, and for no other', (tester) async {
    late WidgetRef captured;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentWorkspaceProvider.overrideWith((ref) async => null)],
      child: MaterialApp(home: Consumer(builder: (context, ref, _) {
        captured = ref;
        return const SizedBox();
      })),
    ));
    for (final (kind, numbered) in [('general_ledger', true), ('agreement', false)]) {
      final made = await tester.runAsync(() => letterPdfOf(DocumentPictures(captured), (
            report: const RenderedReport(header: [], body: [], footer: []),
            title: kind,
            layoutXml: const LayoutDesign('<report-layout><body><text>x</text></body></report-layout>', own: false,
                onBands: BandDesign(ReportBands.empty, own: false, shipped: ReportBands.empty)),
            data: const {},
            images: const {},
          ), kind: kind, pageLabel: 'Page'));
      expect(pdfPageLines(made!.bytes).single.contains('Page 1/1'), numbered, reason: kind);
    }
  });

  test('whatever a shipped design loops over is a list when the document has none', () {
    final l10n = AppLocalizationsEn();
    final designs = [
      for (final kind in reportKinds(reminderLevels: 2)) ...[
        defaultBandsForDoc(kind.id, l10n).toJson().values.join('\n'),
        resolveLayoutXmlFor(
                template: const InvoicePdfTemplate(), kindId: kind.id, letterStandard: true, l10n: l10n) ?? '',
        if (isTillReportKind(kind.id))
          for (final paper in kind.papers) defaultTillLayoutXml(kind.id, paper: paper),
      ],
    ];
    final loops = {
      for (final design in designs)
        for (final loop in RegExp(r'\{%-?\s*for\s+\w+\s+in\s+(\w+)\s*-?%\}').allMatches(design)) loop.group(1)!,
    };
    expect(loops, containsAll(['lines', 'status_members']), reason: 'the loops are found');
    final defaults = InvoicePdfTemplate.placeholderDefaults;
    // a name that only one report supplies is no field of the registry: absent it is nothing, and a loop over it is empty
    expect([for (final name in loops) if (defaults.containsKey(name) && defaults[name] is! List) name], isEmpty);
    for (final kind in reportKinds(reminderLevels: 2)) {
      expect(renderReportBands(bands: defaultBandsForDoc(kind.id, l10n), data: const {}), isNotNull, reason: kind.id);
    }
  });
}
