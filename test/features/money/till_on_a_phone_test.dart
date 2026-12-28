// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till on a small screen: the total and the pay keys are in sight whatever the cashier scrolls, there is one of each,
// they stay above an open keyboard, and the total and its tax change together. From a tablet up a layout that fits keeps
// its total and its pay keys where it placed them.
import 'dart:async';

import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'till_phone_harness.dart';

final _en = AppLocalizationsEn();

/// The key of the layout for [what].
Finder _payKey(TillFunction what) => find.descendant(of: tillPart('till-layout-keys'), matching: find.widgetWithText(FilledButton, tillFunctionName(_en, what)));

/// What the total says.
String _total(WidgetTester tester) => tester.widget<Text>(tillPart('till-total')).data!;

/// The total, Take cash and Take card are each once on the page, whole inside what can be seen, and the keys can be tapped.
void _expectPaymentInSight(WidgetTester tester, String at, {bool empty = false}) {
  final sight = tillInSight(tester);
  for (final key in [if (!empty) 'till-total', 'till-pay', 'till-pay-card']) {
    final part = tillPart(key);
    expect(part, findsOneWidget, reason: '$at: $key once');
    final box = tester.getRect(part);
    expect(sight.contains(box.topLeft) && sight.contains(box.bottomRight - const Offset(1, 1)), isTrue, reason: '$at: $key at $box in $sight');
    if (key != 'till-total') {
      expect(part.hitTestable(), findsOneWidget, reason: '$at: $key can be tapped');
      expect(box.height, greaterThanOrEqualTo(48), reason: '$at: $key is high enough for a finger');
    }
  }
  expect(tillPart('till-layout-total'), findsNothing, reason: '$at: one total');
}

