// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On a laptop, with the menu of the business open beside the page, a line of a quote, an order or an invoice is one row:
// its number, its fields, its total and its controls. Positions are measured in the app's own font; with SHEET=1 each page
// is written to build/sheets/line_one_row/ for a person to look at.
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/presentation/standalone/line_pricing.dart' show LinePriceProblem;
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

import '../../ux/experience_guards.dart' show loadRealFonts, writeSheet;
import 'support/four_line_invoice.dart';
import 'support/four_line_quote.dart';
import 'support/order_editor.dart';

/// A window of a small laptop, and the one a desk has.
const _laptop = Size(1280, 800);
const _desk = Size(1440, 900);

/// A business that agreed ten percent off the list price of 500.00 with its customer.
class _TenPercentLess implements LinePriceReader {
  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async => ConfiguredLinePrice(
    unitPrice: '450.00',
    price: LinePrice(LinePriceSource.negotiatedDiscount, listUnitPrice: '500.00', discountPercent: '10', agreedFrom: DateTime(2026, 11)),
  );
}

/// The document [kind] with four lines in the shell, in a window of [size].
Future<void> _open(WidgetTester tester, String kind, Size size, {String locale = 'en', double scale = 1}) => switch (kind) {
  'quote' => openFourLineQuote(tester, size, locale: locale, scale: scale, shell: true),
  'order' => openOrderEditor(
    tester,
    size: size,
    locale: locale,
    scale: scale,
    shell: true,
    book: TestProjectBook([projectOf('c-1', id: 'p-1', title: 'Shop fitting')]),
    saved: OrderDraftInput(
      subjectId: 'c-1',
      orderedOn: DateTime(2026, 11, 21),
      lines: [for (var i = 1; i <= 4; i++) _line(i, description: 'Consulting $i')],
      header: const CustomerOrderHeader().withKind(OrderType.project, projectId: 'p-1'),
    ),
  ),
  _ => openFourLineInvoice(tester, size, locale: locale, scale: scale, shell: true),
};

/// The prefix of the keys of the document [kind].
String _prefix(String kind) => kind == 'invoice' ? 'standalone' : kind;

/// The controls line [i] of the document [kind] shows, in the order a person reads them.
List<Finder> _parts(String kind, int i, {bool taxed = true}) => [
  if (kind != 'invoice') find.byKey(ValueKey('${_prefix(kind)}-line-$i-no')),
  for (final part in ['description', 'quantity', 'unit', 'price', if (taxed) 'rate']) lineAt(i, part),
  lineAt(i, 'total'),
  if (kind != 'invoice')
    for (final way in const ['up', 'down']) find.byKey(ValueKey('${_prefix(kind)}-line-$i-$way')),
  lineAt(i, 'more'),
];

/// Line [i] is one row: its fields begin at one height, and each part stands behind the one before it, beside it.
void _expectOneRow(WidgetTester tester, String kind, int i, {bool taxed = true}) {
  final parts = _parts(kind, i, taxed: taxed);
  final fields = [for (final field in parts.take(parts.length - (kind == 'invoice' ? 2 : 4))) tester.getRect(field).top];
  expect(fields, everyElement(closeTo(fields.first, 0.5)), reason: 'the fields of line $i begin at one height');
  final rects = [for (final part in parts) tester.getRect(part)];
  final row = rects.first;
  for (var p = 1; p < rects.length; p++) {
    expect(rects[p].left, greaterThanOrEqualTo(rects[p - 1].right), reason: 'part $p of line $i stands behind the one before it');
    expect(rects[p].center.dy, inInclusiveRange(row.top, row.bottom), reason: 'part $p of line $i stands in its row');
  }
}

/// Writes the page on screen as a picture of [name], when pictures are asked for.
Future<void> _picture(WidgetTester tester, String name) => writeSheet(tester, sheet: 'line_one_row', name: name, whole: true);

/// Where the part of the page that scrolls ends: what lies below it is behind the actions, or out of the window.
double _foot(WidgetTester tester) => tester
    .getRect(find.ancestor(of: find.byKey(const ValueKey('standalone-line-0')), matching: find.byType(Scrollable)).first)
    .bottom;

/// A line of two days at [unitPrice], numbered [no].
StandaloneLine _line(int no, {String unitPrice = '450.00', String? rateId, bool gross = false, String description = 'Consulting'}) => StandaloneLine(
  description: description,
  quantity: '2',
  unitCode: 'day',
  unitLabel: 'day',
  unitPrice: unitPrice,
  vatRateId: rateId,
  grossPrice: gross,
  lineNo: '${no}0',
);

