// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4432 (G18) -- "Every movement of this lot" on a movement's page: the steps in order with their places, pieces and
// documents; a document the reader may not see is said, never left out; the current movement is marked and the
// others open their own page; a cut-short chain says so; a failed read is asked again and is never an empty chain.
// The answer of 0923 is read as the server writes it. #4436: a sold line read backwards names what it took, each lot
// with its quantity and each piece by its tag, before its steps; a sold line that took nothing says the chain is empty.
// #4173: a sale's invoice names what was paid of it, as recorded -- a received payment, a reversed one, more beyond the
// page -- and what it still owes; an invoice the reader may not see, or an answer of a server before 1045, shows none.
// At phone and desk width.
import 'package:deskilo/features/stock/domain/stock_trace_chain.dart';
import 'package:deskilo/features/stock/presentation/stock_chain_section.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// What 0923 answers for a lot received against an order, moved, then sold at the counter.
const _answer = {
  'subject': 'movement',
  'lot': {'id': 'lot-1', 'code': 'L-24'},
  'steps': [
    {'movement_id': 'm-1', 'at': '2026-11-20T09:00:00Z', 'reason': 'receipt', 'quantity': 3,
     'from': {'code': 'SUPPLIER', 'kind': 'supplier'}, 'to': {'code': 'MAIN', 'kind': 'store'}, 'pieces': 3,
     'document': {'kind': 'delivery', 'id': 'r-1', 'label': 'PO-0007', 'supplier': 'Alpha'}},
    {'movement_id': 'm-2', 'at': '2026-11-21T09:00:00Z', 'reason': 'transfer', 'quantity': 2,
     'from': {'code': 'MAIN'}, 'to': {'code': 'FLOOR'}, 'pieces': 2},
    {'movement_id': 'm-3', 'at': '2026-11-22T09:00:00Z', 'reason': 'sale', 'quantity': 1,
     'from': {'code': 'FLOOR'}, 'to': {'code': 'CUSTOMER'}, 'pieces': 1,
     'document': {'kind': 'counter_receipt', 'state': 'unavailable'}},
  ],
  'truncated': true,
};

/// What 0940 answers for a sold line that took two lots and one piece of the second, its sale the only step.
const _sold = {
  'subject': 'sale_line',
  'steps': [
    {'movement_id': 'm-9', 'at': '2026-11-22T09:00:00Z', 'reason': 'sale', 'quantity': 3,
     'from': {'code': 'FLOOR'}, 'to': {'code': 'CUSTOMER'}, 'pieces': 1,
     'document': {'kind': 'counter_receipt', 'id': 'cr-1', 'label': 'R-00002'}},
  ],
  'took': {
    'lots': ['a', 'b'],
    'pieces': ['x'],
    'tracks': [
      {'kind': 'lot', 'lot_id': 'a', 'code': 'SUP-A', 'quantity': '2'},
      {'kind': 'lot', 'lot_id': 'b', 'code': 'SUP-B', 'quantity': '1'},
      {'kind': 'piece', 'piece_id': 'x', 'code': 'E28068940000401561D6CC01', 'lot_id': 'b'},
    ],
  },
  'truncated': false,
};

/// A lot sold on an invoice: the sale's document carries what 1045 adds.
Map<String, Object?> _invoiced(Map<String, Object?> document) => {
  'subject': 'movement',
  'lot': {'id': 'lot-1', 'code': 'L-24'},
  'steps': [
    {'movement_id': 'm-1', 'at': '2026-11-20T09:00:00Z', 'reason': 'receipt', 'quantity': 3,
     'from': {'code': 'SUPPLIER'}, 'to': {'code': 'MAIN'}},
    {'movement_id': 'm-2', 'at': '2026-11-22T09:00:00Z', 'reason': 'sale', 'quantity': 2,
     'from': {'code': 'MAIN'}, 'to': {'code': 'CUSTOMER'}, 'document': document},
  ],
  'truncated': false,
};

const _paid = {
  'kind': 'invoice', 'id': 'i-1', 'label': 'INV-2026-0007', 'currency': 'EUR', 'still_due_cents': 1200,
  'payments': [
    {'amount_cents': 2400, 'paid_on': '2026-11-23', 'state': 'received'},
    {'amount_cents': 1200, 'paid_on': '2026-11-24', 'state': 'reversed'},
  ],
  'payments_truncated': true,
};

class _Reader implements StockTraceChainReader {
  _Reader({this.fail = false, this.answer = _answer});

  bool fail;
  final Map<String, Object?> answer;
  int calls = 0;

  @override
  Future<TraceChain> chain(String workspaceId, {String? lotId, String? pieceId, String? movementId, String? counterLineId}) async {
    calls++;
    if (fail) throw StateError('offline');
    return TraceChain.fromJson(answer);
  }
}

const _movement = StockChainSection(workspaceId: 'ws-1', movementId: 'm-2');
const _line = StockChainSection(workspaceId: 'ws-1', counterLineId: 'line-1');

Future<void> _pump(WidgetTester tester, _Reader reader, Size size, {StockChainSection section = _movement}) => pumpApp(
  tester,
  Scaffold(body: SingleChildScrollView(child: section)),
  size: size,
  overrides: [stockTraceChainReaderProvider.overrideWithValue(reader)],
);

