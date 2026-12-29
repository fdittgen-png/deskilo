// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which VAT number of the customer a quote or an order is sold with: chosen beside who sends the goods, or by itself, named by
// the notice also while it waits for its check, and that very number is the one that is checked.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/navigation/routes.dart' show Routes, customerQuery;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/vies_check.dart';
import 'package:deskilo/features/money/presentation/orders/order_editor_form.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_editor_form.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/help_symbol.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1', _customer = 'c-berlin';

/// The customer's numbers: the first one of its record, and those of Germany and Austria.
const _first = 'FR12345675001', _german = 'DE100000017', _austrian = 'AT100000114';

const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);
const _advice = StandaloneLine(
  description: 'Advice', quantity: '2', unitCode: 'hour', unitLabel: 'h', unEceCode: 'HUR', unitPrice: '50', supply: 'service',
);

/// How the goods go to the customer, sent by the business.
const _sent = {
  'delivery_mode': 'delivered',
  'addresses': {'delivery': {'source': 'customer'}},
  'goods_way': {'sender': 'business'},
};

Finder _key(String key) => find.byKey(ValueKey(key));

/// The Demo with a French business that sells to one in Germany.
class _Bench {
  _Bench() {
    final all = fixture.workspaces.workspaces, at = all.indexWhere((w) => w.id == _ws);
    all[at] = all[at].copyWith(countryCode: 'FR', postalCode: '34120', vatRegime: 'vat_registered');
    customers.seed(_ws, const BillingParty(
      subjectId: _customer, revision: 1, capacity: 'business',
      draft: BillingPartyDraft(
        company: 'Kunde GmbH', street: 'Hauptstr. 1', postalCode: '10115', city: 'Berlin', countryCode: 'DE', vatId: _first,
      ),
    ));
  }

  final fixture = DemoFixture.build();
  late final customers = fixture.stores.home.billingCustomers;
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// Keeps the number [vatId] for the customer and answers its id.
  Future<String> has(String vatId) async =>
      (await customers.vatNumbers.save(_ws, _customer, vatId)).numbers.firstWhere((n) => n.vatId == vatId).id;

  /// Saves an order for [line] with [more] in its header.
  Future<String> order({StandaloneLine line = _mugs, Map<String, Object?> more = const {}}) async =>
      (await orders.saveDraft(_ws, input: OrderDraftInput(
        subjectId: _customer, lines: [line], header: CustomerOrderHeader({..._sent, ...more}),
      ))).orderId;

  /// The number the order [id] keeps as chosen.
  Future<String?> chosenOf(String id) async => (await orders.orderById(_ws, id)).draftHeader.handover.chosenVatId;

  /// Opens [page].
  Future<void> open(WidgetTester tester, Widget page) async {
    await tester.binding.setSurfaceSize(const Size(1000, 3600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      routes: [
        // the business is read before a form opens, as in the app: a form closes when its business changes
        GoRoute(path: '/', builder: (_, _) => const Text('start')),
        GoRoute(path: '/page', builder: (_, _) => page),
        GoRoute(
          path: Routes.moneyCustomers,
          builder: (context, s) => TextButton(
            key: const ValueKey('back'),
            onPressed: () => context.pop(),
            child: Text('customer ${s.uri.queryParameters[customerQuery]}'),
          ),
        ),
        for (final kind in ['quotes', 'orders'])
          GoRoute(path: '/money/$kind/:id', builder: (_, s) => Text('$kind ${s.pathParameters['id']}')),
      ],
    );
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router, overrides: demoOverrides(fixture));
    ProviderScope.containerOf(tester.element(find.byType(Router<Object>))).listen(currentWorkspaceProvider, (_, _) {});
    await _still(tester);
    router.go('/page');
    await _still(tester);
  }
}

/// Lets every answer arrive and every list open or close.
Future<void> _still(WidgetTester tester) => tester.pumpAndSettle();

/// Taps the control [key] and waits until the page stands still.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.tap(_key(key).last);
  await _still(tester);
}

/// Chooses the entry [name] of the VAT numbers in the form.
Future<void> _choose(WidgetTester tester, String name) async {
  await _press(tester, 'document-vat-id');
  await _press(tester, 'document-vat-id-$name');
}

