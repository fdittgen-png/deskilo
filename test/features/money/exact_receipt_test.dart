// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4963 -- a split delivery accepts the exact quantity left. An order of 0.3 kg received 0.1, then 0.2, is received:
// 0.3 less 0.1 leaves 0.2 exactly (not the float 0.19999999999999998, which refused the 0.2 as too many). The one
// receipt rule (purchase_match.dart) reads exact quantities from the wire, leaves them exactly, checks them to the last
// millionth (a millionth more is refused, with no tolerance) and sends their exact text; the Demo stores them so. A
// retry answers once and a final delivery repeated is refused: one stock movement per posted receipt line. A line
// named twice, or one the order does not have, is refused, never merged.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/format/decimal_input.dart';
import 'package:deskilo/features/money/domain/purchase_match.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 12, 11);

ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// A sent order of [quantity] [unit] of [item] (free text when null), in the Demo.
Future<FakePurchaseOrderRepository> _sent(double quantity, {String? item = 'demo-item-beans', String unit = 'kg'}) async {
  final suppliers = FakeSupplierRepository();
  final alpha = await suppliers.save('ws-1', const SupplierDraft(name: 'Alpha'));
  final repo = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => _today);
  final o = await repo.save(
    'ws-1',
    'seed',
    PurchaseOrderDraft(
      supplierId: alpha,
      lines: [PurchaseOrderLineDraft(serviceId: item, description: 'Goods', quantity: quantity, unit: unit, unitPriceCents: 900)],
    ),
  );
  await repo.markSent('ws-1', o.id, o.revision, 'sent');
  return repo;
}

PurchaseOrderReceiptDraft _delivery(PurchaseOrder o, String accepted) =>
    PurchaseOrderReceiptDraft(order: o, receivedOn: _today, quantities: {1: _q(accepted)});

PurchaseOrderLine _line({required double ordered, required String received}) =>
    PurchaseOrderLine(lineNo: 1, description: 'Beans', quantity: ordered, unitPriceCents: 900, receivedQuantity: _q(received));

