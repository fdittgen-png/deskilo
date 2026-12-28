// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person sees of goods sold to another country on a quote and an order: that they are without VAT and why, each fact that
// is missing with the way to fill it in, and why a sale is refused.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/navigation/routes.dart' show Routes, customerQuery, newQuoteId;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/free_invoice_goods_notice.dart';
import 'package:deskilo/features/money/presentation/widgets/goods_abroad_notice.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1', _customer = 'c-berlin';

const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// The Demo with a business in Germany as a customer, whose VAT number is [vatId].
class _Bench {
  _Bench({String vatId = 'DE100000017', String capacity = 'business', String seller = 'FR', String regime = 'vat_registered'}) {
    final at = fixture.workspaces.workspaces.indexWhere((w) => w.id == _ws);
    fixture.workspaces.workspaces[at] = fixture.workspaces.workspaces[at].copyWith(
      countryCode: seller, postalCode: '34120', vatRegime: regime,
    );
    fixture.stores.home.billingCustomers.seed(_ws, BillingParty(
      subjectId: _customer, revision: 1, capacity: capacity,
      draft: BillingPartyDraft(
        company: 'Kunde GmbH', street: 'Hauptstr. 1', postalCode: '10115', city: 'Berlin', countryCode: 'DE', vatId: vatId,
      ),
    ));
  }

  final fixture = DemoFixture.build();
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// Saves an order for mugs that go to the customer, with [way] saying who sends them.
  Future<String> order({
    Map<String, Object?>? way = const {'sender': 'business'},
    Map<String, Object?> address = const {'source': 'customer'},
    String mode = 'delivered',
  }) async =>
      (await orders.saveDraft(_ws, input: OrderDraftInput(
        subjectId: _customer,
        lines: const [_mugs],
        header: CustomerOrderHeader({
          'delivery_mode': mode,
          if (mode == 'delivered') 'addresses': {'delivery': address},
          'goods_way': ?way,
        }),
      ))).orderId;

  /// Opens [page].
  Future<void> open(WidgetTester tester, Widget page) async {
    await tester.binding.setSurfaceSize(const Size(1000, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('start')),
        GoRoute(path: '/page', builder: (_, _) => page),
        GoRoute(
          path: Routes.moneyCustomers,
          builder: (_, s) => Text('customer ${s.uri.queryParameters[customerQuery]}'),
        ),
        GoRoute(path: Routes.legalIdentity, builder: (_, _) => const Text('own details')),
        GoRoute(path: '/money/orders/:id/edit', builder: (_, s) => Text('edit ${s.pathParameters['id']}')),
      ],
    );
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router, overrides: demoOverrides(fixture));
    ProviderScope.containerOf(tester.element(find.byType(Router<Object>))).listen(currentWorkspaceProvider, (_, _) {});
    await tester.pumpAndSettle();
    router.go('/page');
    await tester.pumpAndSettle();
  }
}

/// The answer of a server for one line of mugs to [to].
GoodsAbroad _answer(String answer, {List<String>? missing, String to = 'DE', bool may = true, String by = 'business'}) =>
    GoodsAbroad.of({
      'customer_country': to, 'country_by': by, 'country_may': may, 'address_may': may, 'seller_country': 'FR',
      'from_country': 'FR', 'said': const <Object?>[],
      'sale': {'vat_id': 'DE100000017', 'check': answer == 'free_union' ? 'valid' : 'none', 'sender': 'business'},
      'lines': [
        {'no': 1, 'from': 'FR', 'to': to, 'address_id': null, 'answer': answer, 'missing': ?missing},
      ],
    })!;

/// The notice of an order with the answer [a].
Widget _notice(GoodsAbroad a) => Scaffold(
  body: GoodsAbroadNotice(document: (workspaceId: _ws, subjectId: _customer, isOrder: true, id: 'o-1'), answer: a),
);

/// The facts the notice asks for, in their order.
List<String> _asked(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.byType(Text)))
    if (t.key case ValueKey<String>(:final value) when value.startsWith('goods-abroad-ask-')) value.substring(17),
];

