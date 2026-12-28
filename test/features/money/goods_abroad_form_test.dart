// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the forms of a quote and an order say of goods that cross a border before anything is saved: what is missing, who can
// supply it, and that a draft can be saved all the same.
import 'dart:async';
import 'dart:io' show SocketException;

import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_goods_abroad.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/navigation/routes.dart' show newOrderId, newQuoteId;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/providers/goods_abroad_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/country_lookup.dart';
import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';

const _ws = 'ws-1';

const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

/// A customer at home with one address in Berlin and one at home.
const _customer = 'c-quai';

/// The Demo's answers with a hand on the facts of a customer: [before] runs first, and may wait or throw.
class _Facts implements GoodsAbroadRepository {
  _Facts(this._demo);

  final GoodsAbroadRepository _demo;
  Future<void> Function(String subjectId) before = (_) async {};

  @override
  Future<GoodsAbroadFacts?> facts(String workspaceId, String subjectId) async {
    await before(subjectId);
    return _demo.facts(workspaceId, subjectId);
  }

  @override
  Future<void> giveCountry(GoodsDocument document, String country, {String? addressId}) =>
      _demo.giveCountry(document, country, addressId: addressId);

  @override
  Future<List<GoodsHomeVatSaid>> saidOnInvoice(String workspaceId, String invoiceId) =>
      _demo.saidOnInvoice(workspaceId, invoiceId);

  @override
  Future<void> sayHomeVat(
    GoodsDocument document, {
    required String from,
    required String to,
    required GoodsSender? sender,
    required String reason,
  }) => _demo.sayHomeVat(document, from: from, to: to, sender: sender, reason: reason);
}

/// The Demo with that customer, whose record says the country [country] and whose shed in Berlin says [abroad].
class _Bench {
  _Bench({String country = 'FR', String abroad = 'DE'}) {
    fixture.stores.home.billingCustomers
      ..seed(_ws, BillingParty(
        subjectId: _customer, revision: 1,
        draft: BillingPartyDraft(company: 'Quai Nord', street: '1 quai', city: 'Pezenas', countryCode: country),
      ))
      ..addresses.seed(_ws, CustomerAddress(
        id: 'a-berlin', subjectId: _customer,
        draft: CustomerAddressDraft(label: 'Berlin', street: 'Hafenweg 3', city: 'Berlin', countryCode: abroad),
      ))
      ..addresses.seed(_ws, const CustomerAddress(
        id: 'a-shed', subjectId: _customer,
        draft: CustomerAddressDraft(label: 'Shed', street: '9 quai', city: 'Pezenas', countryCode: 'FR'),
      ));
  }

  final fixture = DemoFixture.build();
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);
  late final answers = _Facts(demoGoodsAbroadOf(fixture, DemoSpaceKey.home));

  /// Opens [form] on a page of [size], its words [textScale] times as large.
  Future<void> open(
    WidgetTester tester,
    Widget form, {
    Size size = const Size(1000, 3200),
    double? textScale,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      routes: [
        // the business is read before a form opens, as in the app: a form closes when its business changes
        GoRoute(path: '/', builder: (_, _) => const Text('start')),
        GoRoute(path: '/form', builder: (_, _) => form),
        for (final kind in ['quotes', 'orders'])
          GoRoute(path: '/money/$kind/:id', builder: (_, s) => Text('$kind ${s.pathParameters['id']}')),
      ],
    );
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router, textScale: textScale, overrides: replacingOverrides(demoOverrides(fixture), [
      goodsAbroadRepositoryProvider.overrideWithValue(answers),
    ]));
    ProviderScope.containerOf(tester.element(find.byType(Router<Object>))).listen(currentWorkspaceProvider, (_, _) {});
    await tester.pumpAndSettle();
    router.go('/form');
    await tester.pumpAndSettle();
  }

  /// The quotes of the customer.
  Future<int> get quotes async =>
      (await fixture.stores.home.customerQuotes.quotes(_ws)).where((q) => q.subjectId == _customer).length;
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Taps the control [key] and waits until the page stands still.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.tap(_key(key).last);
  await tester.pumpAndSettle();
}

/// Has the first line sell mugs.
Future<void> _sellMugs(WidgetTester tester) async {
  await openLine(tester, 0);
  await _press(tester, 'standalone-line-0-goods');
  await _press(tester, 'line-goods-demo-item-mugs');
}