void main() {
  testWidgets('an order shows the number it is sold with by itself, takes another one, and gives the choice back', (tester) async {
    final bench = _Bench();
    await bench.has(_german);
    await bench.has(_austrian);
    final id = await bench.order();
    await bench.open(tester, CustomerOrderEditorScreen(orderId: id));
    expect(find.text('By itself: $_german'), findsOneWidget);
    expect(helpSymbol('VAT number of the customer', 'user.money.goods-abroad'), findsOneWidget);
    expect(helpSymbol('Who sends the goods', 'user.money.goods-abroad'), findsOneWidget);
    await _choose(tester, _austrian);
    await _press(tester, 'order-save-draft');
    expect(await bench.chosenOf(id), _austrian);

    await bench.open(tester, CustomerOrderEditorScreen(orderId: id));
    expect(find.descendant(of: _key('document-vat-id'), matching: find.text(_austrian)), findsWidgets);
    await _choose(tester, 'itself');
    await _press(tester, 'order-save-draft');
    expect(await bench.chosenOf(id), isNull);
  });

  testWidgets('a quote takes the chosen number too', (tester) async {
    final bench = _Bench();
    await bench.has(_german);
    final quotes = bench.fixture.stores.home.customerQuotes;
    final saved = await quotes.saveDraft(_ws, input: QuoteDraftInput(
      subjectId: _customer, lines: const [_mugs], header: QuoteHeader(handover: DocumentHandover.of(_sent)),
    ));
    await bench.open(tester, CustomerQuoteEditorScreen(quoteId: saved.quoteId));
    await _choose(tester, _first);
    await _press(tester, 'quote-save-draft');
    expect((await quotes.quote(_ws, saved.quoteId)).draft!.header.handover.chosenVatId, _first);
  });

  testWidgets('nothing is asked of a customer with one number, nor for goods that stay in the country', (tester) async {
    final bench = _Bench();
    await bench.open(tester, CustomerOrderEditorScreen(orderId: await bench.order()));
    expect(_key('goods-way-sender'), findsOneWidget);
    expect(_key('document-vat-id'), findsNothing);
    await bench.has(_german);
    final stays = await bench.order(more: const {'delivery_mode': 'pickup', 'addresses': null});
    await bench.open(tester, CustomerOrderEditorScreen(orderId: stays));
    expect(_key('document-vat-id'), findsNothing);
  });

  testWidgets('the notice names the number while it waits for its check, and checks that one', (tester) async {
    final bench = _Bench();
    await bench.has(_german);
    await bench.open(tester, CustomerOrderScreen(orderId: await bench.order()));
    expect(find.text('Sold with the customer’s VAT number $_german.'), findsOneWidget);
    await _press(tester, 'goods-abroad-do-check');
    expect(bench.fixture.viesChecks.of(_customer, _german).status, ViesStatus.valid);
    expect(bench.fixture.viesChecks.of(_customer, _first).status, ViesStatus.none);
    expect(find.text('Without VAT: goods for a business in Germany.'), findsOneWidget);
    // the sentence of the checked number names it already
    expect(find.textContaining(_german), findsOneWidget);
  });

  testWidgets('a number of the seller’s country leads to the record’s page, and the order takes the one added there', (tester) async {
    final bench = _Bench();
    await bench.open(tester, CustomerOrderScreen(orderId: await bench.order()));
    expect(find.text('Sold with the customer’s VAT number $_first.'), findsOneWidget);
    await _press(tester, 'goods-abroad-do-vat_id_home');
    expect(find.text('customer $_customer'), findsOneWidget);
    await bench.has(_german);
    await _press(tester, 'back');
    expect(find.text('Sold with the customer’s VAT number $_german.'), findsOneWidget);
  });

  testWidgets('a chosen number that was removed is seen replaced, and the form asks for another one', (tester) async {
    final bench = _Bench();
    await bench.has(_german);
    final gone = await bench.has(_austrian);
    final id = await bench.order(more: const {'buyer_vat_id': _austrian});
    await bench.customers.vatNumbers.remove(_ws, _customer, gone);
    await bench.open(tester, CustomerOrderScreen(orderId: id));
    expect(find.text('Sold with the customer’s VAT number $_german.'), findsOneWidget);

    await bench.open(tester, CustomerOrderEditorScreen(orderId: id));
    expect(find.text('The customer no longer has the VAT number $_austrian. Choose another one.'), findsOneWidget);
    await _press(tester, 'order-save-draft');
    expect(find.textContaining(RegExp('.+VAT number of the customer')), findsOneWidget);
    await _choose(tester, 'itself');
    await _press(tester, 'order-save-draft');
    expect(await bench.chosenOf(id), isNull);
  });

  testWidgets('a chosen number is shown on a document without goods too, so that it can be taken back', (tester) async {
    final bench = _Bench();
    await bench.has(_german);
    final id = await bench.order(line: _advice, more: const {'buyer_vat_id': _german});
    await bench.open(tester, CustomerOrderEditorScreen(orderId: id));
    expect(_key('document-vat-id'), findsOneWidget);
    expect(_key('goods-abroad'), findsNothing);
  });

  test('a Greek number is the same one whether it begins with EL or with GR', () {
    const numbers = [(vatId: _first, country: 'FR'), (vatId: 'EL123456789', country: 'GR')];
    expect(vatIdAmong(numbers, 'GR 123 456 789')?.vatId, 'EL123456789');
    expect(vatIdAmong(numbers, 'GR 123 456 780'), isNull);
  });

  test('another customer on the form takes the chosen number of the one before away', () {
    final order = OrderEditorForm(null), quote = QuoteEditorForm(null);
    order
      ..doc.subject = _customer
      ..header = order.header.withHandover(order.header.handover.withVatId(_german));
    quote
      ..doc.subject = _customer
      ..handover = quote.handover.withVatId(_german);
    order.doc.customerChosen(_customer);
    quote.doc.customerChosen(_customer);
    expect((order.header.handover.chosenVatId, quote.handover.chosenVatId), (_german, _german));
    order.doc.customerChosen('c-other');
    quote.doc.customerChosen('c-other');
    expect((order.header.handover.chosenVatId, quote.handover.chosenVatId), (null, null));
  });
}
