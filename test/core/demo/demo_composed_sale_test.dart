// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The coffee set of the Demo is packed from mugs and beans: selling it takes both out of stock, all or none, on every way
// of selling, and a return brings back what the sale took, whatever the set is made of by then.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_item_compositions.dart';
import 'package:deskilo/core/demo/data/demo_item_groups.dart';
import 'package:deskilo/core/demo/data/demo_sold_parts.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_expiry.dart';
import 'package:deskilo/core/demo/data/demo_stock_ids.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_operations.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_lots.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/data/money/demo_delivery_store.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/trace/named_component.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/delivery_facts.dart';
import 'package:deskilo/features/money/domain/delivery_picks.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/till_keys.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo/features/stock/domain/stock_reversal_book.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _set = DemoStockLedger.coffeeSetId;
const _beans = 'demo-item-beans';
const _mugs = 'demo-item-mugs';
const _syrup = 'demo-item-syrup';
const _shirt = 'demo-item-shirt';
const _main = 'demo-place-main';

ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// A shop of the Demo with its ledger, what its items are made of, and its till.
class _Shop {
  _Shop() {
    final conversions = DemoUnitConversions();
    config = DemoStockConfigCommands(demoFirstSpaceId);
    ledger = DemoStockLedger(demoFirstSpaceId, config, () => today, null, conversions);
    made = DemoItemCompositions(ledger, config, () => conversions.rows(demoFirstSpaceId),
        permissions: () => WorkspacePermission.values.toSet(), isOn: () => true);
    till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)..goods = (() => ledger);
  }

  DateTime today = DateTime.utc(2026, 11);
  late final DemoStockConfigCommands config;
  late final DemoStockLedger ledger;
  late final DemoItemCompositions made;
  late final DemoTill till;

  /// What the main store holds of [item].
  String held(String item) => ledger.core.held(item, _main).text;

  /// Says that [item] is made of [parts], each a quantity in a unit.
  Future<void> compose(String item, int expected, Map<String, (String, String)> parts) => made.save(
        demoFirstSpaceId,
        itemId: item,
        variantId: null,
        expectedRevision: expected,
        requestId: '$item-$expected',
        parts: [
          for (final MapEntry(:key, value: (quantity, unit)) in parts.entries)
            CompositionPartDraft(itemId: key, quantity: _q(quantity), unit: unit),
        ],
      );

  /// Sells [lines] at the till and answers the receipt.
  Future<String> ring(String id, List<TillLine> lines) async {
    final d = await till.draft(demoFirstSpaceId, requestId: '$id-draft', lines: lines);
    await till.finalize(demoFirstSpaceId,
        requestId: '$id-paid',
        receiptId: d.receiptId,
        expectedRevision: d.revision,
        tenders: [TillTender(kind: 'cash', amountMinor: d.totals.grossMinor)]);
    return d.receiptId;
  }

  /// Corrects [quantity] of the first line of [receipt] and takes the goods back.
  Future<void> bringBack(String id, String receipt, String quantity) async {
    final number = await till.correct(demoFirstSpaceId, requestId: '$id-correct', originalId: receipt, reason: 'returned',
        lines: [CounterBookQuantity(lineId: '$receipt-line-1', quantity: quantity)]);
    final credit = (await till.book(demoFirstSpaceId)).issued.firstWhere((r) => r.number == number);
    await till.returnGoods(demoFirstSpaceId, requestId: '$id-back', correctionId: credit.id,
        lines: [CounterBookQuantity(lineId: credit.lines.first.id, quantity: quantity)]);
  }
}

/// Everything is made of beans, in a unit nobody converts any more.
class _Unread implements DemoMadeOf {
  @override
  bool composed(String itemId, {DateTime? day}) => true;

  @override
  ({List<DemoPart> parts, String? unread}) partsOf(String itemId, ExactQuantity quantity, DateTime day) =>
      (parts: const [], unread: _beans);
}

TillLine _line(String item, String quantity, {String unit = 'piece'}) =>
    TillLine(itemId: item, name: item, quantity: quantity, unit: unit);

/// The refusal of a stock door for an item made of others.
final _notStocked = throwsA(isA<StockConfigRefused>()
    .having((e) => e.field, 'field', 'item_id')
    .having((e) => e.reason, 'reason', StockRefusal.compositionNotStocked));

