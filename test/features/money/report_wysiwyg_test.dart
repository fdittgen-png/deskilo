// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Report WYSIWYG editor + image library (#488): the `![name]` markup,
// the lossless visual↔markup round-trip, the visual rows editing the
// same bands, and images flowing into preview and PDF.
import 'dart:convert' show base64Decode;

import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/presentation/widgets/report_page_style.dart';
import 'package:deskilo/features/money/presentation/widgets/report_preview.dart';
import 'package:deskilo/features/money/presentation/widgets/report_visual_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/navigation.dart' show tapInvoicingTool;
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;

/// A valid 1×1 PNG — enough for the renderers to draw.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQ'
    'DwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

/// Takes the shipped design; its button stands under the whole page, however long the page is.
Future<void> _reset(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('invoice-template-reset')));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('invoice-template-reset')));
  await tester.pump();
}

void main() {
  group('![name] markup (#488)', () {
    test('parses to a ReportImage block', () {
      final blocks = parseReportMarkup('![logo]\nHello');
      expect(blocks.first, isA<ReportImage>());
      expect((blocks.first as ReportImage).name, 'logo');
    });

    test('reportImageRefs walks bands AND columns', () {
      final report = InvoiceReport(
        header: parseReportMarkup(':::\n![logo]\n|||\nX\n:::'),
        body: parseReportMarkup('![stamp]'),
        footer: const [],
      );
      expect(reportImageRefs(report), {'logo', 'stamp'});
    });
  });

  group('visual line model (#488)', () {
    test('round-trips every markup kind losslessly', () {
      const source = '# Title\n'
          '## Section\n'
          'Plain text\n'
          '> small print\n'
          'a | b | c\n'
          '= Total | 10\n'
          '---\n'
          '\n'
          '![logo]\n'
          ':::\n'
          '|||\n'
          '{% if voided %}void{% endif %}';
      final lines =
          source.split('\n').map(ReportVisualLine.parse).toList();
      expect(lines.map((l) => l.serialize()).join('\n'), source);
      expect(lines[0].kind, ReportLineKind.title);
      expect(lines[4].kind, ReportLineKind.row);
      expect(lines[7].kind, ReportLineKind.spacer);
      expect(lines[8].kind, ReportLineKind.image);
      expect(lines[9].kind, ReportLineKind.columnsFence);
      expect(lines[11].kind, ReportLineKind.logic);
    });
  });

  testWidgets('the quick-preview renderer draws a resolved image and '
      'skips an unresolved one (#488)', (tester) async {
    final report = InvoiceReport(
      header: parseReportMarkup('![logo]\n![missing]'),
      body: const [],
      footer: const [],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ReportBlocksView(report: report, images: {'logo': _png}),
      ),
    ));
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('the editor switches to VISUAL mode: typed rows edit the '
      'same band and survive the switch back (#488)', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());

    await tapInvoicingTool(tester, 'invoice-template-button');
    await _reset(tester);
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-mode')));
    await tester.tap(find.text('Visual'));
    await tester.pumpAndSettle();

    // #498 — the band renders STYLED; line 0 is the title, the name of the
    // business. Tap it → in-place editor.
    await tester.ensureVisible(
        find.byKey(const ValueKey('visual-header-line-0')));
    await tester.tap(find.byKey(const ValueKey('visual-header-line-0')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('visual-header-field-0')),
      'MY COMPANY',
    );
    await tester
        .tap(find.byKey(const ValueKey('visual-header-done-0')));
    await tester.pumpAndSettle();
    // Back to markup: the visual edit is IN the controller.
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-mode')));
    await tester.tap(find.text('Markup'));
    await tester.pumpAndSettle();
    final headerText = tester
        .widget<TextField>(find.descendant(of: find.byKey(const ValueKey('invoice-template-header')), matching: find.byType(TextField), matchRoot: true))
        .controller!
        .text;
    expect(headerText, contains('# MY COMPANY'));
  });

  testWidgets('the design surface is WYSIWYG (#498): the facture layout '
      'renders side-by-side columns and a token palette inserts a field '
      'at the cursor', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());

    await tapInvoicingTool(tester, 'invoice-template-button');
    await _reset(tester);
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-mode')));
    await tester.tap(find.text('Visual'));
    await tester.pumpAndSettle();

    // No raw-markup row list: the band paints STYLED elements —
    // tapping the title line opens the in-place editor with a palette.
    await tester.ensureVisible(
        find.byKey(const ValueKey('visual-header-line-0')));
    await tester.tap(find.byKey(const ValueKey('visual-header-line-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('visual-header-palette')),
        findsOneWidget);

    // Tap a data-field chip → the token lands in the line at the cursor.
    await tester
        .tap(find.byKey(const ValueKey('visual-header-token-member')));
    await tester.pumpAndSettle();
    final text = tester
        .widget<TextField>(find.descendant(of: find.byKey(const ValueKey('visual-header-field-0')), matching: find.byType(TextField), matchRoot: true))
        .controller!
        .text;
    expect(text, contains('{{ member }}'));
  });

  testWidgets('Insert image uploads to the library and drops ![name] '
      'into the header band (#488)', (tester) async {
    final money = await seededMoney();
    money.reportImages['logo.png'] = _png;
    await pumpInvoices(tester, money: money);

    await tapInvoicingTool(tester, 'invoice-template-button');
    // the list of fields above the button grows with every field
    await tester.ensureVisible(find.byKey(const ValueKey('invoice-template-image')));
    await tester.pump();
    await tester
        .tap(find.byKey(const ValueKey('invoice-template-image')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-image-logo.png')),
        findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('report-image-logo.png')));
    await tester.pumpAndSettle();
    // #822 — the image landed in the designer's header band; Markup
    // shows the line it wrote.
    await tester.ensureVisible(find.text('Markup'));
    await tester.pump();
    await tester.tap(find.text('Markup'));
    await tester.pumpAndSettle();

    final headerText = tester
        .widget<TextField>(find.descendant(of: find.byKey(const ValueKey('invoice-template-header')), matching: find.byType(TextField), matchRoot: true))
        .controller!
        .text;
    expect(headerText, contains('![logo.png]'));
  });

  testWidgets(
      'PAGE-TRUE design surface (#548): the bands are edited on white '
      'A4 paper with PRINT typography — the PDF renderer\'s exact '
      'sizes, colors, font and right-aligned amount cells',
      (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await tapInvoicingTool(tester, 'invoice-template-button');
    await _reset(tester);
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-mode')));
    await tester.tap(find.text('Visual'));
    await tester.pumpAndSettle();

    // The paper: an A4-wide white page (595.28pt) at the document's own
    // margins — not a theme-colored card.
    final page = tester.widgetList<Container>(find.byType(Container)).where(
        (c) =>
            c.constraints?.minHeight == ReportPage.height &&
            (c.decoration as BoxDecoration?)?.color == ReportPage.paper);
    expect(page, hasLength(1));
    expect(page.single.padding, ReportPage.margins);

    // A title line prints at 20pt bold ink in the embedded Roboto —
    // the styled span sits under Text.rich's default wrapper.
    final wrapper = tester
        .widgetList<RichText>(find.descendant(
            of: find.byKey(const ValueKey('visual-header-line-0')),
            matching: find.byType(RichText)))
        .first
        .text as TextSpan;
    final title = (wrapper.children!.single as TextSpan).style!;
    expect(title.fontSize, 20);
    expect(title.color, ReportPage.ink);
    expect(title.fontFamily, ReportPage.fontFamily);
  });

  testWidgets(
      'Design ↔ Preview (#548): the toggle merges the CURRENT bands '
      'with data through the real engine on the same page — tokens '
      'out, values in — and back', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await tapInvoicingTool(tester, 'invoice-template-button');
    await _reset(tester);
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-mode')));
    await tester.tap(find.text('Visual'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
        find.byKey(const ValueKey('report-designer-mode')));
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('report-designer-mode')),
        matching: find.text('Preview')));
    await tester.pumpAndSettle();

    // Merged: real values render, the field tokens are gone.
    expect(find.byKey(const ValueKey('report-designer-preview')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('report-designer-preview')),
            matching: find.textContaining('{{', findRichText: true)),
        findsNothing);
    expect(find.byKey(const ValueKey('visual-header-line-0')),
        findsNothing);

    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('report-designer-mode')),
        matching: find.text('Design')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('visual-header-line-0')),
        findsOneWidget);

    // The zoom control offers fixed scales beside fit-width.
    await tester
        .tap(find.byKey(const ValueKey('report-designer-zoom')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('100%'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('visual-header-line-0')),
        findsOneWidget);
  });
}
