// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale the card paid that has no receipt, on the page of receipts: it stands on top with both ways out, each offered only
// when the server says it is open, and a closed one says why in words. A list that cannot be read says so. The buttons open
// showCounterHangingRestSheet, for what the card did not pay, and showCounterHangingGiveBackSheet.
import 'package:deskilo/app/refusals_wiring.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/failure/app_failure.dart' show Refusal;
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_hanging.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/counter_receipts_screen.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/counter_hanging_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart' show tillDrawerPortProvider;
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/no_hanging_sales.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _sizes = [Size(390, 844), Size(1440, 900)];

/// A sale of one oat milk (2.10) of which a card paid [paid], waiting for its receipt; answers its id.
Future<String> _paidSale(DemoTill till, {int? paid}) async {
  final draft = await till.draft('ws-1', requestId: 'd', lines: const [TillLine(itemId: 'demo-item-milk', name: 'Oat milk', quantity: '1', unit: 'l')]);
  final asked = await till.requestCard('ws-1', requestId: 'c', receiptId: draft.receiptId, amountMinor: paid ?? draft.totals.grossMinor);
  await till.resolveCard('ws-1', requestId: 'a', tenderId: asked.tenderId, outcome: 'accepted');
  return draft.receiptId;
}

/// The page of receipts over [till], its paid sales read from [hanging] or from the till itself.
Future<void> _open(WidgetTester tester, DemoTill till, Size size, {CounterHangingPort? hanging}) async {
  await pumpApp(tester, const CounterReceiptsScreen(workspaceId: 'ws-1'), size: size, overrides: [
    ...standardTestOverrides(),
    counterBookPortProvider.overrideWithValue(till),
    counterHangingPortProvider.overrideWithValue(hanging ?? till.hanging),
    tillPortProvider.overrideWithValue(till),
    tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
  ]);
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// A server whose one paid sale has both ways closed, or whose list cannot be read.
class _Closed extends NoHangingSales {
  const _Closed({this.fails = false});

  final bool fails;

  @override
  Future<List<HangingSale>> hanging(String workspaceId) async {
    if (fails) throw StateError('no connection');
    return const [
      HangingSale(
        receipt: CounterBookReceipt(id: 'h', kind: 'sale', state: 'draft', currency: 'EUR', totalMinor: 210, taxMinor: 0, revision: 1, lines: [], tenders: []),
        paidMinor: 210,
        leftMinor: 0,
        finish: HangingWay(open: false, refusal: Refusal(code: DkCode.dkl12, details: '{"reason": "till_open_first"}')),
        giveBack: HangingWay(open: false, refusal: Refusal(code: 'later')),
      ),
    ];
  }
}

void main() {
  setUpAll(registerFeatureRefusals);
  DemoTill till() => DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);

  for (final size in _sizes) {
    group('at ${size.width.toInt()}', () {
      testWidgets('a paid sale is finished once and is then a receipt like any other', (tester) async {
        final t = till();
        final id = await _paidSale(t);
        await _open(tester, t, size);
        expect(find.text(_en.counterHangingTitle), findsOneWidget);
        expect(find.byKey(ValueKey('counter-give-back-$id')), findsOneWidget);
        await _tap(tester, 'counter-finish-$id');
        final book = await t.book('ws-1');
        expect(book.issued.single.id, id);
        expect(find.byKey(ValueKey('counter-finish-$id')), findsNothing);
        expect(find.text(_en.counterHangingTitle), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the card payment is given back: the reference is needed, no money moves here, and no sale is left', (tester) async {
        final t = till();
        final id = await _paidSale(t);
        await _open(tester, t, size);
        await _tap(tester, 'counter-give-back-$id');
        expect(find.text(_en.counterHangingGiveBackHint('€2.10')), findsOneWidget);
        await _tap(tester, 'counter-hanging-back-submit');
        expect(find.text(_en.refusalSaleReference), findsOneWidget);
        expect(await t.hanging.hanging('ws-1'), hasLength(1));
        await tester.enterText(find.byKey(const ValueKey('counter-hanging-back-reference')), 'T-42');
        await _tap(tester, 'counter-hanging-back-submit');
        expect(await t.hanging.hanging('ws-1'), isEmpty);
        final book = await t.book('ws-1');
        expect(book.issued, isEmpty);
        expect(book.waiting, isEmpty, reason: 'an ended sale does not wait for anything');
        expect(find.byKey(ValueKey('counter-receipt-hanging-$id')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('what the card did not pay is taken before the sale is finished', (tester) async {
        final t = till();
        final id = await _paidSale(t, paid: 100);
        await _open(tester, t, size);
        await _tap(tester, 'counter-finish-$id');
        expect(find.text(_en.counterHangingRestHint), findsOneWidget);
        await _tap(tester, 'counter-hanging-rest-submit');
        final sold = (await t.book('ws-1')).issued.single;
        expect({for (final x in sold.tenders) x.kind: x.amountMinor}, {'card': 100, 'cash': 110});
        expect(tester.takeException(), isNull);
      });

      testWidgets('a closed way has no button and says why; a reason of a later server is said to be unknown', (tester) async {
        await _open(tester, till(), size, hanging: const _Closed());
        expect(find.byKey(const ValueKey('counter-finish-h')), findsNothing);
        expect(find.byKey(const ValueKey('counter-give-back-h')), findsNothing);
        expect(find.text(_en.counterHangingFinishNo(_en.tillDrawerRefusalOpenFirst)), findsOneWidget);
        expect(find.text(_en.counterHangingGiveBackNo(_en.counterHangingReasonUnknown)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a list that cannot be read says so above the receipts', (tester) async {
        await _open(tester, till(), size, hanging: const _Closed(fails: true));
        expect(find.text(_en.counterHangingUnread), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  test('the list reads as the server sends it: an ended sale, a card to reconcile, a state of a later server', () {
    Map<String, Object?> row(String state, String reconciliation) => {
      'receipt_id': 'r', 'revision': 3, 'state': state, 'currency': 'EUR', 'total_minor': 500, 'paid_minor': 300, 'left_minor': 200,
      'paid_at': '2026-12-30T10:00:00Z', 'till_id': null, 'till_name': null, 'session_open': false, 'financial_subject_id': null,
      'lines': [{'line_no': 1, 'description': 'Oat milk', 'quantity': '2', 'gross_minor': 500}],
      'cards': [{'tender_id': 't', 'amount_minor': 300, 'state': 'accepted', 'provider_ref': null, 'paid_at': null, 'reconciliation': reconciliation}],
      'finish': {'open': false, 'refusal': {'code': DkCode.dkl04, 'message': 'x', 'detail': '{"reason": "ended"}'}},
      'give_back': {'open': true, 'refusal': null},
    };
    final ended = HangingSale.fromJson(row('ended', 'needed'));
    expect(ended.ended, isTrue);
    expect(ended.receipt.finalized, isFalse);
    expect(ended.receipt.toReconcile, hasLength(1));
    expect(ended.leftMinor, 200);
    expect(ended.finish.refusal?.details, contains('ended'));
    expect(ended.giveBack.open, isTrue);
    final later = HangingSale.fromJson(row('parked', 'done'));
    expect(later.ended, isFalse);
    expect(later.receipt.finalized, isFalse, reason: 'an unknown state is never shown as a sale');
  });
}