void main() {
  for (final size in tillPhones) {
    for (final text in const [1.0, 1.6]) {
      for (final layout in const [TillTestLayout.none, TillTestLayout.tools, TillTestLayout.basket]) {
        final at = '${size.width.toInt()}x${size.height.toInt()} text $text ${layout.name}';
        testWidgets('$at: total and payment stay in sight', (tester) async {
          for (final lines in const [0, 1, 8]) {
            await tester.pumpWidget(const SizedBox());
            await openTillOnAPhone(tester, size: size, text: text, layout: layout, lines: lines);
            // held upright at the usual text size, the layout with a basket cell is whole in sight: it keeps its own
            if (layout == TillTestLayout.basket && size.height > size.width && text == 1) {
              final sight = tillInSight(tester);
              for (final part in [tillPart('till-layout-total'), _payKey(TillFunction.payCash), _payKey(TillFunction.payCard)]) {
                expect(part.hitTestable(), findsOneWidget, reason: '$at, $lines lines: in sight in the grid');
                expect(sight.contains(tester.getRect(part).bottomRight - const Offset(1, 1)), isTrue, reason: '$at, $lines lines');
              }
              expect(tillPart('till-pay'), findsNothing, reason: '$at: one of each');
              continue;
            }
            _expectPaymentInSight(tester, '$at, $lines lines', empty: lines == 0);
            expect(tester.takeException(), isNull, reason: '$at, $lines lines');
            for (final by in const [-2000.0, 2000.0]) {
              await tester.drag(find.byType(Scrollable).first, Offset(0, by), warnIfMissed: false);
              await tillSettle(tester);
              _expectPaymentInSight(tester, '$at, $lines lines, scrolled $by', empty: lines == 0);
            }
          }
        });
      }
    }
  }

  testWidgets('an empty basket keeps its bar, and its keys rest', (tester) async {
    await openTillOnAPhone(tester, size: const Size(390, 844), layout: TillTestLayout.tools);
    expect(tester.widget<FilledButton>(tillPart('till-pay')).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(tillPart('till-pay-card')).onPressed, isNull);
    unawaited(tillSessionOf(tester).add(itemId: 'chair', name: 'Chair', unit: 'piece'));
    await tillSettle(tester);
    expect(tester.widget<FilledButton>(tillPart('till-pay')).onPressed, isNotNull);
    await tester.tap(tillPart('till-pay'));
    await tillSettle(tester);
    expect(tillPart('till-cash-exact'), findsOneWidget, reason: 'the cash is asked at once: no step before it');
  });

  testWidgets('the two pay keys stand side by side, as wide as each other', (tester) async {
    await openTillOnAPhone(tester, size: const Size(360, 640), layout: TillTestLayout.tools, lines: 1);
    final cash = tester.getRect(tillPart('till-pay')), card = tester.getRect(tillPart('till-pay-card'));
    expect(cash.top, card.top);
    expect(cash.height, card.height);
    expect(cash.width, moreOrLessEquals(card.width, epsilon: 0.5));
    expect(cash.right, lessThan(card.left));
  });

  for (final layout in const [TillTestLayout.none, TillTestLayout.tools, TillTestLayout.basket, TillTestLayout.small]) {
    for (final text in const [1.0, 1.6]) {
      testWidgets('with the keyboard open, ${layout.name} at text $text: the total and the pay keys are above it, a line and a key are reached', (tester) async {
        await openTillOnAPhone(tester, size: const Size(360, 640), text: text, layout: layout, lines: 1, scan: true);
        _expectPaymentInSight(tester, 'keyboard closed');
        await tillKeyboardOpen(tester);
        expect(tester.takeException(), isNull, reason: 'nothing overflows');
        _expectPaymentInSight(tester, 'keyboard open');
        final key = layout == TillTestLayout.none ? tillPart('till-key-item-0') : tillPart('till-layout-key-3');
        if (layout == TillTestLayout.none) {
          await tester.scrollUntilVisible(key, 40, scrollable: find.descendant(of: tillPart('till-keys'), matching: find.byType(Scrollable)).first);
        } else if (layout != TillTestLayout.basket) {
          await tester.ensureVisible(key);
        }
        await tillSettle(tester);
        if (layout != TillTestLayout.basket) expect(key.hitTestable(), findsOneWidget, reason: 'a key is reached');
        await tester.ensureVisible(tillPart('till-line-chair'));
        await tillSettle(tester);
        expect(tillPart('till-line-chair').hitTestable(), findsOneWidget, reason: 'the line is reached');
        // to both ends of the keys, then straight to the payment
        for (final by in const [-3000.0, 3000.0, -3000.0]) {
          await tester.drag(find.byType(Scrollable).first, Offset(0, by), warnIfMissed: false);
          await tillSettle(tester);
        }
        await tester.tap(tillPart('till-pay'));
        await tillSettle(tester);
        expect(tillPart('till-cash-exact'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('held wide with the keyboard open, the total and the pay keys take what is left', (tester) async {
    for (final layout in const [TillTestLayout.none, TillTestLayout.tools]) {
      await tester.pumpWidget(const SizedBox());
      await openTillOnAPhone(tester, size: const Size(844, 390), layout: layout, lines: 1, scan: true);
      await tillKeyboardOpen(tester);
      _expectPaymentInSight(tester, layout.name);
      expect(tester.takeException(), isNull);
      await tillKeyboardOpen(tester, open: false);
    }
  });

  for (final layout in const [TillTestLayout.none, TillTestLayout.tools, TillTestLayout.basket]) {
    testWidgets('a sale made is said in the bar with the next customer in sight, and the till starts anew: ${layout.name}', (tester) async {
      for (final size in tillPhones) {
        for (final text in const [1.0, 1.6]) {
          final at = '$size text $text';
          await tester.pumpWidget(const SizedBox());
          await openTillOnAPhone(tester, size: size, text: text, layout: layout, lines: 1);
          if (tillPart('till-pay').evaluate().isEmpty) continue; // the layout keeps its own payment
          await tester.tap(tillPart('till-pay'));
          await tillSettle(tester);
          await tester.ensureVisible(tillPart('till-cash-exact'));
          await tillSettle(tester);
          await tester.tap(tillPart('till-cash-exact'));
          await tillSettle(tester);
          expect(tillSessionOf(tester).state.value.sold, isNotNull, reason: at);
          expect(tester.takeException(), isNull, reason: at);
          final next = tillPart('till-next');
          expect(next.hitTestable(), findsOneWidget, reason: at);
          expect(tillInSight(tester).contains(tester.getRect(next).bottomRight - const Offset(1, 1)), isTrue, reason: at);
          await tester.tap(next);
          await tillSettle(tester);
          _expectPaymentInSight(tester, at, empty: true);
        }
      }
    });
  }

  testWidgets('the place of the payment does not change when the keyboard opens or a line is added', (tester) async {
    for (final layout in TillTestLayout.values) {
      await tester.pumpWidget(const SizedBox());
      await openTillOnAPhone(tester, size: const Size(390, 844), layout: layout, scan: true);
      final before = tillPart('till-pay').evaluate().length;
      await tillKeyboardOpen(tester);
      expect(tillPart('till-pay').evaluate().length, before, reason: '${layout.name}: the keyboard');
      unawaited(tillSessionOf(tester).add(itemId: 'chair', name: 'Chair', unit: 'piece'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(tillPart('till-pay').evaluate().length, before, reason: '${layout.name}: a line');
      }
      await tillKeyboardOpen(tester, open: false);
      expect(tillPart('till-pay').evaluate().length, before, reason: '${layout.name}: the keyboard closed');
    }
  });

  testWidgets('adding, changing and taking out a line changes the total and its tax together, and the bar keeps its height', (tester) async {
    final till = await openTillOnAPhone(tester, size: const Size(360, 640), layout: TillTestLayout.tools, lines: 1);
    final session = tillSessionOf(tester);
    final top = tester.getRect(tillPart('till-pay')).top;
    final bar = tester.getSize(tillPart('till-pay-bar'));
    expect(_total(tester), contains('123.45'));
    expect(find.textContaining('20.58'), findsOneWidget);
    for (final (act, total, tax) in [
      (() => session.setQuantity(0, '3'), '370.35', '61.73'),
      (() => session.add(itemId: 'item-0', name: 'Item', unit: 'piece'), '380.35', '63.39'),
      (() => session.remove(0), '10.00', '1.67'),
    ]) {
      final asked = till.holds = Completer<void>();
      unawaited(act());
      await tillSettle(tester);
      expect(tillPart('till-total'), findsNothing, reason: 'the old total is gone while the price is asked');
      expect(find.textContaining('tax €'), findsNothing, reason: 'and its tax with it');
      expect(tester.getSize(tillPart('till-pay-bar')), bar, reason: 'the bar keeps its height');
      asked.complete();
      till.holds = null;
      await tillSettle(tester);
      expect(_total(tester), contains(total));
      expect(find.textContaining(tax), findsOneWidget);
      expect(tester.getRect(tillPart('till-pay')).top, top);
    }
  });

  testWidgets('a price that is refused is said in the bar with the way to ask again, and the pay keys stay', (tester) async {
    final till = await openTillOnAPhone(tester, size: const Size(360, 640), text: 1.6, layout: TillTestLayout.tools, lines: 1);
    till.fails = StateError('no answer');
    unawaited(tillSessionOf(tester).add(itemId: 'item-0', name: 'Item', unit: 'piece'));
    await tillSettle(tester);
    expect(tester.takeException(), isNull);
    expect(tillPart('till-problem'), findsOneWidget);
    expect(tillPart('till-pay').hitTestable(), findsOneWidget);
    await tester.ensureVisible(tillPart('till-reprice'));
    await tester.tap(tillPart('till-reprice'));
    await tillSettle(tester);
    expect(tillPart('till-problem'), findsNothing);
    expect(_total(tester), contains('133.45'));
  });

  for (final size in const [Size(768, 1024), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} a layout that fits keeps its total and pay keys among its keys', (tester) async {
      for (final layout in const [TillTestLayout.tools, TillTestLayout.basket, TillTestLayout.small]) {
        for (final text in const [1.0, 1.6]) {
          await tester.pumpWidget(const SizedBox());
          await openTillOnAPhone(tester, size: size, layout: layout, text: text, lines: 8);
          expect(tester.takeException(), isNull, reason: '${layout.name} at text $text');
          if (text > 1) continue;
          expect(tillPart('till-layout-total').hitTestable(), findsOneWidget, reason: layout.name);
          expect(tillPart('till-pay'), findsNothing, reason: '${layout.name}: one Take cash');
        }
      }
    });
  }
}
