// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods that cross a border in the Demo, through the pages: what is missing is said before an order is confirmed, what a
// person supplies is kept where it belongs, and no document the Demo starts with is stopped by the rule.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_goods_abroad.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/country_lookup.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';
const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

/// The Demo with one more customer in [country] who has an address in Berlin.
class _Bench {
  _Bench({String country = 'FR'}) {
    customers
      ..seed(_ws, BillingParty(
        subjectId: _customer, revision: 1,
        draft: BillingPartyDraft(company: 'Quai Nord', street: '1 quai', city: 'Pezenas', countryCode: country),
      ))
      ..addresses.seed(_ws, const CustomerAddress(
        id: 'a-berlin', subjectId: _customer,
        draft: CustomerAddressDraft(label: 'Berlin', street: 'Hafenweg 3', city: 'Berlin', countryCode: 'DE'),
      ));
  }

  static const _customer = 'c-quai';
  final fixture = DemoFixture.build();
  late final customers = fixture.stores.home.billingCustomers;
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// A draft order of [subject] for goods, delivered to the address [to] or handed over at the counter.
  Future<OrderSaved> order({String subject = _customer, String? to}) => orders.saveDraft(
    _ws,
    input: OrderDraftInput(
      subjectId: subject,
      lines: const [_mugs],
      header: CustomerOrderHeader({
        'delivery_mode': to == null ? 'counter' : 'delivered',
        if (to != null) 'addresses': {'delivery': {'address_id': to}},
      }),
    ),
  );