void main() {
  test('the answer of 0923 is read with its places, pieces, documents and the cut-short flag', () {
    final chain = TraceChain.fromJson(_answer);
    expect(chain.lotCode, 'L-24');
    expect(chain.steps.map((s) => '${s.reason} ${s.fromCode}>${s.toCode} ${s.quantity.text} ${s.pieces}'),
        ['receipt SUPPLIER>MAIN 3 3', 'transfer MAIN>FLOOR 2 2', 'sale FLOOR>CUSTOMER 1 1']);
    expect(chain.steps.first.document!.label, 'PO-0007');
    expect(chain.steps.last.document!.available, isFalse, reason: 'a document the reader may not see is still named by its kind');
    expect(chain.truncated, isTrue);
  });

  for (final (name, size) in [('phone', const Size(390, 1600)), ('desk', const Size(1440, 1600))]) {
    group('on a $name', () {
      testWidgets('the chain lists every step with its words, and what may not be seen is said', (tester) async {
        await _pump(tester, _Reader(), size);
        await tester.pumpAndSettle();
        expect(find.text('${_en.stockMoveReasonReceipt} · SUPPLIER → MAIN · 3'), findsOneWidget);
        expect(find.textContaining(_en.stockChainDelivery('PO-0007', 'Alpha')), findsOneWidget);
        expect(find.textContaining(_en.stockChainPieces(2)), findsOneWidget);
        expect(find.textContaining(_en.stockChainUnavailable), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-chain-truncated')), findsOneWidget);
        expect(tester.widget<ListTile>(find.byKey(const ValueKey('stock-chain-step-m-2'))).selected, isTrue,
            reason: 'the movement on screen is marked');
        expect(tester.widget<ListTile>(find.byKey(const ValueKey('stock-chain-step-m-2'))).onTap, isNull);
        expect(tester.widget<ListTile>(find.byKey(const ValueKey('stock-chain-step-m-1'))).onTap, isNotNull);
      });

      testWidgets('a failed read is asked again, never shown as an empty chain', (tester) async {
        final reader = _Reader(fail: true);
        await _pump(tester, reader, size);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stock-chain-failed')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-chain-empty')), findsNothing);
        reader.fail = false;
        await tester.tap(find.byKey(const ValueKey('stock-chain-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stock-chain-step-m-3')), findsOneWidget);
        expect(reader.calls, 2);
      });

      testWidgets('a sold line names each lot it took with its quantity and each piece by its tag', (tester) async {
        await _pump(tester, _Reader(answer: _sold), size, section: _line);
        await tester.pumpAndSettle();
        expect(find.text(_en.stockChainSaleTitle), findsOneWidget);
        String took(int i) => (tester.widget<ListTile>(find.byKey(ValueKey('stock-chain-took-$i'))).title! as Text).data!;
        expect([took(0), took(1), took(2)], [
          _en.stockChainTookLot('SUP-A', '2'),
          _en.stockChainTookLot('SUP-B', '1'),
          _en.stockChainTookPiece('E28068940000401561D6CC01'),
        ]);
        expect(find.byKey(const ValueKey('stock-chain-took-3')), findsNothing);
        expect(find.byKey(const ValueKey('stock-chain-empty')), findsNothing,
            reason: 'one step, but what the line took is shown');
        expect(tester.getTopLeft(find.byKey(const ValueKey('stock-chain-took-2'))).dy,
            lessThan(tester.getTopLeft(find.byKey(const ValueKey('stock-chain-step-m-9'))).dy),
            reason: 'what was taken comes before the steps');
        expect(find.textContaining(_en.stockChainReceipt('R-00002')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a sold line that took nothing traced says its chain is empty', (tester) async {
        await _pump(tester, _Reader(answer: const {'subject': 'sale_line', 'steps': <Object?>[]}), size, section: _line);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stock-chain-empty')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-chain-took-0')), findsNothing);
      });
      testWidgets('a sale\'s invoice names each payment as recorded, a reversed one as taken back, and what it still owes', (tester) async {
        await _pump(tester, _Reader(answer: _invoiced(_paid)), size);
        await tester.pumpAndSettle();
        expect(find.textContaining(_en.stockChainInvoice('INV-2026-0007')), findsOneWidget);
        String text(String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;
        expect(text('stock-chain-payment-m-2-0'), _en.stockChainPaid('€24.00', 'Nov 23, 2026'));
        expect(text('stock-chain-payment-m-2-1'), _en.stockChainPaymentReversed('€12.00', 'Nov 24, 2026'));
        expect(find.byKey(const ValueKey('stock-chain-payments-more-m-2')), findsOneWidget);
        expect(text('stock-chain-due-m-2'), _en.stockChainStillDue('€12.00'));
        expect(tester.getTopLeft(find.byKey(const ValueKey('stock-chain-step-m-2'))).dy,
            lessThan(tester.getTopLeft(find.byKey(const ValueKey('stock-chain-payment-m-2-0'))).dy),
            reason: 'the payments follow their sale');
        expect(find.byKey(const ValueKey('stock-chain-payments-m-1')), findsNothing, reason: 'a receipt has no payments');
        expect(tester.takeException(), isNull);
      });

      testWidgets('an invoice paid in full says nothing is owed; one the reader may not see, or an older answer, shows no payment', (tester) async {
        await _pump(tester, _Reader(answer: _invoiced({..._paid, 'still_due_cents': 0, 'payments_truncated': false})), size);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stock-chain-due-m-2')), findsNothing);
        expect(find.byKey(const ValueKey('stock-chain-payments-more-m-2')), findsNothing);

        await _pump(tester, _Reader(answer: _invoiced(const {'kind': 'invoice', 'state': 'unavailable'})), size);
        await tester.pumpAndSettle();
        expect(find.textContaining(_en.stockChainUnavailable), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-chain-payments-m-2')), findsNothing);

        await _pump(tester, _Reader(answer: _invoiced(const {'kind': 'invoice', 'id': 'i-1', 'label': 'INV-2026-0007'})), size);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stock-chain-payment-m-2-0')), findsNothing);
        expect(find.byKey(const ValueKey('stock-chain-due-m-2')), findsNothing, reason: 'a server before 1045 says nothing of the money');
      });
    });
  }
}