/// Has the goods delivered to the saved address [id].
Future<void> _deliverTo(WidgetTester tester, String id) async {
  if (_key('document-delivery-address').evaluate().isEmpty) {
    await _press(tester, 'document-delivery-mode');
    await _press(tester, 'document-delivery-mode-delivered');
  }
  await _press(tester, 'document-delivery-address');
  await _press(tester, 'document-delivery-address-$id');
}

/// Gives the country [code], found under [name], with the button [key].
Future<void> _giveCountry(WidgetTester tester, String key, String name, String code) async {
  await _press(tester, key);
  await pickInCountryLookup(tester, const ValueKey('goods-abroad-country'), name, code);
  await _press(tester, 'goods-abroad-country-submit');
}

const _newQuote = CustomerQuoteEditorScreen(quoteId: newQuoteId, customerId: _customer);
const _newOrder = CustomerOrderEditorScreen(orderId: newOrderId, customerId: _customer);

void main() {
  testWidgets('a new quote with goods for a delivery address in another country says so before it is saved, and can still be saved as a draft', (tester) async {
    final bench = _Bench();
    await bench.open(tester, _newQuote);
    expect(_key('goods-abroad'), findsNothing);
    await _sellMugs(tester);
    await _deliverTo(tester, 'a-berlin');
    expect(find.text('Something is missing before these goods can be invoiced'), findsOneWidget);
    expect(_key('goods-abroad-after-saving'), findsOneWidget);
    expect(_key('goods-abroad-home-vat-FR-DE'), findsNothing);
    expect(await bench.quotes, 0);
    await _press(tester, 'quote-save-draft');
    expect(await bench.quotes, 1);
  });

  testWidgets('a new order says the same, and the address changed back to home takes the notice away', (tester) async {
    final bench = _Bench();
    await bench.open(tester, _newOrder);
    await _sellMugs(tester);
    await _deliverTo(tester, 'a-berlin');
    expect(_key('goods-abroad-after-saving'), findsOneWidget);
    await _deliverTo(tester, 'a-shed');
    expect(_key('goods-abroad'), findsNothing);
    await _deliverTo(tester, 'a-berlin');
    expect(_key('goods-abroad-after-saving'), findsOneWidget);
    await _press(tester, 'order-save-draft');
    expect((await bench.orders.orders(_ws)).orders.where((o) => o.subjectId == _customer), hasLength(1));
  });

  testWidgets('the country of the customer is given in the form, which was never saved', (tester) async {
    final bench = _Bench(country: '');
    await bench.open(tester, _newQuote);
    await _sellMugs(tester);
    await _giveCountry(tester, 'goods-abroad-customer-country', 'France', 'FR');
    expect(_key('goods-abroad'), findsNothing);
    expect(bench.fixture.stores.home.billingCustomers.of(_ws).last.draft.countryCode, 'FR');
    expect(await bench.quotes, 0);
  });

  testWidgets('the country of the delivery address is given in the form, and what it means is said at once', (tester) async {
    final bench = _Bench(abroad: '');
    await bench.open(tester, _newOrder);
    await _sellMugs(tester);
    await _deliverTo(tester, 'a-berlin');
    await _giveCountry(tester, 'goods-abroad-address-country-a-berlin', 'Germany', 'DE');
    expect(_key('goods-abroad-address-country-a-berlin'), findsNothing);
    expect(find.textContaining('from France to Germany'), findsOneWidget);
  });

  testWidgets('a person who keeps their own details adds the country themselves', (tester) async {
    final bench = _Bench();
    final billed = {for (final c in bench.fixture.stores.home.billingCustomers.of(_ws)) c.subjectId};
    final profiles = bench.fixture.profiles.profiles;
    final person = bench.fixture.workspaces.otherMembers.lastWhere(
      (m) => !m.isManaged && m.workspaceId == _ws && !billed.contains(m.id) && profiles.any((p) => p.id == m.userId),
    );
    final at = profiles.indexWhere((p) => p.id == person.userId);
    profiles[at] = profiles[at].copyWith(countryCode: '');
    final saved = await bench.orders.saveDraft(_ws, input: OrderDraftInput(subjectId: person.id, lines: const [_mugs]));
    await bench.open(tester, CustomerOrderEditorScreen(orderId: saved.orderId));
    expect(_key('goods-abroad-person-adds'), findsOneWidget);
    expect(_key('goods-abroad-customer-country'), findsNothing);
  });

  testWidgets('goods for a customer abroad: the form says that saving tells their VAT, promises nothing, and saves the draft', (tester) async {
    final bench = _Bench(country: 'DE');
    await bench.open(tester, _newQuote);
    await _sellMugs(tester);
    expect(_key('goods-abroad-when-saved'), findsOneWidget);
    expect(find.textContaining('Without VAT:'), findsNothing);
    await _press(tester, 'quote-save-draft');
    expect(await bench.quotes, 1);
  });

  testWidgets('a check that fails says so and is tried again; the draft can be saved meanwhile', (tester) async {
    final bench = _Bench(country: '');
    bench.answers.before = (_) => throw const SocketException('offline');
    await bench.open(tester, _newQuote);
    await _sellMugs(tester);
    expect(_key('goods-abroad-unread'), findsOneWidget);
    await _press(tester, 'quote-save-draft');
    expect(await bench.quotes, 1);
    bench.answers.before = (_) async {};
    // the business's own country and postal code decide too, so they are read again with the rest
    var reads = 0;
    ProviderScope.containerOf(tester.element(_key('goods-abroad-retry').first)).listen(myWorkspacesProvider, (_, next) {
      if (next.isLoading) reads++;
    });
    await _press(tester, 'goods-abroad-retry');
    expect(reads, greaterThan(0));
    expect(_key('goods-abroad-unread'), findsNothing);
    expect(_key('goods-abroad-customer-country'), findsOneWidget);
  });

  testWidgets('an answer about the customer chosen before does not replace the one about the customer chosen now', (tester) async {
    final bench = _Bench(country: '');
    final late = Completer<void>();
    bench.answers.before = (subject) => subject == _customer ? late.future : Future.value();
    await bench.open(tester, _newQuote);
    await _sellMugs(tester);
    await _press(tester, 'quote-customer');
    await _press(tester, 'customer-pick-demo-customer-lumi');
    late.complete();
    await tester.pumpAndSettle();
    expect(_key('goods-abroad'), findsNothing);
  });

  testWidgets('who may not change customers reads who can add the country and gets no button', (tester) async {
    final bench = _Bench(country: '');
    bench.fixture.stores.home.billingCustomers.mayManage = () => false;
    await bench.open(tester, _newQuote);
    await _sellMugs(tester);
    expect(_key('goods-abroad-manager-adds'), findsOneWidget);
    expect(_key('goods-abroad-customer-country'), findsNothing);
  });

  testWidgets('a home VAT that was confirmed stands in the form of the draft and is not asked again', (tester) async {
    final bench = _Bench();
    final saved = await bench.orders.saveDraft(_ws, input: const OrderDraftInput(
      subjectId: _customer,
      lines: [_mugs],
      header: CustomerOrderHeader({
        'delivery_mode': 'delivered',
        'addresses': {'delivery': {'source': 'saved', 'address_id': 'a-berlin'}},
      }),
    ));
    await bench.answers.sayHomeVat(
      (workspaceId: _ws, subjectId: _customer, isOrder: true, id: saved.orderId),
      from: 'FR', to: 'DE', sender: GoodsSender.business, reason: 'Fair in Berlin',
    );
    await bench.open(tester, CustomerOrderEditorScreen(orderId: saved.orderId));
    expect(find.text('These goods can be invoiced'), findsOneWidget);
    expect(find.textContaining('Fair in Berlin'), findsOneWidget);
    expect(_key('goods-abroad-after-saving'), findsNothing);
  });

  testWidgets('the notice and the failed check fit a narrow screen with large text', (tester) async {
    final bench = _Bench(country: '');
    await bench.open(tester, _newOrder, size: const Size(360, 5200), textScale: 2);
    await _sellMugs(tester);
    expect(_key('goods-abroad-customer-country'), findsOneWidget);
    expect(tester.takeException(), isNull);
    bench.answers.before = (_) => throw const SocketException('offline');
    await _deliverTo(tester, 'a-berlin');
    ProviderScope.containerOf(tester.element(_key('goods-abroad'))).invalidate(goodsAbroadFactsProvider);
    await tester.pumpAndSettle();
    expect(_key('goods-abroad-unread'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
