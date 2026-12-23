// Probe (evidence, not for master): the screen twin of a layout against its PDF.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart' show resolveLayoutXmlFor;
import 'package:deskilo/features/money/presentation/widgets/report_layout_preview.dart';
import 'package:deskilo/features/money/presentation/widgets/report_page_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_geometry.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;
import '../../helpers/screens/report_designer.dart' show openEditor;

const double _mm = 72 / 25.4;
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');
void report(String id, String what, Object? measured) => debugPrint('PROBE $id | $what | $measured');
pw.Font _ttf(String path) => pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));

Future<Uint8List> _pdf(String xml, Map<String, Object?> data, {Map<String, Uint8List> images = const {}}) => buildLayoutPdf(
  document: renderLayoutDocument(xml, data), data: data, documentTitle: 't', pageLabel: 'Page', images: images,
  baseFont: _ttf('assets/fonts/Roboto-Regular.ttf'), boldFont: _ttf('assets/fonts/Roboto-Bold.ttf'));

Future<void> _screen(WidgetTester tester, String xml, Map<String, Object?> data, {Map<String, Uint8List> images = const {}}) async {
  tester.view.physicalSize = const Size(ReportPage.width, ReportPage.height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
    child: LayoutPageView(document: renderLayoutDocument(xml, data), data: data, images: images)))));
  await tester.pump();
}

/// Where a word that is on the page once sits in the PDF, in mm from the top (its baseline).
double _paper(Uint8List pdf, String word) {
  final runs = [for (final page in pdfPageTexts(pdf)) ...page];
  final at = textPositions(pdf);
  return at[runs.indexWhere((r) => r == word)].yMm;
}

void main() {
  final data = <String, Object?>{'workspace': 'Letterhead', 'workspace_address': 'Senderline', 'number': 'N1', 'member': 'Shortname',
    'client_name': 'Fullname', 'client_address': 'Street\nTown', 'iban': 'IBANTEXT', 'total': '10', 'lines': const <Object?>[]};
  final shipped = defaultLetterLayoutXml('invoice', const LetterStrings());

  testWidgets('T1 the shipped letter on screen and on paper', (tester) async {
    await _screen(tester, shipped, data);
    final head = tester.getTopLeft(find.text('Letterhead').first).dy / _mm;
    final foot = tester.getTopLeft(find.text('IBAN IBANTEXT')).dy / _mm;
    late Uint8List pdf;
    await tester.runAsync(() async => pdf = await _pdf(shipped, data));
    report('T1', 'letterhead: top on screen / baseline on paper, mm', '${head.toStringAsFixed(1)} / ${_paper(pdf, 'Letterhead').toStringAsFixed(1)}');
    report('T1', 'bank line in the footer: top on screen / baseline on paper, mm', '${foot.toStringAsFixed(1)} / ${_paper(pdf, 'IBANTEXT').toStringAsFixed(1)}');
    report('T2', '"Page 1" on screen / on paper', '${find.text('Page 1').evaluate().length} / ${pdfPageLines(pdf).join(' ').contains('Page')}');
    report('T3', 'recipient on screen: display name / full name', '${find.text('Shortname').evaluate().length} / ${find.text('Fullname').evaluate().length}');
    report('T3', 'recipient on paper: display name / full name', '${pdfPageLines(pdf).join(' ').contains('Shortname')} / ${pdfPageLines(pdf).join(' ').contains('Fullname')}');
  });

  testWidgets('T4 a picture that must fill its box', (tester) async {
    const xml = '<report-layout><body><image name="logo" w="40mm" h="12mm" fit="fill"/></body></report-layout>';
    await _screen(tester, xml, const {}, images: {'logo': _png});
    await tester.runAsync(() => precacheImage(MemoryImage(_png), tester.element(find.byType(Image))));
    await tester.pumpAndSettle();
    final size = tester.getSize(find.byType(Image));
    report('T4', 'a 1 x 1 picture, w 40 h 12 mm, fit fill: size on screen in mm (on paper 40 x 12)', '${(size.width / _mm).toStringAsFixed(1)} x ${(size.height / _mm).toStringAsFixed(1)}');
  });

  testWidgets('T5 an address too long for the window', (tester) async {
    final long = {...data, 'client_address': List.generate(14, (i) => 'Addressline$i').join('\n')};
    await _screen(tester, shipped, long);
    late Uint8List pdf;
    await tester.runAsync(() async => pdf = await _pdf(shipped, long));
    final screen = tester.getTopLeft(find.byKey(const ValueKey('layout-preview-recipient-field'))).dy / _mm;
    report('T5', 'recipient: top on screen / baseline on paper, mm', '${screen.toStringAsFixed(1)} / ${_paper(pdf, 'Fullname').toStringAsFixed(1)}');
    report('T5', 'overflow reported while drawing it', tester.takeException().toString().split('\n').first);
  });

  testWidgets('T6 the business logo in the layout preview', (tester) async {
    final money = await seededMoney();
    money.reportImages['our-logo-jpg'] = _png;
    money.pdfTemplate = InvoicePdfTemplate(layouts: {'invoice': shipped});
    await pumpInvoices(tester, money: money);
    await openEditor(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('report-layout-preview')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-layout-preview')));
    await tester.pumpAndSettle();
    report('T6', 'pages shown / pictures on them (the PDF resolves the role "logo" to our-logo-jpg)',
        '${find.byType(LayoutPageView).evaluate().length} / ${find.descendant(of: find.byType(LayoutPageView), matching: find.byType(Image)).evaluate().length}');
  });

  test('T7 the default layout of a letter: the app against the CLI', () {
    for (final kind in ['quote', 'statement', 'agreement', 'r1']) {
      final app = resolveLayoutXmlFor(template: InvoicePdfTemplate.empty, kindId: kind, letterStandard: true)!;
      final cli = defaultLetterLayoutXml(kind, const LetterStrings());
      report('T7', kind, 'the app prints its body as <markup>: ${app.contains('<markup>')}, with <table>: ${app.split('<body')[1].split('</body>')[0].contains('<table>')}; '
          '`tool/report.dart default $kind` writes <markup>: ${cli.contains('<markup>')}, <table>: ${cli.split('<body')[1].split('</body>')[0].contains('<table>')}');
    }
  });
}
