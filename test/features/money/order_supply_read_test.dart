// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an order still needs, as the app reads it from the server and as the Demo answers it: the figures of each line,
// the offers only where the answer has them, nothing from a server that does not know the question, every other failure
// thrown, and the article that was chosen sent with the purchase draft.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_order_supply.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_reorder.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/stock/data/supabase_stock_reorder.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

const _beans = 'demo-item-beans';
ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// A line of the server's answer: 12 mugs, 4 there, 3 on their way, 5 needed, of which 2 stand in a draft.
Map<String, Object?> _line([Map<String, Object?> over = const {}]) => {
  'line_id': 'l-1',
  'item_id': 'mug',
  'variant_id': null,
  'unit': 'piece',
  'left': '12',
  'available': '4',
  'on_order': '3',
  'expected_on': '2026-12-30',
  'needed': '5',
  'in_drafts': '2',
  'unread': false,
  ...over,
};

/// An offer of the server's answer.
Map<String, Object?> _offer([Map<String, Object?> over = const {}]) => {
  'mapping_id': 'm-1',
  'supplier_id': 's-1',
  'supplier_name': 'Supplier A',
  'article_ref': 'MUG-1',
  'preferred': true,
  'quantity': '5',
  'purchase_unit': 'piece',
  'unit_price_cents': 2500,
  'total_cents': 12500,
  'currency': 'EUR',
  'arrives_on': '2026-12-26',
  'days_late': -2,
  ...over,
};

/// A client whose server answers every call with [body] at [status]; the calls land in [sent].
SupabaseClient _server(Object? body, {int status = 200, List<({String path, Object? body})>? sent}) => SupabaseClient(
  'http://localhost',
  'anon',
  httpClient: MockClient((request) async {
    sent?.add((path: request.url.path, body: jsonDecode(request.body)));
    return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request);
  }),
);

/// What the app reads when the server answers [body].
Future<OrderSupply?> _read(Object? body, {int status = 200, List<({String path, Object? body})>? sent}) =>
    SupabaseCustomerOrderRepository(_server(body, status: status, sent: sent)).supply('ws-1', 'o-1');

/// The reference business of the Demo with its articles, ledger, purchase orders and promises, as its stock kit has them.
class _Business {
  final fixture = DemoFixture.build(now: DateTime(2026, 12, 16, 10));
  final DemoSpaceKey key = DemoSpaceKey.home;
  late final orders = demoCustomerOrders(fixture, key);
  late final config = DemoStockConfigCommands(key.id)..purchasing = fixture.stores.at(key).buying.suppliers;
  late final ledger = DemoStockLedger(key.id, config);
  late final purchases = fixture.stores.at(key).orders;

  /// What else was promised, beside the order asked about.
  List<DemoPromisedLine> promises = [];
  late final supplies = DemoOrderSupply(ledger, config, reorder, purchases, () async => promises, () => fixture.seededAt);
  late final reorder = DemoStockReorder(key.id, ledger, config, orders: purchases, promised: () async => promises);

  /// What [needs] of beans lack, for someone who [buys].
  Future<List<OrderSupplyLine>> beans(List<String> needs, {bool buys = true, bool promised = false, String unit = 'kg'}) async =>
      (await supplies.of('o', [
        for (final (i, q) in needs.indexed)
          (lineId: '$i', itemId: _beans, variantId: null, unit: unit, left: _q(q), wantedOn: DateTime(2026, 12, 18)),
      ], promised: promised, buys: buys)).lines;
}

/// The figures of [l] in words.
String _figures(OrderSupplyLine l) => '${l.left.text} = ${l.available?.text} + ${l.onOrder?.text} + ${l.needed?.text}';

