// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a line of a quote, an order or an invoice has beyond its row: one button opens it, says what is set there, and a
// part that is still missing opens it by itself.
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/document_composer.dart';
import 'package:deskilo/features/money/presentation/standalone/line_asks.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/four_line_quote.dart';

const _mug = InvoiceGoodsItem(id: 'mug', name: 'Mug', unit: 'piece');

const _line = StandaloneLine(description: 'Consulting', quantity: '2', unitCode: 'day', unitLabel: 'day', unitPrice: '450.00');

/// Shows the editor of [form] alone.
Future<void> _pump(WidgetTester tester, StandaloneLineForm form) => tester.pumpWidget(
  ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => StandaloneLineEditor(
              index: 0,
              form: form,
              rates: const [],
              goods: const [_mug],
              onChanged: () => setState(() {}),
              onRemove: null,
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  final en = AppLocalizationsEn();
  final gross = lineAt(0, 'gross');
  final goods = lineAt(0, 'goods');
  Badge mark(WidgetTester tester) => tester.widget<Badge>(lineAt(0, 'more-mark'));

  testWidgets('one button opens and closes the rest of a line, and says what is set there', (tester) async {
    final form = StandaloneLineForm(from: _line);
    addTearDown(form.dispose);
    await _pump(tester, form);
    expect(gross, findsNothing);
    expect(mark(tester).isLabelVisible, isFalse);
    expect(find.byTooltip(en.lineMore), findsOneWidget);

    await tester.tap(lineAt(0, 'more'));
    await settleLines(tester);
    expect(find.byTooltip(en.lineLess), findsOneWidget);
    await tester.tap(gross);
    await settleLines(tester);
    await tester.tap(lineAt(0, 'more'));
    await settleLines(tester);
    expect(gross, findsNothing);
    expect(mark(tester).isLabelVisible, isTrue);
    expect(find.byTooltip(en.lineMoreSet(en.standaloneInvoiceLineGross)), findsOneWidget);
  });

  testWidgets('a price for many units says so, as a person writes the number; a price for one says nothing', (tester) async {
    for (final (stored, said) in [('1.000000', null), ('1000.000000', en.lineBaseQuantity(1000, '1,000'))]) {
      final form = StandaloneLineForm(
        from: StandaloneLine(description: 'Screws', quantity: '250', unitCode: 'piece', unitLabel: 'pc', unitPrice: '4.10', baseQuantity: stored),
      );
      addTearDown(form.dispose);
      await _pump(tester, form);
      expect(find.byTooltip(said == null ? en.lineMore : en.lineMoreSet(said)), findsOneWidget, reason: stored);
    }
  });

  testWidgets('a new line offers what it may sell without being opened; a written one keeps it inside', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    await _pump(tester, form);
    expect(goods, findsOneWidget);
    expect(gross, findsNothing);
    await tester.enterText(lineAt(0, 'description'), 'Consulting');
    await settleLines(tester);
    expect(goods, findsNothing);
  });

  testWidgets('a part inside that is missing opens the line, again after somebody closed it', (tester) async {
    final draft = CommercialDocumentDraft()..replaceLines(const [_line]);
    addTearDown(draft.dispose);
    final form = draft.lines.single;
    await _pump(tester, form);
    expect(goods, findsNothing);
    await tester.tap(lineAt(0, 'more'));
    await settleLines(tester);
    await tester.tap(lineAt(0, 'more'));
    await settleLines(tester);
    expect(goods, findsNothing);

    draft.takeMissing(const ['line_1_item'], const []);
    // the page shows itself anew after a save
    tester.widget<StandaloneLineEditor>(find.byType(StandaloneLineEditor)).onChanged();
    await settleLines(tester);
    expect(find.descendant(of: goods, matching: find.text(en.lineAskItem)), findsOneWidget);

    // closed by hand, the way to the missing part opens it
    form.more.value = false;
    await settleLines(tester);
    expect(goods, findsNothing);
    draft.leadToMissingOnceBuilt();
    tester.binding.scheduleFrame();
    await settleLines(tester);
    expect(goods, findsOneWidget);
  });

  testWidgets('an opened line stays open when it moves', (tester) async {
    await openFourLineQuote(tester, const Size(1440, 1400));
    // the day a line is wanted by stands in its opened part only, as long as no line has one
    Finder day(int i) => find.byKey(ValueKey('quote-line-$i-wanted-by-field'));
    expect(day(0), findsNothing);
    await tester.tap(lineAt(0, 'more'));
    await settleLines(tester);
    expect(day(0), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quote-line-0-down')));
    await settleLines(tester);
    expect(day(0), findsNothing);
    expect(day(1), findsOneWidget);
    expect(find.descendant(of: lineAt(1, 'description'), matching: find.text('Consulting 1')), findsOneWidget);
  });

  testWidgets('a day typed in an opened line stays under the cursor when it becomes a column', (tester) async {
    await openFourLineQuote(tester, const Size(1800, 1400));
    await tester.tap(lineAt(0, 'more'));
    await settleLines(tester);
    final day = find.byKey(const ValueKey('quote-line-0-wanted-by-field'));
    EditableText text() => tester.widget<EditableText>(find.descendant(of: day, matching: find.byType(EditableText)));
    await tester.showKeyboard(find.descendant(of: day, matching: find.byType(EditableText)));
    await tester.enterText(day, '6/20/2026');
    await settleLines(tester);
    expect(find.byKey(const ValueKey('quote-line-3-wanted-by-field')), findsOneWidget, reason: 'every line shows its day now');
    expect((text().controller.text, text().focusNode.hasFocus), ('6/20/2026', true));
    await tester.enterText(day, '6/2');
    await settleLines(tester);
    expect(day, findsOneWidget, reason: 'a day half deleted keeps its field');
  });
}