  Future<void> open(WidgetTester tester, String orderId) async {
    await tester.binding.setSurfaceSize(const Size(900, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester, CustomerOrderScreen(orderId: orderId), overrides: demoOverrides(fixture));
    await tester.pumpAndSettle();
  }

  /// The free invoice of goods for the customer, saved as a draft in a Demo where nothing else was opened.
  Future<({StandaloneInvoiceCommands commands, StandaloneSaved saved})> freeInvoice() async {
    final commands = fixture.space(DemoSpaceKey.home).money.standaloneInvoiceCommands;
    final saved = await commands.saveDraft(
      workspaceId: _ws,
      draft: StandaloneDraft(
        subjectMemberId: _customer,
        serviceDate: fixture.seededAt,
        dueOn: fixture.seededAt.add(const Duration(days: 30)),
        lines: const [_mugs],
      ),
    );
    return (commands: commands, saved: saved);
  }

  Future<OrderConfirmed> confirm(OrderSaved o) =>
      orders.confirm(_ws, o.orderId, revision: o.revision, version: o.version);
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The refusal that names [fact].
Matcher _refuses(String fact) => throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', contains(fact)));

void main() {
  testWidgets('goods of a home customer that go abroad wait until somebody says that the home VAT is right', (tester) async {
    final bench = _Bench();
    final order = await bench.order(to: 'a-berlin');
    await expectLater(bench.confirm(order), _refuses('line_1_goods_home_vat'));
    await bench.open(tester, order.orderId);
    expect(_key('goods-abroad-title'), findsOneWidget);
    await tester.tap(_key('goods-abroad-home-vat-FR-DE'));
    await tester.pumpAndSettle();
    await tester.tap(_key('goods-abroad-sender'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A carrier we ordered').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: _key('goods-abroad-reason'), matching: find.byType(EditableText)), 'Fair in Berlin');
    await tester.tap(_key('goods-abroad-home-vat-submit'));
    await tester.pumpAndSettle();
    expect(_key('goods-abroad-home-vat-FR-DE'), findsNothing);
    expect(find.textContaining('Fair in Berlin'), findsOneWidget);
    await bench.confirm(order);
    expect((await bench.orders.orderById(_ws, order.orderId)).status, OrderStatus.confirmed);
  });

  testWidgets('a customer without a country is asked once, and the next order does not ask', (tester) async {
    final bench = _Bench(country: '');
    final first = await bench.order();
    await expectLater(bench.confirm(first), _refuses('goods_customer_country'));
    await bench.open(tester, first.orderId);
    await tester.tap(_key('goods-abroad-customer-country'));
    await tester.pumpAndSettle();
    await pickInCountryLookup(tester, const ValueKey('goods-abroad-country'), 'France', 'FR');
    await tester.tap(_key('goods-abroad-country-submit'));
    await tester.pumpAndSettle();
    expect(_key('goods-abroad'), findsNothing);
    expect(bench.customers.of(_ws).last.draft.countryCode, 'FR');
    await bench.confirm(first);
    await bench.confirm(await bench.order());
  });

  testWidgets('a person with an own profile is not changed by the business and adds the country themselves', (tester) async {
    final bench = _Bench();
    final billed = {for (final c in bench.customers.of(_ws)) c.subjectId};
    final profiles = bench.fixture.profiles.profiles;
    final person = bench.fixture.workspaces.otherMembers.lastWhere(
      (m) => !m.isManaged && m.workspaceId == _ws && !billed.contains(m.id) && profiles.any((p) => p.id == m.userId),
    );
    final at = profiles.indexWhere((p) => p.id == person.userId);
    profiles[at] = profiles[at].copyWith(countryCode: '');
    final order = await bench.order(subject: person.id);
    await bench.open(tester, order.orderId);
    expect(_key('goods-abroad-person-adds'), findsOneWidget);
    expect(_key('goods-abroad-customer-country'), findsNothing);
    await expectLater(
      demoGoodsAbroadOf(bench.fixture, DemoSpaceKey.home)
          .giveCountry((workspaceId: _ws, subjectId: person.id, isOrder: true, id: order.orderId), 'FR'),
      throwsA(anything),
    );
    expect(profiles[at].countryCode, '');
  });

  testWidgets('goods for a customer abroad are refused as on the server', (tester) async {
    final bench = _Bench(country: 'DE');
    await expectLater(bench.confirm(await bench.order()), _refuses('line_1_goods_cross_border'));
  });

  for (final (country, fact) in const [('', 'goods_customer_country'), ('DE', 'line_1_goods_cross_border')]) {
    test('a free invoice of goods asks about its customer in "$country" whatever was opened before', () async {
      final (:commands, :saved) = await _Bench(country: country).freeInvoice();
      final preview = await commands.preview(workspaceId: _ws, draftId: saved.draftId, revision: saved.revision);
      expect(preview.missing, contains(fact));
      await expectLater(
        commands.issue(workspaceId: _ws, draftId: saved.draftId, revision: saved.revision, requestId: 'free'),
        throwsA(isA<PostgrestException>().having((e) => '${e.details}', 'details', contains(fact))),
      );
    });
  }

  test('what was said on a quote holds for its order', () async {
    final bench = _Bench();
    final orders = bench.orders, quotes = bench.fixture.stores.home.customerQuotes;
    final saved = await quotes.saveDraft(
      _ws,
      input: QuoteDraftInput(
        subjectId: _Bench._customer,
        lines: const [_mugs],
        header: QuoteHeader(
          handover: DocumentHandover.of(const {'delivery_mode': 'delivered', 'addresses': {'delivery': {'address_id': 'a-berlin'}}}),
        ),
      ),
    );
    Future<void> send() => quotes.send(_ws, saved.quoteId, revision: saved.revision, version: saved.version);
    await expectLater(send(), throwsA(isA<QuoteRefusal>().having((r) => r.missing, 'missing', contains('line_1_goods_home_vat'))));
    await demoGoodsAbroadOf(bench.fixture, DemoSpaceKey.home).sayHomeVat(
      (workspaceId: _ws, subjectId: _Bench._customer, isOrder: false, id: saved.quoteId),
      from: 'FR', to: 'DE', sender: GoodsSender.business, reason: 'Said on the quote',
    );
    await send();
    await quotes.recordDecision(_ws, saved.quoteId, QuoteDecisionInput(
      accepted: true, revision: saved.revision, decidedOn: DateUtils.dateOnly(bench.fixture.seededAt), source: 'verbal',
    ));
    final order = await orders.orderById(_ws, (await orders.fromQuote(_ws, saved.quoteId)).orderId);
    expect(order.revisions.last.goodsAbroad!.said.single.reason, 'Said on the quote');
    await orders.confirm(_ws, order.id, revision: order.revisions.last.revision, version: order.revisions.last.draftVersion);
    expect((await orders.orderById(_ws, order.id)).status, OrderStatus.confirmed);
  });

  test('no quote and no order the Demo starts with is stopped', () async {
    final fixture = DemoFixture.build();
    final stopped = <String>[];
    var goods = 0;
    for (final key in DemoSpaceKey.values) {
      final orders = demoCustomerOrders(fixture, key);
      for (final o in (await orders.orders(key.id)).orders) {
        for (final r in o.revisions) {
          if (r.goodsAbroad != null) goods++;
          if (r.goodsAbroad case final GoodsAbroad a when !a.ok) {
            stopped.add('${key.name} order ${o.reference ?? o.id} ${o.subjectId} ${{for (final l in a.lines) '${l.from}-${l.to} ${l.answer.word}'}}');
          }
        }
      }
      for (final q in (await fixture.stores.at(key).customerQuotes.quotes(key.id))) {
        for (final r in q.revisions) {
          if (r.goodsAbroad != null) goods++;
          if (r.goodsAbroad case final GoodsAbroad a when !a.ok) {
            stopped.add('${key.name} quote ${q.reference} ${q.subjectId} ${{for (final l in a.lines) '${l.from}-${l.to} ${l.answer.word}'}}');
          }
        }
      }
    }
    expect(goods, greaterThan(2));
    expect(stopped, isEmpty);
  });
}