void main() {
  test('sold, composition changed, returned: the old components come back', () async {
    final shop = _Shop();
    final (mugs, beans) = (shop.held(_mugs), shop.held(_beans));
    final receipt = await shop.ring('a', [_line(_set, '2')]);
    expect(shop.held(_mugs), (_q(mugs) - _q('4')).text);
    expect(shop.held(_beans), (_q(beans) - _q('0.51')).text, reason: 'a quarter of a kilo each, two percent on top');
    expect(shop.ledger.movements.where((m) => m.itemId == _set), isEmpty);

    await shop.compose(_set, 1, {_syrup: ('1', 'third')});
    await shop.bringBack('a', receipt, '2');
    expect((shop.held(_mugs), shop.held(_beans)), (mugs, beans));
  });

  test('a short component moves nothing and is named, on each way of selling', () async {
    final shop = _Shop();
    final (mugs, beans) = (shop.held(_mugs), shop.held(_beans));
    final name = shop.ledger.nameOf(_mugs);
    Matcher named() => throwsA(isA<PostgrestException>()
        .having((e) => e.code, 'code', DkCode.dkg03)
        .having(namedComponentOf, 'component', name)
        .having((e) => jsonDecode('${e.details}'), 'facts', allOf(containsPair('have', mugs), containsPair('asked', '40'))));
    await expectLater(shop.ring('b', [_line(_set, '20')]), named());
    await expectLater(shop.ledger.sellOnInvoice('inv', [(n: 1, itemId: _set, quantity: _q('20'))]), named());
    await expectLater(shop.ledger.sellOnDelivery('del', [(itemId: _set, quantity: _q('20'))]), named());
    await shop.ledger.sellOnCharge('evt', _set, 20);
    expect((shop.held(_mugs), shop.held(_beans)), (mugs, beans));

    await shop.ledger.sellOnCharge('evt-2', _set, 1);
    expect(shop.held(_mugs), (_q(mugs) - _q('2')).text, reason: 'a confirmed charge takes the components too');
  });

  test('a component whose unit has no conversion any more refuses the sale by its name', () async {
    final shop = _Shop();
    shop.ledger.madeOf = _Unread();
    await expectLater(
      shop.ring('u', [_line(_set, '1')]),
      throwsA(isA<PostgrestException>()
          .having((e) => e.code, 'code', DkCode.dkg02)
          .having(namedComponentOf, 'component', shop.ledger.nameOf(_beans))),
    );
  });

  test('two lines that need the same component are counted together', () async {
    final shop = _Shop();
    final mugs = shop.held(_mugs);
    // 36 mugs: 10 sets need 20 of them, and 17 sold beside them are one too many
    await expectLater(shop.ring('c', [_line(_mugs, '17'), _line(_set, '10')]), throwsA(isA<PostgrestException>()));
    expect(shop.held(_mugs), mugs);
    await shop.ring('d', [_line(_mugs, '16'), _line(_set, '10')]);
    expect(shop.held(_mugs), '0');
  });

  test('a third of a bottle three times, sold and returned, ends at the start', () async {
    final shop = _Shop();
    await shop.compose(_shirt, 0, {_syrup: ('1', 'third')});
    final syrup = shop.held(_syrup);
    final each = [for (var i = 0; i < 3; i++) await shop.ring('e$i', [_line(_shirt, '1')])];
    expect(shop.held(_syrup), isNot(syrup));
    for (final (i, receipt) in each.indexed) {
      await shop.bringBack('e$i', receipt, '1');
    }
    expect(shop.held(_syrup), syrup);
  });

  test('every stock door refuses the set, and a plain item passes', () async {
    final shop = _Shop();
    final core = shop.ledger.core;
    StockLineDraft line(String item) =>
        StockLineDraft(itemId: item, quantity: '1', fromLocationId: _main, toLocationId: 'demo-place-shelf');
    expect(() => core.transferInSite([line(_set)]), _notStocked);
    expect(() => core.load('demo-place-branch', [line(_set)]), _notStocked);
    expect(() => core.takeOut(StockTakeOutReason.consumption, [line(_set)]), _notStocked);
    expect(
      () => StockReversalBook(core).recordCount(
          (countId: 'n', itemId: _set, locationId: _main, observed: '1', requestId: 'n', variantId: null, lotId: null, reason: 'counted', reasonCode: null), author: 'owner'),
      _notStocked,
    );
    core.transferInSite([line(_mugs)]);
    expect(shop.held(_mugs), '35');
  });

  test('the opening stock and a delivery taken in refuse the set', () async {
    final shop = _Shop();
    final operations = DemoStockOperations(shop.ledger, config: shop.config, tags: DemoStockTags(), mayOpen: () => true);
    await expectLater(
      operations.openStock(demoFirstSpaceId, [const StockOpeningLine(itemId: _set, quantity: '1', toLocationId: _main)], 'open',
          openingPlaceId: DemoStockPlace.opening),
      _notStocked,
    );
    final suppliers = FakeSupplierRepository();
    final sup = await suppliers.save(demoFirstSpaceId, const SupplierDraft(name: 'Alpha'));
    final repo = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => shop.today);
    final order = await repo.save(demoFirstSpaceId, 'seed', PurchaseOrderDraft(supplierId: sup, lines: const [
      PurchaseOrderLineDraft(serviceId: _mugs, description: 'Mugs', quantity: 1, unit: 'piece', unitPriceCents: 300),
      PurchaseOrderLineDraft(serviceId: _set, description: 'Coffee set', quantity: 1, unit: 'piece', unitPriceCents: 300),
    ]));
    final sent = await repo.markSent(demoFirstSpaceId, order.id, order.revision, 'sent');
    final mugs = shop.held(_mugs);
    await expectLater(
      DemoStockReceivingCommands(demoFirstSpaceId, repo, shop.config, shop.ledger).recordAndPutAway(
        demoFirstSpaceId,
        DeliveryDraft(orderId: order.id, orderRevision: sent.revision, receivedOn: '2026-11-01',
            lines: const [(lineNo: 1, quantity: '1'), (lineNo: 2, quantity: '1')]),
        const [
          PutAwayAllocation(lineNo: 1, quantity: '1', locationId: _main),
          PutAwayAllocation(lineNo: 2, quantity: '1', locationId: _main),
        ],
        'take-in',
      ),
      _notStocked,
    );
    expect(shop.held(_mugs), mugs, reason: 'both lines or neither');
  });

  test('a delivery takes the components from its place, and says the set was handed over', () async {
    final shop = _Shop();
    final tags = DemoStockTags();
    final store = DemoDeliveryStore(shop.ledger, tags, DemoStockExpiry(() => shop.today, tags), (_) async => null);
    final mugs = shop.held(_mugs);
    const lines = [(lineId: 'l1', itemId: _set, unit: 'piece', variantId: null, named: <String>[])];
    Future<Map<String, List<DeliveredGoods>>> take(String quantity) => store.take('d-$quantity', lines, {'l1': _q(quantity)},
        extras: const DeliveryExtras(), today: shop.today, causes: {'goods_delivery': 'd-$quantity'});
    await expectLater(take('20'), throwsA(isA<PostgrestException>().having(namedComponentOf, 'component', shop.ledger.nameOf(_mugs))));
    expect(shop.held(_mugs), mugs);
    final left = await take('2');
    expect([for (final g in left['l1']!) (g.quantity.text, g.unit)], [('2', 'piece')]);
    expect(shop.held(_mugs), (_q(mugs) - _q('4')).text);
  });

  test('a plain item sells and comes back as before', () async {
    final shop = _Shop();
    final mugs = shop.held(_mugs);
    final receipt = await shop.ring('f', [_line(_mugs, '3')]);
    expect(shop.held(_mugs), (_q(mugs) - _q('3')).text);
    await shop.bringBack('f', receipt, '3');
    expect(shop.held(_mugs), mugs);
  });

  test('a credited invoice brings each component back by the same share, and the last credit the rest', () async {
    final shop = _Shop();
    final (mugs, beans) = (shop.held(_mugs), shop.held(_beans));
    await shop.compose(_set, 1, {_mugs: ('0.333333', 'piece'), _beans: ('0.1', 'kg')});
    await shop.ledger.sellOnInvoice('inv', [(n: 1, itemId: _set, quantity: _q('3'))]);
    expect(shop.held(_beans), (_q(beans) - _q('0.3')).text);
    Future<void> credit(String id) =>
        shop.ledger.returnOnCredit(id, [
          (lineId: 'l', itemId: _set, quantity: _q('1'), asked: _q('1'), invoiced: _q('3')),
        ], soldOn: 'inv');
    await credit('c1');
    expect(shop.held(_beans), (_q(beans) - _q('0.2')).text);
    await credit('c2');
    await credit('c3');
    expect((shop.held(_mugs), shop.held(_beans)), (mugs, beans));
    await credit('c4');
    expect((shop.held(_mugs), shop.held(_beans)), (mugs, beans), reason: 'nothing is left to give back');
  });

  test('what was sold before it was composed comes back as itself', () async {
    final shop = _Shop();
    final item = shop.ledger.itemOf(_shirt)!;
    shop.ledger.core.book(DemoStockPost(item: item, quantity: _q('2'), from: 'demo-place-supplier', to: _main, reason: 'receipt'));
    await shop.ledger.sellOnInvoice('old', [(n: 1, itemId: _shirt, quantity: _q('2'))]);
    await shop.compose(_shirt, 0, {_syrup: ('1', 'third')});
    final syrup = shop.held(_syrup);
    await shop.ledger.returnOnCredit('back', [
      (lineId: 'l', itemId: _shirt, quantity: _q('2'), asked: _q('2'), invoiced: _q('2')),
    ], soldOn: 'old');
    expect((shop.held(_shirt), shop.held(_syrup)), ('2', syrup));
  });

  test('the composition of the day counts, and a movement keeps the revision it came from', () async {
    final shop = _Shop();
    final day = shop.today;
    shop.today = day.add(const Duration(days: 2));
    await shop.compose(_set, 1, {_beans: ('1', 'kg')});
    expect(shop.made.partsOf(_set, _q('1'), day).parts.map((p) => p.itemId), [_beans, _mugs]);
    expect(shop.made.partsOf(_set, _q('1'), shop.today).parts.map((p) => p.itemId), [_beans]);
    shop.today = day;
    await shop.ledger.sellOnInvoice('one', [(n: 1, itemId: _set, quantity: _q('1'))]);
    shop.today = day.add(const Duration(days: 2));
    await shop.ledger.sellOnInvoice('two', [(n: 1, itemId: _set, quantity: _q('1'))]);
    Set<int?> revisions(String invoice) => {
      for (final m in shop.ledger.movements)
        if (m.causes['invoice'] == invoice) shop.ledger.sold.revisionOf(m.id),
    };
    expect(revisions('one'), {1});
    expect(revisions('two'), {2});
  });

  test('a component in lots leaves first expiring first, one past its day never', () async {
    final shop = _Shop();
    await shop.compose(_shirt, 0, {_syrup: ('1', 'l')});
    final syrup = shop.ledger.itemOf(_syrup)!;
    final loose = shop.ledger.balance(_syrup, _main);
    shop.ledger.core.book(DemoStockPost(item: syrup, quantity: loose, from: _main, to: 'demo-place-customer', reason: 'sale'));
    for (final code in ['OLD', 'LATE', 'SOON']) {
      shop.ledger.core.book(DemoStockPost(item: syrup, quantity: _q('1'), from: 'demo-place-supplier', to: _main,
          reason: 'receipt', lotId: 'lot-$code', lotCode: code));
    }
    shop.ledger.expiryOf = (_, code) => shop.today.add(Duration(days: switch (code) { 'OLD' => -1, 'SOON' => 3, _ => 30 }));
    String lot(String code) => shop.ledger.balance(_syrup, _main, lotId: 'lot-$code').text;
    final receipt = await shop.ring('g', [_line(_shirt, '1')]);
    expect((lot('OLD'), lot('SOON'), lot('LATE')), ('1', '0', '1'));
    await expectLater(
      shop.ring('h', [_line(_shirt, '2')]),
      throwsA(isA<PostgrestException>()
          .having((e) => e.code, 'code', DkCode.dkg03)
          .having(namedComponentOf, 'component', syrup.name)
          .having((e) => jsonDecode('${e.details}'), 'facts',
              {'scope': 'lots', 'reason': 'expired', 'item_id': _syrup, 'asked': '2', 'held': '1', 'expired': '1'})),
    );
    await shop.bringBack('g', receipt, '1');
    expect(lot('SOON'), '1', reason: 'it comes back into its own lot');
  });

  test('the till key says how many can be made, and nothing when that cannot be said', () async {
    final shop = _Shop();
    final groups = DemoItemGroups(demoFirstSpaceId, shop.config, () => shop.today);
    Future<String?> key(Future<int?> Function(String)? enough) async =>
        (await DemoTillStock(shop.ledger, groups, enoughFor: enough).stockOnKeys(demoFirstSpaceId))[_set];

    expect(await key(shop.made.enoughFor), '23', reason: '46 mugs in the shop and on its shelf, two a set');
    expect(await key((_) async => null), isNull);
  });

  testWidgets('a key without a count shows its name and no 0', (tester) async {
    Widget key(String? count) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => tillKeyLabel(context, TillKey(id: _set, name: 'Coffee set', unit: 'piece', inStock: count)),
            ),
          ),
        );
    await tester.pumpWidget(key('23'));
    await tester.pump();
    expect(find.byKey(const ValueKey('till-key-stock-$_set')), findsOneWidget);
    await tester.pumpWidget(key(null));
    await tester.pump();
    expect(find.text('Coffee set'), findsOneWidget);
    expect(find.byKey(const ValueKey('till-key-stock-$_set')), findsNothing);
    expect(find.textContaining('0'), findsNothing);
  });

  test('an item made of others is goods, never a service, though it counts nothing', () async {
    ServiceItem item(String id, {required bool goods}) =>
        ServiceItem(id: id, workspaceId: 'ws', name: id, priceCents: 900, active: true, stockable: goods);
    final offered = await ServiceItemCatalogue((_) async => [item('set', goods: true), item('print', goods: false)]).services('ws');
    expect([for (final s in offered) s.id], ['print']);
  });
}
