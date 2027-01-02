// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 (CS2, leaf 3) -- the acts on the counter's receipts, driven through their sheets to the end, at 390 and 1440:
// a correction credits at most what is left of each line and is a new receipt citing the sale; its refund pays back at
// most what the correction credits, and once it is all paid back no refund is offered; its goods come back at most once
// per line; an open card authorization takes its answer, after which the sale can be completed. A quantity or an amount
// beyond what is left is refused in the sheet, with nothing sent. #4372: a line that sold tagged pieces comes back by the
// tags ticked, each once.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/counter_receipt_sheets.dart';
import 'package:deskilo/features/money/presentation/counter_receipts_screen.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/counter_hanging_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _sale = 'demo-receipt-seed-1';
const _waiting = 'demo-receipt-seed-2';

Future<DemoTill> _open(WidgetTester tester, Size size, {Future<void> Function(DemoTill till)? before}) async {
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)..seed();
  if (before != null) await tester.runAsync(() => before(till));
  await pumpApp(
    tester,
    const CounterReceiptsScreen(workspaceId: 'ws-1'),
    size: size,
    overrides: [...standardTestOverrides(), counterBookPortProvider.overrideWithValue(till), counterHangingPortProvider.overrideWithValue(till.hanging), tillPortProvider.overrideWithValue(till)],
  );
  await _settle(tester);
  return till;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

Future<CounterBook> _book(DemoTill till) => till.book('ws-1');