void main() {
  group('the answer of the server', () {
    test('a full answer is read: the figures, the day, and what the offer costs and when it comes', () async {
      final sent = <({String path, Object? body})>[];
      final supply = (await _read({
        'order_id': 'o-1',
        'draft_id': 'p-7',
        'lines': [
          _line({'offers': [_offer(), _offer({'unit_price_cents': null, 'total_cents': null, 'currency': null, 'arrives_on': null, 'days_late': null})]}),
        ],
      }, sent: sent))!;
      expect(sent.single.path, '/rest/v1/rpc/order_supply_v1');
      expect(sent.single.body, {'p_workspace_id': 'ws-1', 'p_order_id': 'o-1'});
      final line = supply.lines.single;
      expect((_figures(line), line.unit, line.expectedOn, line.unread, supply.lacks), ('12 = 4 + 3 + 5', 'piece', DateTime(2026, 12, 30), false, true));
      expect((line.inDrafts?.text, line.toOrder.text, supply.draftId), ('2', '3', 'p-7'));
      final [offer, unknown] = line.offers!;
      expect((offer.mappingId, offer.supplierName, offer.preferred, offer.quantity.text), ('m-1', 'Supplier A', true, '5'));
      expect((offer.unitPriceCents, offer.totalCents, offer.currency, offer.arrivesOn, offer.daysLate), (2500, 12500, 'EUR', DateTime(2026, 12, 26), -2));
      expect((unknown.unitPriceCents, unknown.totalCents, unknown.currency, unknown.arrivesOn, unknown.daysLate), (null, null, null, null, null));
    });

    test('without offers there are none, which is not the same as an item nobody sells', () async {
      final supply = (await _read({'order_id': 'o-1', 'lines': [_line(), _line({'offers': <Object?>[]})]}))!;
      expect(supply.lines.first.offers, isNull);
      expect(supply.lines.last.offers, isEmpty);
    });

    test('a line whose unit cannot be read tells what is left and nothing else', () async {
      final supply = (await _read({
        'order_id': 'o-1',
        'lines': [_line({'unit': 'crate', 'left': '2', 'available': null, 'on_order': null, 'expected_on': null, 'needed': null, 'in_drafts': null, 'unread': true})],
      }))!;
      expect((_figures(supply.lines.single), supply.lines.single.unread, supply.lacks), ('2 = null + null + null', true, false));
      expect((supply.lines.single.inDrafts, supply.lines.single.toOrder, supply.draftId), (null, ExactQuantity.zero, null));
    });

    test('no answer, and a server that does not know the question, say nothing', () async {
      expect(await _read(null), isNull);
      expect(await _read({'code': PgCode.pgrstFunctionNotFound, 'message': 'no function'}, status: 404), isNull);
    });

    test('a refusal and any other failure are thrown', () async {
      await expectLater(
        _read({'code': DkCode.dkn01, 'message': 'no'}, status: 400),
        throwsA(isA<OrderRefusal>().having((r) => r.kind, 'kind', OrderRefusalKind.notAllowed)),
      );
      await expectLater(_read({'code': PgCode.queryCanceled, 'message': 'too slow'}, status: 500), throwsA(isA<PostgrestException>()));
    });

    test('the purchase draft names the article only when one was chosen', () async {
      Future<Object?> sentFor(String? mapping) async {
        final sent = <({String path, Object? body})>[];
        await SupabaseStockReorder(_server({'id': 'p-1', 'number': '1', 'without_price': 0}, sent: sent)).createDraft(
          'ws-1',
          supplierId: 's-1',
          lines: [ReplenishmentLine(pointId: '', itemId: 'mug', itemName: 'Mug', siteCode: '', unit: 'piece', quantity: _q('8'), mappingId: mapping)],
          requestId: 'r-1',
        );
        return (sent.single.body! as Map)['p_lines'];
      }

      expect(await sentFor(null), [{'item_id': 'mug', 'variant_id': null, 'quantity': '8'}]);
      expect(await sentFor('m-2'), [{'item_id': 'mug', 'variant_id': null, 'quantity': '8', 'mapping_id': 'm-2'}]);
    });
  });

  group('the Demo', () {
    late _Business b;
    setUp(() => b = _Business());

    test('its order of coffee lacks goods: the figures add up and the article is offered a day late', () async {
      b.orders.supplyOf = (id, needs, {required promised}) => b.supplies.of(id, needs, promised: false, buys: true);
      final all = (await b.orders.orders(b.key.id)).orders;
      final lacking = [
        for (final o in all)
          if (await b.orders.supply(b.key.id, o.id) case final supply? when supply.lacks) supply,
      ];
      final line = lacking.single.lines.single;
      expect(_figures(line), '40 = 12.5 + 16 + 11.5');
      expect(line.available! + line.onOrder! + line.needed!, line.left);
      final offer = line.offers!.single;
      expect((offer.quantity.text, offer.purchaseUnit, offer.totalCents, offer.currency, offer.daysLate), ('15', 'kg', 24750, 'EUR', 1));
    });

    test('whoever opens the order in the Demo reads the same, its own promise not counted against it', () async {
      final container = ProviderContainer(overrides: demoOverrides(b.fixture))
        ..listen(currentWorkspaceProvider, (_, _) {})
        ..listen(customerOrderRepositoryProvider, (_, _) {});
      addTearDown(container.dispose);
      await container.read(currentWorkspaceProvider.future);
      // what the person may do is known once their membership is
      container.listen(myPermissionsProvider, (_, _) {});
      await container.read(myMemberProvider.future);
      await container.pump();
      final repository = container.read(customerOrderRepositoryProvider);
      // the draft that came from the customer's own server asks for other goods
      final coffee = (await repository.orders(b.key.id)).orders
          .firstWhere((o) => o.subjectId == 'demo-customer-lumi' && o.status == OrderStatus.confirmed);
      final line = (await repository.supply(b.key.id, coffee.id))!.lines.single;
      expect(_figures(line), '40 = 12.5 + 16 + 11.5');
      expect(line.offers!.single.quantity.text, '15');
    });

    test('lines share what is there, and what was promised to others comes off the shelf, then off what is on its way', () async {
      expect((await b.beans(['10', '20', '5'])).map(_figures), ['10 = 10 + 0 + 0', '20 = 2.5 + 16 + 1.5', '5 = 0 + 0 + 5']);
      b.promises = [(itemId: _beans, unit: 'kg', left: _q('20'))];
      expect((await b.beans(['10'])).map(_figures), ['10 = 0 + 8.5 + 1.5']);
      // the promise is this very order's own
      expect((await b.beans(['20'], promised: true)).map(_figures), ['20 = 12.5 + 7.5 + 0']);
    });

    test('what stands in a purchase draft is told, shared by the lines and offered no more; two drafts name none', () async {
      expect((await b.beans(['40'])).single.inDrafts?.text, '0');
      Future<String> draft(String quantity, String request) async => (await b.reorder.createDraft(
        b.key.id,
        supplierId: (await b.beans(['40'])).single.offers!.single.supplierId,
        lines: [ReplenishmentLine(pointId: '', itemId: _beans, itemName: 'Beans', siteCode: '', unit: 'kg', quantity: _q(quantity))],
        requestId: request,
      )).orderId!;
      Future<OrderSupply> asked(List<String> needs) => b.supplies.of('o', [
        for (final (i, q) in needs.indexed)
          (lineId: '$i', itemId: _beans, variantId: null, unit: 'kg', left: _q(q), wantedOn: null),
      ], promised: false, buys: true);

      final first = await draft('5', 'r-1');
      final held = b.purchases.orders.last.lines.single.ordered;
      final part = await asked(['80']);
      expect((_figures(part.lines.single), part.lines.single.inDrafts, part.draftId), ('80 = 12.5 + 16 + 51.5', held, first));
      expect(part.lines.single.toOrder, _q('51.5') - held);
      expect(part.lines.single.offers!.single.quantity >= part.lines.single.toOrder, isTrue);
      final shared = await asked(['30', '40']);
      expect([for (final l in shared.lines) l.inDrafts!.text], ['1.5', (held - _q('1.5')).text]);
      expect((shared.lines.first.offers, shared.lines.first.lacks), (null, true));
      // enough on the shelf: the draft is not of this order
      expect((await asked(['10'])).draftId, isNull);
      await draft('5', 'r-2');
      expect((await asked(['80'])).draftId, isNull);
    });

    test('a unit that cannot be read, a reader who may not buy, an order without goods', () async {
      final unread = (await b.beans(['2'], unit: 'pallet')).single;
      expect((unread.unread, unread.unit, unread.left.text), (true, 'pallet', '2'));
      expect((await b.beans(['40'], buys: false)).single.offers, isNull);
      b.orders.supplyOf = (id, needs, {required promised}) => b.supplies.of(id, needs, promised: promised, buys: true);
      final workshop = (await b.orders.orders(b.key.id)).orders.firstWhere((o) => o.status == OrderStatus.draft);
      expect(await b.orders.supply(b.key.id, workshop.id), isNull);
      await expectLater(b.orders.supply('another', workshop.id), throwsA(isA<OrderRefusal>()));
    });

    test('its purchase draft takes the article that was chosen, once per request, and refuses one of another item', () async {
      final mugs = (await b.config.mappings(b.key.id)).firstWhere((m) => m.itemId == 'demo-item-mugs');
      Future<ReplenishmentDraft> draft(String item, String request, String? mapping) => b.reorder.createDraft(
        b.key.id,
        supplierId: mugs.supplierId,
        lines: [ReplenishmentLine(pointId: '', itemId: item, itemName: 'Mugs', siteCode: '', unit: 'box', quantity: _q('2'), mappingId: mapping)],
        requestId: request,
      );
      final before = b.purchases.orders.length;
      await draft('demo-item-mugs', 'r-1', mugs.id);
      await draft('demo-item-mugs', 'r-1', mugs.id);
      expect(b.purchases.orders, hasLength(before + 1));
      expect((b.purchases.orders.last.lines.single.serviceId, b.purchases.orders.last.lines.single.unit), ('demo-item-mugs', 'box'));
      await expectLater(draft('demo-item-mugs', 'r-2', null), throwsA(isA<StockConfigRefused>()));
      await expectLater(draft(_beans, 'r-3', mugs.id), throwsA(isA<StockConfigRefused>()));
    });
  });
}
