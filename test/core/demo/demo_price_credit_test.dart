// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's credit note for the price alone counts in the Demo as on the server (1571_credit_for_the_price.sql, whose
// figures these are): five books at 12.00 on the order, billed at 13.00 or at 12.00, and 5.00 before VAT credited. No goods
// go back, the amount is in the goods there and the goods gone once, and taking the note back brings all of it back.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_credited_goods.dart';
import 'package:deskilo/core/demo/data/demo_goods_cost.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ids.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/item_kpi_repository.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/application/purchase_bill_match.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';
const _supplier = 'sup-1';

/// A line of books: [quantity] of them, or an amount off their price where it is 0. The VAT can be deducted unless
/// [deducted] is false.
PurchaseLine _books(num quantity, int net, int vat, {int no = 1, bool deducted = true, String item = 'book', String unit = 'piece'}) => PurchaseLine(
  lineNo: no,
  description: item,
  serviceId: item,
  unit: unit,
  quantity: quantity.toDouble(),
  grossCents: net + vat,
  netCents: net,
  taxCents: vat,
  taxRatePercent: 5.5,
  recoverableTaxCents: deducted ? vat : 0,
  recognitionKind: 'stock',
  priceOnly: quantity == 0,
);

/// The document [id], a note of [bill] where that is given.
PurchaseDetail _doc(String id, List<PurchaseLine> lines, {String? bill, PurchaseState state = PurchaseState.draft}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: bill == null ? PurchaseKind.bill : PurchaseKind.creditNote,
    state: state,
    category: '',
    reference: 'R-$id',
    currency: 'EUR',
    grossCents: lines.fold(0, (s, l) => s + l.grossCents),
    originalDate: DateTime(2026, 10, 12),
    supplierId: _supplier,
  ),
  revision: 1,
  lines: lines,
  sources: const [],
  originalDocumentId: bill,
);

/// [pieces] books put away at [each] a piece.
DemoOrderGoods _lot(String id, int pieces, {int each = 1200}) => (
  movementId: id,
  orderId: 'order',
  lineNo: 1,
  itemId: 'book',
  lotId: null,
  quantity: ExactQuantity.parse('$pieces'),
  netMinor: pieces * each,
  orderMinor: pieces * each,
  unit: 'piece',
  unitPriceMinor: each,
  ratePercent: 5.5,
);

/// The cost of [goods] with [papers], all of them applied.
DemoGoodsCost _cost(List<DemoOrderGoods> goods, List<PurchaseDetail> papers, {bool deductsVat = true, Map<String, int> sentBack = const {}}) => DemoGoodsCost(
  goods: goods,
  documents: papers,
  orderOf: {for (final d in papers) if (d.summary.kind == PurchaseKind.bill) d.summary.id: 'order'},
  deductsVat: deductsVat,
  sentBack: (id) => ExactQuantity.parse('${sentBack[id] ?? 0}'),
);

PurchaseDetail _applied(String id, List<PurchaseLine> lines, {String? bill}) => _doc(id, lines, bill: bill, state: PurchaseState.approved);

/// A refusal [code] whose detail holds [detail].
Matcher _refused(String code, [Map<String, Object?> detail = const {}]) => throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.details == null ? const <String, Object?>{} : jsonDecode(e.details! as String), 'detail', detail),
);