/// Taps the control [key] and waits until the page stands still.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.tap(_key(key).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('goods for a business in Germany with every fact are without VAT, and the notice says why', (tester) async {
    await _Bench().open(tester, _notice(_answer('free_union')));
    expect(find.text('These goods can be invoiced'), findsOneWidget);
    expect(find.text('Without VAT: goods for a business in Germany.'), findsOneWidget);
    expect(find.textContaining('DE100000017'), findsOneWidget);
    expect(_asked(tester), isEmpty);
  });

  testWidgets('every missing fact stands in one list, each with its way', (tester) async {
    const missing = ['sender', 'from_postal_code', 'postal_code', 'buyer_capacity', 'buyer_vat_id'];
    await _Bench().open(tester, _notice(_answer('sender', missing: missing)));
    expect(_asked(tester), missing);
    for (final way in ['sender', 'business', 'postal_code', 'buyer_capacity', 'buyer_vat_id']) {
      expect(_key('goods-abroad-do-$way'), findsOneWidget, reason: way);
    }
  });

  for (final (seller, regime, can) in [('FR', 'vat_registered', true), ('ES', 'vat_registered', false), ('FR', 'not_subject', false)]) {
    testWidgets('a free invoice of a $regime business in $seller ${can ? 'names' : 'does not name'} the order', (tester) async {
      await _Bench(seller: seller, regime: regime).open(tester, Scaffold(
        body: FreeInvoiceGoodsNotice(workspaceId: _ws, subjectId: _customer, onAnswered: () {}),
      ));
      expect(_key('goods-abroad-title'), findsOneWidget);
      expect(_key('goods-abroad-order-can'), can ? findsOneWidget : findsNothing);
      expect(find.textContaining('Without VAT:'), findsNothing);
    });
  }

  testWidgets('each way leads to the place of its fact and back', (tester) async {
    final bench = _Bench();
    await bench.open(tester, _notice(_answer('sender', missing: ['sender', 'from_postal_code', 'postal_code'])));
    for (final (way, there) in [('sender', 'edit o-1'), ('business', 'own details')]) {
      await _press(tester, 'goods-abroad-do-$way');
      expect(find.text(there), findsOneWidget, reason: way);
      GoRouter.of(tester.element(find.text(there))).pop();
      await tester.pumpAndSettle();
      expect(_key('goods-abroad-do-$way'), findsOneWidget, reason: way);
    }
    // the customer's own address stands in the form of the record
    await _press(tester, 'goods-abroad-do-postal_code');
    expect(find.byType(BottomSheet).evaluate().isNotEmpty || find.byType(Dialog).evaluate().isNotEmpty, isTrue);
  });

  testWidgets('a postal code given to the saved address frees the order that has a copy without one', (tester) async {
    final bench = _Bench();
    bench.fixture.stores.home.billingCustomers.addresses.seed(_ws, const CustomerAddress(
      id: 'a-shed', subjectId: _customer,
      draft: CustomerAddressDraft(label: 'Shed', street: 'Hafenweg 3', city: 'Berlin', countryCode: 'DE'),
    ));
    final id = await bench.order(address: const {'address_id': 'a-shed'});
    await bench.open(tester, CustomerOrderScreen(orderId: id));
    expect(_asked(tester), ['postal_code', 'vat_check']);
    // a saved address stands on the page of the record
    await _press(tester, 'goods-abroad-do-postal_code');
    expect(find.text('customer $_customer'), findsOneWidget);
    bench.fixture.stores.home.billingCustomers.addresses.seed(_ws, const CustomerAddress(
      id: 'a-shed', subjectId: _customer,
      draft: CustomerAddressDraft(label: 'Shed', street: 'Hafenweg 3', postalCode: '10115', city: 'Berlin', countryCode: 'DE'),
    ));
    GoRouter.of(tester.element(find.text('customer $_customer'))).pop();
    await tester.pumpAndSettle();
    expect(_asked(tester), ['vat_check']);
    await _press(tester, 'goods-abroad-do-check');
    expect(find.text('Without VAT: goods for a business in Germany.'), findsOneWidget);
  });

  testWidgets('who may not change customers reads who can, and a person keeps the own details', (tester) async {
    await _Bench().open(tester, _notice(_answer('buyer_vat_id', missing: ['buyer_vat_id'], may: false)));
    expect(_key('goods-abroad-do-buyer_vat_id'), findsNothing);
    expect(find.text('Somebody who may manage customers can do this.'), findsOneWidget);
    await _Bench().open(tester, _notice(_answer('buyer_vat_id', missing: ['buyer_vat_id'], by: 'person')));
    expect(_key('goods-abroad-do-buyer_vat_id'), findsNothing);
    expect(find.textContaining('in their profile'), findsOneWidget);
  });

  testWidgets('a refused sale says why and what can be done', (tester) async {
    await _Bench().open(tester, _notice(_answer('sender_customer', missing: ['sender_customer'], to: 'US')));
    expect(find.text('These goods cannot be invoiced yet'), findsOneWidget);
    expect(find.textContaining('only when you send them yourself'), findsOneWidget);
    expect(_key('goods-abroad-do-sender'), findsOneWidget);
    expect(_asked(tester), isEmpty);
  });

  testWidgets('a quote without a checked number names exactly that, and with it says that the goods are without VAT', (tester) async {
    final bench = _Bench();
    final saved = await bench.fixture.stores.home.customerQuotes.saveDraft(_ws, input: QuoteDraftInput(
      subjectId: _customer, lines: const [_mugs],
      header: QuoteHeader(handover: DocumentHandover.of(const {
        'delivery_mode': 'delivered', 'addresses': {'delivery': {'source': 'customer'}}, 'goods_way': {'sender': 'business'},
      })),
    ));
    await bench.open(tester, CustomerQuoteScreen(quoteId: saved.quoteId));
    expect(_asked(tester), ['vat_check']);
    expect(find.textContaining('Without VAT:'), findsNothing);
    await _press(tester, 'goods-abroad-do-check');
    expect(_asked(tester), isEmpty);
    expect(find.text('Without VAT: goods for a business in Germany.'), findsOneWidget);
  });

  testWidgets('an order without a checked number names exactly that, and the check done from there frees it', (tester) async {
    final bench = _Bench();
    final id = await bench.order();
    await bench.open(tester, CustomerOrderScreen(orderId: id));
    expect(_asked(tester), ['vat_check']);
    await _press(tester, 'goods-abroad-do-check');
    expect(_asked(tester), isEmpty);
    expect(find.text('Without VAT: goods for a business in Germany.'), findsOneWidget);
  });

  testWidgets('a checking service without an answer keeps the invoice waiting and is asked again', (tester) async {
    final bench = _Bench(vatId: 'DE100000010');
    final id = await bench.order();
    await bench.open(tester, CustomerOrderScreen(orderId: id));
    await _press(tester, 'goods-abroad-do-check');
    expect(_asked(tester), ['vat_check_no_answer']);
    expect(find.text('Check again'), findsOneWidget);
  });

  testWidgets('a new quote asks who sends the goods and promises nothing before it is saved', (tester) async {
    await _Bench().open(tester, const CustomerQuoteEditorScreen(quoteId: newQuoteId, customerId: _customer));
    expect(_key('goods-way-sender'), findsNothing);
    await openLine(tester, 0);
    await _press(tester, 'standalone-line-0-goods');
    await _press(tester, 'line-goods-demo-item-mugs');
    expect(_key('goods-way-sender'), findsOneWidget);
    await _press(tester, 'document-delivery-mode');
    await _press(tester, 'document-delivery-mode-pickup');
    expect(_key('goods-way-to'), findsOneWidget);
    await _press(tester, 'document-delivery-mode');
    await _press(tester, 'document-delivery-mode-delivered');
    expect(_key('goods-way-to'), findsNothing);
    expect(_key('goods-abroad-when-saved'), findsOneWidget);
    expect(find.textContaining('Without VAT:'), findsNothing);
  });

  testWidgets('the form shows the answer to what is saved, and another sender takes it back', (tester) async {
    final bench = _Bench();
    final id = await bench.order();
    await bench.open(tester, CustomerOrderEditorScreen(orderId: id));
    expect(_asked(tester), ['vat_check']);
    await _press(tester, 'goods-way-sender');
    await _press(tester, 'goods-way-sender-carrierBusiness');
    expect(_asked(tester), isEmpty);
    expect(_key('goods-abroad-when-saved'), findsOneWidget);
    await _press(tester, 'order-save-draft');
    final saved = await bench.orders.orderById(_ws, id);
    expect(saved.draftHeader.toWire()['goods_way'], {'sender': 'carrier_business'});
  });

  testWidgets('a term with one sender fills it in and says so; one that does not fit is said at once', (tester) async {
    final bench = _Bench();
    final id = await bench.order(way: null);
    await bench.open(tester, CustomerOrderEditorScreen(orderId: id));
    await _press(tester, 'document-delivery-term');
    await _press(tester, 'document-delivery-term-EXW');
    expect(find.textContaining('Taken from the delivery term EXW'), findsOneWidget);
    await _press(tester, 'goods-way-sender');
    await _press(tester, 'goods-way-sender-business');
    expect(find.textContaining('does not fit the delivery term EXW'), findsOneWidget);
  });

  testWidgets('goods collected in the seller’s country ask for the home VAT, as before', (tester) async {
    final bench = _Bench();
    final id = await bench.order(mode: 'pickup');
    await bench.open(tester, CustomerOrderScreen(orderId: id));
    expect(_key('goods-abroad-home-vat-FR-FR'), findsOneWidget);
  });
}