/// Credits one litre of the sale's two of oat milk, and answers the correction.
Future<CounterBookReceipt> _correctOneMilk(WidgetTester tester, DemoTill till) async {
  await _tap(tester, 'counter-correct-$_sale');
  await _type(tester, 'counter-correct-qty-$_sale-line-1', '1');
  await _type(tester, 'counter-correct-reason', 'One bottle was broken');
  await _tap(tester, 'counter-correct-submit');
  return (await _book(till)).receipts.singleWhere((r) => r.isCorrection);
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('a correction credits at most what is left of a line, and is a new receipt citing the sale', (tester) async {
        final till = await _open(tester, size);
        await _tap(tester, 'counter-correct-$_sale');
        await _type(tester, 'counter-correct-qty-$_sale-line-1', '3');
        await _type(tester, 'counter-correct-reason', 'One bottle was broken');
        await _tap(tester, 'counter-correct-submit');
        expect(find.text(_en.counterSaleAtMost('2')), findsOneWidget);
        expect((await _book(till)).receipts.where((r) => r.isCorrection), isEmpty, reason: 'nothing was sent');

        await _type(tester, 'counter-correct-qty-$_sale-line-1', '1');
        await _tap(tester, 'counter-correct-submit');
        final correction = (await _book(till)).receipts.singleWhere((r) => r.isCorrection);
        expect(correction.correctsId, _sale);
        expect(correction.lines.single.quantity, '1');
        expect(find.byKey(ValueKey('counter-receipt-${correction.id}')), findsOneWidget);
        // the sale itself is unchanged: two litres sold, one left to credit
        final sale = (await _book(till)).byId(_sale)!;
        expect(sale.lines.first.quantity, '2');
        expect((await _book(till)).leftOf(sale.lines.first), '1');
        expect(tester.takeException(), isNull);
      });

      testWidgets('a refund pays back at most what the correction credits, and then none is offered', (tester) async {
        final till = await _open(tester, size);
        final correction = await _correctOneMilk(tester, till);
        final left = correction.refundLeftMinor;
        expect(left, greaterThan(0));

        await _tap(tester, 'counter-refund-${correction.id}');
        // #4820 -- the sale was paid in cash: the money goes back in cash, and no word about a terminal
        expect(find.byKey(const ValueKey('counter-refund-card-hint')), findsNothing);
        await _type(tester, 'counter-refund-amount', '999');
        await _tap(tester, 'counter-refund-submit');
        expect(find.text(_en.counterSaleAtMost('€${(left / 100).toStringAsFixed(2)}')), findsOneWidget);
        expect((await _book(till)).byId(correction.id)!.refundedMinor, 0, reason: 'nothing was sent');

        await _type(tester, 'counter-refund-amount', (left / 100).toStringAsFixed(2));
        await _tap(tester, 'counter-refund-submit');
        expect((await _book(till)).byId(correction.id)!.refundLeftMinor, 0);
        expect(find.byKey(ValueKey('counter-refund-${correction.id}')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a sale paid by voucher and cash gives each back in its own way, at most what was paid that way', (tester) async {
        late String saleId;
        final till = await _open(tester, size, before: (till) async {
          till.mealVouchers = () => true;
          final d = await till.draft('ws-1', requestId: 'lunch', lines: const [TillLine(itemId: 'demo-item-milk', name: 'Oat milk', quantity: '1', unit: 'l')]);
          saleId = d.receiptId;
          await till.finalize('ws-1', requestId: 'lunch-paid', receiptId: saleId, expectedRevision: d.revision, tenders: [
            const TillTender(kind: 'meal_voucher', amountMinor: 100),
            TillTender(kind: 'cash', amountMinor: d.totals.grossMinor - 100),
          ]);
          final line = (await till.book('ws-1')).byId(saleId)!.lines.single;
          await till.correct('ws-1', requestId: 'lunch-back', originalId: saleId, reason: 'Sour', lines: [CounterBookQuantity(lineId: line.id, quantity: '1')]);
        });
        final correction = (await _book(till)).receipts.singleWhere((r) => r.correctsId == saleId);
        final cash = correction.totalMinor - 100;

        await _tap(tester, 'counter-refund-${correction.id}');
        expect(find.byKey(const ValueKey('counter-refund-voucher-hint')), findsOneWidget);
        await _type(tester, 'counter-refund-amount', '1.01');
        await _tap(tester, 'counter-refund-submit');
        expect(find.text(_en.counterSaleAtMost('€1.00')), findsOneWidget, reason: 'the voucher gets back what it paid');
        await _type(tester, 'counter-refund-amount', '1.00');
        await _tap(tester, 'counter-refund-submit');

        await _tap(tester, 'counter-refund-${correction.id}');
        await _tap(tester, 'counter-refund-kind-cash');
        await _type(tester, 'counter-refund-amount', (cash / 100).toStringAsFixed(2));
        await _tap(tester, 'counter-refund-submit');
        final after = (await _book(till)).byId(correction.id)!;
        expect((after.refundedVoucherMinor, after.refundedMinor), (100, correction.totalMinor));
        expect(tester.takeException(), isNull);
      });

      testWidgets('the goods of a correction come back once, and no further return is offered', (tester) async {
        final till = await _open(tester, size);
        final correction = await _correctOneMilk(tester, till);
        final line = correction.lines.single;

        await _tap(tester, 'counter-return-${correction.id}');
        await _type(tester, 'counter-return-qty-${line.id}', '1');
        await _tap(tester, 'counter-return-submit');
        final after = (await _book(till)).byId(correction.id)!;
        expect(after.returned[line.id], '1');
        expect(find.byKey(ValueKey('counter-return-${correction.id}')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#4372 a line of tagged pieces comes back by the tags ticked, each piece once', (tester) async {
        const tags = ['E2801160600002054AF3E000', 'E2801160600002054AF3E001'];
        final till = await _open(tester, size, before: (till) async {
          final draft = await till.draft('ws-1', requestId: 'r-basket', lines: const [
            TillLine(itemId: 'demo-item-basket', name: 'Gift basket', quantity: '2', unit: 'pc', pieces: tags),
          ]);
          await till.finalize('ws-1', requestId: 'r-basket-f', receiptId: draft.receiptId, expectedRevision: draft.revision,
              tenders: [TillTender(kind: 'cash', amountMinor: draft.totals.grossMinor)]);
          final line = (await till.book('ws-1')).byId(draft.receiptId)!.lines.single;
          await till.correct('ws-1', requestId: 'r-basket-c', originalId: draft.receiptId,
              lines: [CounterBookQuantity(lineId: line.id, quantity: '1')], reason: 'One basket came back');
        });
        final correction = (await _book(till)).receipts.singleWhere((r) => r.isCorrection);
        expect((await _book(till)).byId(correction.correctsId!)!.lines.single.pieces, tags);
        final line = correction.lines.single;

        await _tap(tester, 'counter-return-${correction.id}');
        expect(find.byKey(ValueKey('counter-return-qty-${line.id}')), findsNothing, reason: 'pieces are ticked, not counted');
        await _tap(tester, 'counter-return-piece-${tags.first}');
        await _tap(tester, 'counter-return-submit');
        expect((await _book(till)).byId(correction.id)!.returned[line.id], '1');
        expect(find.byKey(ValueKey('counter-return-${correction.id}')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an open card authorization takes its answer, and the sale can then be completed', (tester) async {
        final till = await _open(tester, size);
        final tender = (await _book(till)).byId(_waiting)!.openAuthorizations.single;

        await _tap(tester, 'counter-answer-${tender.id}');
        await _tap(tester, 'counter-answer-accepted');
        await _type(tester, 'counter-answer-ref', 'T-0042');
        await _tap(tester, 'counter-answer-submit');
        final sale = (await _book(till)).byId(_waiting)!;
        expect(sale.openAuthorizations, isEmpty);
        expect(sale.tenders.single.state, 'accepted');
        expect(find.byKey(ValueKey('counter-answer-${tender.id}')), findsNothing);
        expect(find.byKey(const ValueKey('counter-finish-$_waiting')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('#4820 a correction of a sale paid by card: the money goes back on the terminal, recorded as Other', (tester) async {
    final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)..seed();
    final correction = (await tester.runAsync(() async {
      final book = await _book(till);
      final sale = book.byId(_sale)!;
      final number = await till.correct(
        'ws-1',
        requestId: 'card-fix',
        originalId: _sale,
        lines: [CounterBookQuantity(lineId: sale.lines.first.id, quantity: '1')],
        reason: 'One bottle was broken',
      );
      return (await _book(till)).receipts.singleWhere((r) => r.number == number);
    }))!;
    final sent = <CounterRefundPart>[];
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open-refund'),
          onPressed: () => showCounterRefundSheet(
            context,
            correction: correction,
            paidByCard: true,
            refund: (id, part) async => sent.add(part),
          ),
          child: const Text('open'),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await _tap(tester, 'open-refund');
    expect(find.byKey(const ValueKey('counter-refund-card-hint')), findsOneWidget);
    expect(find.text(_en.counterSaleRefundCardHint), findsOneWidget);
    await _type(tester, 'counter-refund-amount', (correction.refundLeftMinor / 100).toStringAsFixed(2));
    await _tap(tester, 'counter-refund-submit');
    expect(sent.single.kind, 'other', reason: 'recorded as Other, the server takes no card refund');
    expect(sent.single.tillId, isNull, reason: 'no drawer gives it back');
  });
}