void main() {
  group('what the goods cost', () {
    final dear = _applied('dear', [_books(5, 6500, 358)]);
    PurchaseDetail credit(int net, int vat, {String id = 'note', String bill = 'dear', bool deducted = true}) =>
        _applied(id, [_books(0, net, vat, deducted: deducted)], bill: bill);

    test('a piece credited because it never came adds nothing to the credit when it comes after all', () {
      final note = _applied('note', [_books(1, 1300, 72), _books(0, 400, 22)], bill: 'dear');
      int cost(List<DemoOrderGoods> goods) {
        final c = _cost(goods, [dear, note]);
        return goods.fold(0, (sum, g) => sum + c.of(g.movementId)!.totalMinor);
      }

      expect(cost([_lot('a', 4, each: 1300)]), 4800);
      expect(cost([_lot('a', 4, each: 1300), _lot('b', 1, each: 1300)]), 6100);
    });

    test('pieces sent back to the supplier are neither there nor sold', () {
      final note = _applied('note', [_books(2, 2600, 143), _books(0, 300, 17)], bill: 'dear');
      final cost = _cost([_lot('a', 5, each: 1300)], [dear, note], sentBack: {'a': 2});
      expect(cost.creditedGoodsOf('note', (_) => 3 / 5), (onHandMinor: 300, goneMinor: 0, aboveOrderCents: 0));
    });

    test('what the bill charged above the order comes off first: the goods keep the price of the order', () {
      final cost = _cost([_lot('a', 5)], [dear, credit(500, 28)]);
      expect(cost.of('a')!.totalMinor, 6000);
      expect(cost.creditedGoodsOf('note', (_) => 1), (onHandMinor: 0, goneMinor: 0, aboveOrderCents: 500));
    });

    test('below the price of the order the amount is shared by the books there and the books sold, once', () {
      final goods = [_lot('a', 5, each: 1300)];
      final cost = _cost(goods, [dear, credit(500, 28)]);
      expect(cost.of('a')!.totalMinor, 6000);
      expect(cost.creditedGoodsOf('note', (_) => 3 / 5), (onHandMinor: 300, goneMinor: 200, aboveOrderCents: 0));
      expect(_cost(goods, [dear]).of('a')!.totalMinor, 6500, reason: 'without the note it is as before');
    });

    test('a second note goes on where the first stopped', () {
      final cost = _cost([_lot('a', 5)], [dear, credit(300, 17), credit(300, 17, id: 'second')]);
      expect(cost.of('a')!.totalMinor, 5900);
      expect(cost.creditedGoodsOf('note', (_) => 1), (onHandMinor: 0, goneMinor: 0, aboveOrderCents: 300));
      expect(cost.creditedGoodsOf('second', (_) => 1), (onHandMinor: 100, goneMinor: 0, aboveOrderCents: 200));
    });

    test('the VAT that is not deducted follows apart', () {
      final bill = _applied('dear', [_books(5, 6500, 358, deducted: false)]);
      final goods = [_lot('a', 5, each: 1300)];
      expect(_cost(goods, [bill], deductsVat: false).of('a'), (totalMinor: 6858, vatMinor: 358));
      expect(_cost(goods, [bill, credit(500, 28, deducted: false)], deductsVat: false).of('a'), (totalMinor: 6330, vatMinor: 330));
    });

    test('lots that come one after the other take their part each, and no cent is lost or made', () {
      final bill = _applied('dear', [_books(3, 999, 55)]);
      final lots = [_lot('a', 1, each: 333), _lot('b', 1, each: 333), _lot('c', 1, each: 333)];
      expect(_cost([lots.first], [bill, credit(100, 6)]).of('a')!.totalMinor, 300);
      final all = _cost(lots, [bill, credit(100, 6)]);
      expect(lots.fold(0, (s, g) => s + all.of(g.movementId)!.totalMinor), 899);
    });

    test('books that go back and a price in one note: the four that stay share the price alone', () {
      final note = _applied('note', [_books(1, 1300, 72), _books(0, 400, 22, no: 2)], bill: 'dear');
      expect(_cost([_lot('a', 4, each: 1300)], [dear, note]).of('a')!.totalMinor, 4800);
    });

    test('a note that names pieces changes no price, and says nothing of one', () {
      final cost = _cost([_lot('a', 5, each: 1300)], [dear, _applied('pieces', [_books(2, 2600, 143)], bill: 'dear')]);
      expect(cost.of('a')!.totalMinor, 6500);
      expect(cost.creditedGoodsOf('pieces', (_) => 1), isNull);
    });
  });

  group('the note and its bill', () {
    late FakePurchaseRepository repo;
    setUp(() => repo = FakePurchaseRepository());

    Future<PurchaseObligation> owed([String id = 'dear']) async =>
        (await repo.fetchPayables(_ws)).singleWhere((r) => r.purchase.id == id).obligation;
    Future<PurchaseState> apply(String id) => repo.applyCreditNote(_ws, id, 1, 'apply-$id');
    Future<PurchaseState> takeBack(String id, {String reason = 'Wrong bill', String? request}) =>
        repo.takeBackCreditNote(_ws, id, 1, reason: reason, requestId: request ?? 'back-$id');

    /// The bill of five books at 13.00, held against an order at 12.00, and its credit of 5.00.
    void held({List<PurchaseLine> beside = const []}) => repo
      ..orderOfBill = ((_) => (orderId: 'o', acceptedCents: 6000, acceptedGrossCents: 6330, acceptedLines: 1, currency: 'EUR'))
      ..addHeldBill(_doc('dear', [_books(5, 6500, 358), ...beside]), _supplier, expectedCents: 6000)
      ..add(_doc('note', [_books(0, 500, 28)], bill: 'dear'));

    test('the draft keeps that no quantity goes with the amount', () async {
      repo.addApprovedBill(_doc('dear', [_books(5, 6500, 358)]), _supplier);
      final line = creditableLinesOf(await repo.fetchDetail(_ws, 'dear')).single;
      final id = await repo.saveDraft(_ws, 'r-1', SupplierCreditNoteDraft(billId: 'dear', supplierId: _supplier, lines: [line.draftOfPrice(500)]));
      final saved = (await repo.fetchDetail(_ws, id)).lines.single;
      expect((saved.priceOnly, saved.quantity, saved.netCents, saved.grossCents), (true, 0, 500, 528));
    });

    test('it ends the hold and the bill owes 5.28 less; taken back, the bill owes all of it and waits again', () async {
      held();
      final before = await owed();
      expect((before.state, before.remainingCents), (ObligationState.held, 6858));
      await apply('note');
      final after = await owed();
      expect((after.state, after.remainingCents), (ObligationState.open, 6330));
      final bill = await repo.fetchDetail(_ws, 'dear');
      expect((bill.lines.single.quantity, bill.creditNotes.single.lines.length, bill.creditNotes.single.prices.single.netCents), (5, 0, 500));

      expect(await takeBack('note'), PurchaseState.cancelled);
      expect(await takeBack('note'), PurchaseState.cancelled, reason: 'the same request has one effect');
      final back = await owed();
      expect((back.state, back.remainingCents, back.hold.expectedCents), (ObligationState.held, 6858, 6000));
      expect((await repo.fetchDetail(_ws, 'dear')).creditNotes.single.withdrawn, isTrue);
      expect(repo.approvedDocuments().map((d) => d.summary.id), ['dear'], reason: 'the books have the bill alone');
      await expectLater(takeBack('note', request: 'again'), _refused(DkCode.dkd01));
    });

    test('a bill a person released stays released', () async {
      held();
      await repo.releaseHold(_ws, obligationId: (await owed()).id, revision: (await owed()).revision, reason: 'agreed', requestId: 'r');
      await apply('note');
      await takeBack('note');
      expect((await owed()).state, ObligationState.open);
    });

    test('more than is left of the line is refused where the bill has more, a second credit included', () async {
      const delivery = PurchaseLine(lineNo: 2, description: 'Shipping', grossCents: 1055, netCents: 1000, taxCents: 55, taxRatePercent: 5.5);
      held(beside: const [delivery]);
      repo.add(_doc('over', [_books(0, 6001, 330)], bill: 'dear'));
      await apply('note');
      await expectLater(apply('over'), _refused(DkCode.dkg11, {'field': 'lines', 'reason': 'too_much', 'left_cents': 6330}));
      repo.add(_doc('rest', [_books(0, 6000, 330)], bill: 'dear'));
      await apply('rest');
      expect((await owed()).remainingCents, 1055);
    });

    test('once the price of goods was credited, pieces of them are credited at most for what is left', () async {
      const delivery = PurchaseLine(lineNo: 2, description: 'Shipping', grossCents: 1055, netCents: 1000, taxCents: 55, taxRatePercent: 5.5);
      held(beside: const [delivery]);
      repo.add(_doc('all', [_books(5, 6500, 358)], bill: 'dear'));
      await apply('note');
      await expectLater(apply('all'), _refused(DkCode.dkg11, {'field': 'lines', 'reason': 'too_much', 'left_cents': 6330}));
      repo.add(_doc('left', [_books(5, 6000, 330)], bill: 'dear'));
      await apply('left');
      expect((await owed()).remainingCents, 1055);
    });

    test('a note whose month is closed is not taken back', () async {
      held();
      await apply('note');
      repo.booksClosedOn = (_) => true;
      await expectLater(takeBack('note'), throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkb08)));
      repo.booksClosedOn = null;
      await takeBack('note');
    });

    test('what the supplier owes is taken back with the note, unless a part of it was used', () async {
      repo
        ..addApprovedBill(
          _doc('dear', [_books(5, 6500, 358)]),
          _supplier,
          payments: [
            SettlementAllocation(id: 'p', isReversal: false, amountCents: 6858, method: 'cash', reference: '', paidOn: DateTime(2026, 10, 20)),
          ],
        )
        ..addApprovedBill(_doc('next', [_books(1, 1300, 72)]), _supplier)
        ..add(_doc('note', [_books(0, 500, 28)], bill: 'dear'));
      await apply('note');
      final credit = (await repo.fetchSupplierCredits(_ws)).single;
      final used = await repo.useSupplierCredit(
        _ws,
        SupplierCreditCommand(creditId: credit.creditId!, obligationId: (await owed('next')).id, revision: 1, amountCents: 100, requestId: 'use'),
      );
      await expectLater(takeBack('note'), _refused(DkCode.dkg11, {'field': 'credit', 'reason': 'used'}));
      final use = used.allocations.singleWhere((a) => a.supplierCreditId != null);
      await repo.reverseAllocation(_ws, allocationId: use.id, revision: used.revision, reason: 'no', requestId: 'undo');
      await takeBack('note');
      expect(await repo.fetchSupplierCredits(_ws), isEmpty);
    });

    test('a draft, a bill and a missing reason are refused', () async {
      held();
      await expectLater(takeBack('note'), _refused(DkCode.dkd01));
      await expectLater(takeBack('dear'), _refused(DkCode.dkg11, {'field': 'kind', 'reason': 'not_a_credit_note'}));
      await expectLater(takeBack('note', reason: ' '), _refused(DkCode.dkg11, {'field': 'reason', 'reason': 'missing'}));
    });

    test('the report of what items cost has the 5.00 once, and has it no more once the note is taken back', () async {
      held();
      final kpi = DemoItemKpiRepository(
        purchases: repo,
        invoices: () => const [],
        services: () => const [ServiceItem(id: 'book', workspaceId: _ws, name: 'Book', active: true, priceCents: 2000)],
        now: DateTime(2026, 11, 2),
      );
      Future<int?> bought() async => (await kpi.quality(_ws, fromMonth: '2026-10', toMonth: '2026-10')).purchaseCostMinor;
      expect(await bought(), 6500);
      await apply('note');
      expect(await bought(), 6000);
      await takeBack('note');
      expect(await bought(), 6500);
    });
  });

  test('from the order to the page: five bags came at 12.00, two were sold, and 5.00 are credited', () async {
    final today = DateTime(2026, 11, 23);
    final suppliers = FakeSupplierRepository();
    final supplier = await suppliers.save(_ws, const SupplierDraft(name: 'Alpha'));
    final repo = FakePurchaseRepository();
    final orders = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => today)
      ..orderBills = repo.orderBills;
    final draft = await orders.save(
      _ws,
      'order',
      PurchaseOrderDraft(
        supplierId: supplier,
        lines: const [PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Beans', quantity: 5, unitPriceCents: 1200, vatRatePercent: 5.5)],
      ),
    );
    final order = await orders.markSent(_ws, draft.id, draft.revision, 'sent');
    final config = DemoStockConfigCommands(_ws);
    final ledger = DemoStockLedger(_ws, config);
    final receiving = DemoStockReceivingCommands(_ws, orders, config, ledger);
    await receiving.recordAndPutAway(
      _ws,
      DeliveryDraft(orderId: order.id, orderRevision: order.revision, receivedOn: '2026-11-23', lines: const [(lineNo: 1, quantity: '5')]),
      const [PutAwayAllocation(lineNo: 1, quantity: '5', locationId: DemoStockPlace.main, lotCode: 'CR-1', cost: OrderPriceCost())],
      'delivery',
    );
    final lot = receiving.atOrderPrice.single.lotId;
    await ledger.post(
      DemoStockPost(
        item: ledger.itemOf('demo-item-beans')!,
        quantity: ExactQuantity.parse('2'),
        from: DemoStockPlace.main,
        to: DemoStockPlace.supplier,
        reason: 'consume',
        lotId: lot,
        lotCode: 'CR-1',
      ),
    );
    repo
      ..creditedGoodsOf = ((id) => demoCreditedGoods(id, receiving: receiving, ledger: ledger, orders: orders, purchases: repo, deductsVat: true))
      ..addApprovedBill(_doc('bill', [_books(5, 6000, 330, item: 'demo-item-beans', unit: 'kg')]), supplier)
      ..add(_doc('note', [_books(0, 500, 28, item: 'demo-item-beans', unit: 'kg')], bill: 'bill'));
    orders.billOrders['bill'] = order.id;
    expect((await repo.fetchDetail(_ws, 'note')).creditedGoods, isNull, reason: 'a draft changed nothing yet');
    await repo.applyCreditNote(_ws, 'note', 1, 'apply');
    expect((await repo.fetchDetail(_ws, 'note')).creditedGoods, (onHandMinor: 300, goneMinor: 200, aboveOrderCents: 0));
    final compared = (await readBillMatch(orders, workspaceId: _ws, billId: 'bill', currency: 'EUR')).comparison.lines.single;
    expect((compared.proposed.text, compared.priceDifferenceCents), ('5', -500), reason: 'five bags charged, 5.00 below the order');
    await repo.takeBackCreditNote(_ws, 'note', 1, reason: 'Wrong', requestId: 'back');
    expect((await repo.fetchDetail(_ws, 'note')).creditedGoods, isNull);
  });
}