void main() {
  // words are measured in the app's font: every letter of the test font is a square
  setUpAll(loadRealFonts);

  for (final kind in const ['quote', 'order', 'invoice']) {
    for (final size in const [_laptop, _desk]) {
      for (final locale in const ['en', 'de', 'fr']) {
        testWidgets('the four lines of the $kind are one row each above the foot at ${size.width.toInt()}, in $locale', (tester) async {
          await _open(tester, kind, size, locale: locale);
          await _picture(tester, '$kind-${size.width.toInt()}-$locale');
          expect(find.byKey(const ValueKey('desk-navigation')), findsOneWidget);
          for (var i = 0; i < 4; i++) {
            _expectOneRow(tester, kind, i);
            expect(tester.getRect(find.byKey(ValueKey('standalone-line-$i'))).bottom, lessThanOrEqualTo(_foot(tester)), reason: 'line $i is in view');
            // 24 letters of the app's font, and the inset of the field
            expect(tester.getSize(lineAt(i, 'description')).width, greaterThanOrEqualTo(192), reason: 'the text of line $i keeps its room');
          }
          expect(tester.takeException(), isNull);
        });
      }
      testWidgets('text at 1.3 keeps every line of the $kind inside the page at ${size.width.toInt()}', (tester) async {
        await _open(tester, kind, size, locale: 'de', scale: 1.3);
        await _picture(tester, '$kind-${size.width.toInt()}-de-large');
        for (var i = 0; i < 4; i++) {
          final line = tester.getRect(find.byKey(ValueKey('standalone-line-$i')));
          expect(line.left, greaterThan(272), reason: 'beside the menu');
          expect(line.right, lessThanOrEqualTo(size.width));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the panel of the lines stands under them on a laptop, and beside them where each keeps its row', (tester) async {
    await _open(tester, 'quote', _laptop);
    final net = find.byKey(const ValueKey('quote-net-so-far'));
    expect(tester.getRect(net).top, greaterThan(tester.getRect(find.byKey(const ValueKey('quote-add-line'))).bottom));
    tester.view.physicalSize = const Size(1920, 1080);
    await settleLines(tester);
    await _picture(tester, 'quote-1920-en');
    _expectOneRow(tester, 'quote', 0);
    expect(tester.getRect(net).left, greaterThan(tester.getRect(lineAt(0, 'more')).right));
    // what was typed stays when the panel moves
    await tester.enterText(lineAt(0, 'description'), 'Survey of the roof');
    tester.view.physicalSize = _laptop;
    await settleLines(tester);
    expect(find.text('Survey of the roof'), findsOneWidget);
    _expectOneRow(tester, 'quote', 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a numbered line does not say its position too', (tester) async {
    await _open(tester, 'quote', _laptop);
    expect(find.descendant(of: find.byKey(const ValueKey('standalone-line-0')), matching: find.text('1')), findsNothing);
  });

  testWidgets('a line without a number says its position', (tester) async {
    await _open(tester, 'invoice', _laptop);
    expect(find.descendant(of: find.byKey(const ValueKey('standalone-line-0')), matching: find.text('1')), findsOneWidget);
  });

  testWidgets('the removal of a line is in its opened part on a laptop, and takes the line away', (tester) async {
    await _open(tester, 'quote', _laptop);
    expect(lineAt(1, 'remove'), findsNothing);
    await tester.tap(lineAt(1, 'more'));
    await settleLines(tester);
    await tester.ensureVisible(lineAt(1, 'remove'));
    await tester.tap(lineAt(1, 'remove'));
    await settleLines(tester);
    expect(find.text('Consulting 2'), findsNothing);
    expect(find.byKey(const ValueKey('standalone-line-3')), findsNothing);
    for (var i = 0; i < 3; i++) {
      _expectOneRow(tester, 'quote', i);
    }
  });

  testWidgets('Tab goes through a line in the order it is read', (tester) async {
    await _open(tester, 'quote', _laptop);
    await tester.showKeyboard(find.byKey(const ValueKey('quote-line-1-no')));
    final reached = <double>[];
    for (var i = 0; i < 9; i++) {
      final at = FocusManager.instance.primaryFocus!.rect;
      expect(at.center.dy, closeTo(tester.getRect(lineAt(1, 'more')).center.dy, 4), reason: 'stop $i is in the row');
      reached.add(at.left);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(reached, orderedEquals([...reached]..sort()));
    expect(reached.toSet(), hasLength(9));
  });

  testWidgets('a line moves by its arrows, and its number goes on leading the row', (tester) async {
    await _open(tester, 'quote', _laptop);
    await tester.tap(find.byKey(const ValueKey('quote-line-0-down')));
    await settleLines(tester);
    expect(find.descendant(of: lineAt(1, 'description'), matching: find.text('Consulting 1')), findsOneWidget);
    _expectOneRow(tester, 'quote', 1);
  });

  testWidgets('a business that charges no VAT has no column for it, and one row', (tester) async {
    await openFourLineQuote(tester, _laptop, shell: true, untaxed: true);
    await _picture(tester, 'quote-1280-en-untaxed');
    for (var i = 0; i < 4; i++) {
      _expectOneRow(tester, 'quote', i, taxed: false);
    }
    // the room of the column that is gone lets the removal back into the row
    expect(lineAt(0, 'remove'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a price with VAT, a reduced rate, a rate with a reason, an agreed discount and large amounts keep the row', (tester) async {
    for (final locale in const ['en', 'fr']) {
      await openFourLineQuote(
        tester,
        _laptop,
        shell: true,
        locale: locale,
        linePrices: _TenPercentLess(),
        lines: [
          _line(1, gross: true),
          _line(2, rateId: 'r-55', unitPrice: '12450.00'),
          _line(3, rateId: 'r-0'),
          _line(4, description: 'A long description of the work that is done in the house of the customer')
              .withService('s-1')
              // no price typed by hand: it takes the agreed one
              .withPrice(LinePrice.none),
        ],
      );
      await _picture(tester, 'quote-1280-$locale-kinds');
      for (var i = 0; i < 4; i++) {
        _expectOneRow(tester, 'quote', i);
      }
      expect(tester.widget<Badge>(lineAt(3, 'more-mark')).isLabelVisible, isTrue, reason: 'the discount is marked');
      await tester.tap(lineAt(3, 'more'));
      await settleLines(tester);
      await _picture(tester, 'quote-1280-$locale-agreed');
      _expectOneRow(tester, 'quote', 3);
      expect(find.byKey(const ValueKey('quote-line-3-price-source')), findsOneWidget, reason: 'where the price comes from is said under the row');
      // an amount of five digits stands on one line of text
      expect(tester.getSize(lineAt(1, 'total')).height, tester.getSize(lineAt(0, 'total')).height);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a line with a note keeps its row, the note under it, and one with a word of its own is marked', (tester) async {
    await openFourLineQuote(
      tester,
      _laptop,
      shell: true,
      lines: [
        _line(1).withService('s-1'),
        _line(2).withPolicies(const SalesPolicies({'delivery_charges': false})),
        _line(3),
        _line(4),
      ],
    );
    final noted = tester.widget<StandaloneLineEditor>(find.byType(StandaloneLineEditor).first);
    noted.form.priceProblem = LinePriceProblem.unread;
    noted.onChanged();
    await settleLines(tester);
    await _picture(tester, 'quote-1280-en-note');
    for (var i = 0; i < 4; i++) {
      _expectOneRow(tester, 'quote', i);
    }
    final note = tester.getRect(lineAt(0, 'price-problem'));
    expect(note.top, greaterThanOrEqualTo(tester.getRect(lineAt(0, 'description')).bottom));
    expect(note.right, lessThanOrEqualTo(tester.getRect(lineAt(0, 'more')).right));
    expect(note.bottom, lessThanOrEqualTo(tester.getRect(lineAt(1, 'description')).top));
    expect(tester.widget<Badge>(lineAt(1, 'more-mark')).isLabelVisible, isTrue);
    expect(tester.widget<IconButton>(lineAt(1, 'more')).tooltip, contains('Delivery charges'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a day of its own stands under the text on a laptop and in the row on a desk, the controls in the row on both', (tester) async {
    await openFourLineQuote(tester, _laptop, shell: true, dated: true);
    await _picture(tester, 'quote-1280-en-dated');
    final day = find.byKey(const ValueKey('quote-line-0-wanted-by-field'));
    _expectOneRow(tester, 'quote', 0);
    final text = tester.getRect(lineAt(0, 'description'));
    expect(tester.getRect(day).top, greaterThanOrEqualTo(text.bottom));
    expect(tester.getRect(day).left, closeTo(text.left, 0.5));
    expect(tester.getRect(day).right, closeTo(text.right, 0.5));
    tester.view.physicalSize = _desk;
    await settleLines(tester);
    await _picture(tester, 'quote-1440-en-dated');
    _expectOneRow(tester, 'quote', 0);
    expect(tester.getRect(day).top, closeTo(tester.getRect(lineAt(0, 'price')).top, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tablet and a phone keep the line they had', (tester) async {
    await _open(tester, 'quote', const Size(768, 1024));
    await _picture(tester, 'quote-768-en');
    final number = find.byKey(const ValueKey('quote-line-0-no'));
    expect(tester.getRect(number).top, greaterThan(tester.getRect(lineAt(0, 'price')).bottom), reason: 'the controls stand under the row');
    expect(find.descendant(of: find.byKey(const ValueKey('standalone-line-0')), matching: find.text('1')), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await settleLines(tester);
    await _picture(tester, 'quote-390-en');
    expect(tester.getRect(number).bottom, lessThanOrEqualTo(tester.getRect(lineAt(0, 'description')).top), reason: 'a card, its number in the head');
    expect(tester.takeException(), isNull);
  });
}
