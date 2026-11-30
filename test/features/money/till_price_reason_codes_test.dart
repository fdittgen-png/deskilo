// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4537 -- a changed price at the till names a reason of the business beside its words: the line sends both and keeps
// them through a new quantity, and drops the code back at the item's price; on the Demo till (the server's rules) a code
// alone is a reason, one of another use is refused; the price dialog offers the reasons of a changed price as chips,
// a picked one's name filling the words, and hands its code on; the cash reasons on Master data name the new uses.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/cash_reason.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_drawer/cash_reasons_screen.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_price_dialogs.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/presentation/till_text.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<TillSession> _basket() async {
  var n = 0;
  final s = TillSession(
    port: DemoTill(
      country: 'FR',
      currency: 'EUR',
      vatPercent: 20,
    ),
    workspaceId: 'ws',
    requestIds: () => 'req-${++n}',
  );
  await s.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l');
  return s;
}

const _line = TillLine(itemId: 'i', name: 'Oat milk', quantity: '1', unit: 'l');

void main() {
  test('the line sends its coded reason beside its words, through a new quantity, and not at the item\'s price', () {
    final priced = _line.withPricing(
      price: '1.8',
      reason: 'Goodwill',
      reasonCode: 'goodwill',
    );
    expect(priced.toJson(), {
      'item_id': 'i',
      'quantity': '1',
      'unit_price': '1.8',
      'price_reason': 'Goodwill',
      'price_reason_code': 'goodwill',
    });
    expect(priced.withQuantity('2').toJson()['price_reason_code'], 'goodwill');
    expect(
      priced.withPricing().toJson().containsKey('price_reason_code'),
      isFalse,
    );
  });

  test('the reasons of a changed price are the built-in goodwill, damaged and other, in order', () {
    expect(
      [
        for (final r in cashReasonsFor(
          kBuiltinCashReasons,
          CashReasonProcess.priceOverride,
        ))
          r.code,
      ],
      ['other', 'goodwill', 'damaged'],
    );
    expect(
      [
        for (final r in cashReasonsFor(
          kBuiltinCashReasons,
          CashReasonProcess.stockCountDifference,
        ))
          r.code,
      ],
      ['counting_error', 'other'],
    );
  });

  test('on the Demo till a code alone is a reason, and one of another use is refused in words', () async {
    final s = await _basket();
    expect(await s.setPricing(0, price: '1.5', reasonCode: 'damaged'), isTrue);
    expect(s.state.value.problem, isNull);
    expect(s.state.value.draft!.totals.grossMinor, 150);
    await s.setPricing(0, price: '1.4', reason: 'x', reasonCode: 'change');
    expect(s.state.value.problem, isNotNull);
    expect(tillProblemText(_en, s.state.value.problem!), isNotEmpty);
  });

  for (final (label, size) in const [
    ('phone', Size(390, 844)),
    ('desk', Size(1280, 900)),
  ]) {
    group('at a $label', () {
      testWidgets(
        'the price dialog offers the reasons of a changed price; a picked one fills the words and is handed on',
        (tester) async {
          TillPriceSet? got;
          await pumpApp(
            tester,
            Builder(
              builder: (context) => TextButton(
                key: const ValueKey('open'),
                onPressed: () async => got = await showTillPriceDialog(
                  context,
                  _line,
                  typed: '1,8',
                  workspaceId: 'ws-1',
                ),
                child: const Text('open'),
              ),
            ),
            size: size,
            overrides: [
              tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
            ],
          );
          await tester.tap(find.byKey(const ValueKey('open')));
          await _settle(tester);
          expect(
            find.byKey(const ValueKey('till-price-reason-goodwill')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('till-price-reason-change')),
            findsNothing,
            reason: 'a reason of the cash is not a price\'s',
          );
          await tester.tap(
            find.byKey(const ValueKey('till-price-reason-goodwill')),
          );
          await _settle(tester);
          expect(
            tester
                .widget<TextField>(
                  find.descendant(
                    of: find.byKey(const ValueKey('till-price-reason')),
                    matching: find.byType(TextField),
                  ),
                )
                .controller!
                .text,
            _en.tillCashReasonGoodwill,
          );
          await tester.tap(
            find.byKey(const ValueKey('till-price-reason-damaged')),
          );
          await _settle(tester);
          expect(
            tester
                .widget<TextField>(
                  find.descendant(
                    of: find.byKey(const ValueKey('till-price-reason')),
                    matching: find.byType(TextField),
                  ),
                )
                .controller!
                .text,
            _en.tillCashReasonDamaged,
            reason: 'another reason picked replaces the name it had put',
          );
          await tester.tap(find.byKey(const ValueKey('till-price-confirm')));
          await _settle(tester);
          expect(
            (got?.code, got?.reason),
            ('damaged', _en.tillCashReasonDamaged),
          );
        },
      );

      testWidgets(
        'the cash reasons on Master data name the uses of a changed price and a stock count',
        (tester) async {
          await pumpApp(
            tester,
            const CashReasonsScreen(workspaceId: 'ws-1'),
            size: size,
            overrides: [
              tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
            ],
          );
          await _settle(tester);
          await tester.scrollUntilVisible(
            find.text(_en.tillCashReasonGoodwill),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text(_en.tillCashReasonPriceOverride), findsWidgets);
          expect(
            find.textContaining(_en.tillCashReasonStockCountDifference),
            findsWidgets,
          );
        },
      );
    });
  }
}