void main() {
  group('the one receipt rule', () {
    test('0.3 kg less 0.1 leaves exactly 0.2: the 0.2 is accepted, a millionth more is refused', () {
      final line = _line(ordered: 0.3, received: '0.1');
      expect(line.remaining.text, '0.2');
      expect(line.problemOf(_q('0.2'), null), isNull);
      expect(line.problemOf(_q('0.200001'), null), ReceiptLineProblem.moreThanOrdered);
    });

    test('the smallest increment is a millionth: the last one is accepted, two are refused, a seventh decimal is no quantity', () {
      final line = _line(ordered: 0.3, received: '0.299999');
      expect(line.remaining.text, '0.000001');
      expect(line.problemOf(_q('0.000001'), null), isNull);
      expect(line.problemOf(_q('0.000002'), null), ReceiptLineProblem.moreThanOrdered);
      expect(exactQuantityFromInput('0,0000001', grouping: false).problem, ExactQuantityProblem.tooManyDecimals);
    });

    test('a comma and a point read the same exact quantity', () {
      for (final typed in ['0,2', '0.2', ' 0,2 ']) {
        expect(exactQuantityFromInput(typed, grouping: false).value, _q('0.2'), reason: typed);
      }
    });

    test('the wire is read exactly and written as exact text', () {
      final o = PurchaseOrder.fromJson({
        'id': 'o', 'reference': '2026-0001', 'supplier_id': 's', 'state': 'partly_received', 'currency': 'EUR',
        'revision': 2,
        'lines': [
          {'line_no': 1, 'quantity': 0.3, 'unit_price_cents': 900, 'received_quantity': 0.1, 'rejected_quantity': 0},
        ],
      });
      expect(o.lines.single.remaining.text, '0.2');
      expect(_delivery(o, '0.2').problemsOn(_today), isEmpty);
      expect(_delivery(o, '0.2').toLines(), [
        {'line_no': 1, 'quantity': '0.2'},
      ]);
      expect(o.acceptedCents, 90, reason: '0.1 kg at 9.00 is 0.90 exactly');
    });

    test('a line named twice or of no order line is refused, never merged', () {
      Map<String, Object?> row(String id, int no) => {'id': id, 'quantity': 0.1, 'purchase_order_lines': {'line_no': no}};
      Map<String, Object?> receipt(List<Map<String, Object?>> lines) =>
          {'id': 'r', 'order_id': 'o', 'received_on': '2026-12-11', 'purchase_order_receipt_lines': lines};
      expect(() => PurchaseOrderReceipt.fromJson(receipt([row('a', 1), row('b', 1)])), throwsFormatException);
      expect(() => PurchaseOrderReceipt.fromJson(receipt([{'id': 'a', 'quantity': 0.1}])), throwsFormatException);
      final o = PurchaseOrder.fromJson({
        'id': 'o', 'reference': 'r', 'supplier_id': 's', 'state': 'sent', 'currency': 'EUR', 'revision': 1,
        'lines': [
          {'line_no': 1, 'quantity': 1, 'unit_price_cents': 1},
        ],
      });
      final stranger = PurchaseOrderReceiptDraft(order: o, receivedOn: _today, quantities: {1: _q('1'), 9: _q('1')});
      expect(stranger.problemsOn(_today), contains(PurchaseOrderReceiptProblem.unknownLine));
      const twice = DeliveryDraft(
        orderId: 'o',
        orderRevision: 1,
        receivedOn: '2026-12-11',
        lines: [(lineNo: 1, quantity: '0.1'), (lineNo: 1, quantity: '0.2')],
      );
      expect(twice.namesALineTwice, isTrue);
      expect(() => twice.wireLines, throwsArgumentError);
    });
  });

  group('the Demo, delivery only', () {
    test('0.1 then 0.2 of 0.3 kg: received, nothing left; a retry answers once; the final delivery repeated is refused', () async {
      final repo = await _sent(0.3);
      var o = await repo.recordReceipt('ws-1', 'r1', _delivery(repo.orders.single, '0.1'));
      expect((o.state, o.lines.single.remaining.text), (PurchaseOrderState.partlyReceived, '0.2'));
      o = await repo.recordReceipt('ws-1', 'r2', _delivery(o, '0.2'));
      expect((o.state, o.lines.single.remaining, o.lines.single.receivedQuantity.text),
          (PurchaseOrderState.received, ExactQuantity.zero, '0.3'));
      expect(repo.receipts.map((r) => r.lines[1]?.text), ['0.1', '0.2']);
      final retry = await repo.recordReceipt('ws-1', 'r2', _delivery(o, '0.2'));
      expect((retry.revision, repo.receipts.length), (o.revision, 2), reason: 'the same request answers once');
      await expectLater(repo.recordReceipt('ws-1', 'r3', _delivery(o, '0.2')), throwsA(anything));
      expect(repo.receipts.length, 2, reason: 'a final delivery repeated records nothing');
    });

    test('one increment too much is refused', () async {
      final repo = await _sent(0.3);
      final o = await repo.recordReceipt('ws-1', 'r1', _delivery(repo.orders.single, '0.1'));
      expect(_delivery(o, '0.200001').problemsOn(_today), [PurchaseOrderReceiptProblem.tooMany]);
      await expectLater(repo.recordReceipt('ws-1', 'r2', _delivery(o, '0.200001')), throwsA(anything));
    });
  });

  group('the Demo, delivery with put-away', () {
    DeliveryDraft delivery(PurchaseOrder o, String q) =>
        DeliveryDraft(orderId: o.id, orderRevision: o.revision, receivedOn: '2026-12-11', lines: [(lineNo: 1, quantity: q)]);
    PutAwayAllocation part(String q, [String? unit]) => PutAwayAllocation(lineNo: 1, quantity: q, unit: unit, locationId: 'demo-place-main');

    test('0.1 then 0.2 of 0.3 kg: received, nothing left, 0.3 kg more in stock, one movement per receipt line', () async {
      final repo = await _sent(0.3);
      final config = DemoStockConfigCommands('ws-1');
      final ledger = DemoStockLedger('ws-1', config);
      final receiving = DemoStockReceivingCommands('ws-1', repo, config, ledger);
      final before = ledger.balance('demo-item-beans', 'demo-place-main');
      final moves = ledger.movements.length;
      await receiving.recordAndPutAway('ws-1', delivery(repo.orders.single, '0.1'), [part('0.1')], 'p1');
      final second = delivery(repo.orders.single, '0.2');
      await receiving.recordAndPutAway('ws-1', second, [part('0.2')], 'p2');
      final o = repo.orders.single;
      expect((o.state, o.lines.single.remaining), (PurchaseOrderState.received, ExactQuantity.zero));
      expect(ledger.balance('demo-item-beans', 'demo-place-main') - before, _q('0.3'));
      expect(ledger.movements.length - moves, 2);
      final replay = await receiving.recordAndPutAway('ws-1', second, [part('0.2')], 'p2');
      expect(replay.replayed, isTrue);
      await expectLater(receiving.recordAndPutAway('ws-1', delivery(o, '0.2'), [part('0.2')], 'p3'), throwsA(anything));
      expect((ledger.movements.length - moves, repo.receipts.length), (2, 2), reason: 'a retry and a repeat move nothing more');
      expect(ledger.balance('demo-item-beans', 'demo-place-main') - before, _q('0.3'));
    });

    test('a pack conversion: 0.1 then 0.2 of 0.3 km of cable, the second put away as 200 m, is 300 m in stock', () async {
      final repo = await _sent(0.3, item: 'demo-item-cable', unit: 'km');
      final config = DemoStockConfigCommands('ws-1');
      final ledger = DemoStockLedger('ws-1', config, null, null, DemoUnitConversions());
      final receiving = DemoStockReceivingCommands('ws-1', repo, config, ledger);
      final before = ledger.balance('demo-item-cable', 'demo-place-main');
      await receiving.recordAndPutAway('ws-1', delivery(repo.orders.single, '0.1'), [part('0.1')], 'c1');
      await expectLater(
        receiving.recordAndPutAway('ws-1', delivery(repo.orders.single, '0.2'), [part('200.001', 'm')], 'c2'),
        throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.overAllocated)),
        reason: 'a metre more than the 0.2 km is over-allocated',
      );
      await receiving.recordAndPutAway('ws-1', delivery(repo.orders.single, '0.2'), [part('200', 'm')], 'c3');
      expect(repo.orders.single.state, PurchaseOrderState.received);
      expect(ledger.balance('demo-item-cable', 'demo-place-main') - before, _q('300'));
    });

    test('a line named twice is refused, never merged', () async {
      final repo = await _sent(0.3);
      final config = DemoStockConfigCommands('ws-1');
      final receiving = DemoStockReceivingCommands('ws-1', repo, config, DemoStockLedger('ws-1', config));
      final o = repo.orders.single;
      final twice = DeliveryDraft(
        orderId: o.id,
        orderRevision: o.revision,
        receivedOn: '2026-12-11',
        lines: const [(lineNo: 1, quantity: '0.1'), (lineNo: 1, quantity: '0.2')],
      );
      await expectLater(
        receiving.recordAndPutAway('ws-1', twice, const [], 'd1'),
        throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.malformed)),
      );
      expect(repo.receipts, isEmpty);
    });
  });

  test('a stored quantity past the six decimals reads as the ledger scale rounds it', () {
    expect(orderQuantityOf('0.29999999999999998').text, '0.3');
  });
}
