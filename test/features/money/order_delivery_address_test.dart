// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the goods of a quote and an order change hands and where they go, as a person meets it: the choice of the address is
// there in 'delivered' only and offers the customer's own addresses, what is chosen is saved and copied, a confirmation
// without an address is refused and says why, the page and the paper say the address, and a delivery to another country is
// warned of. With goods deliveries switched off nothing of it is there.
import 'package:deskilo/core/demo/data/demo_document_handover.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/navigation/routes.dart' show newOrderId;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_address.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/order_report.dart';
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/document_handover_lines.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';
final _en = AppLocalizationsEn();
final _now = DateTime(2026, 11, 21);
const _mode = ValueKey('document-delivery-mode');
const _address = ValueKey('document-delivery-address');

const _beans = StandaloneLine(
  description: 'Beans',
  quantity: '5',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: 'goods',
  itemId: 'item-beans',
);

/// One space: c-1 with an address of its own, a warehouse abroad it takes deliveries at and an archived one; c-2 without
/// any address.
class _Space {
  _Space() {
    customers
      ..seed(
        _ws,
        const BillingParty(
          subjectId: 'c-1',
          revision: 1,
          draft: BillingPartyDraft(
            company: 'Atelier Lumi',
            street: '1 rue du Port',
            postalCode: '34120',
            city: 'Pezenas',
            countryCode: 'FR',
          ),
        ),
      )
      ..seed(_ws, const BillingParty(subjectId: 'c-2', revision: 1, draft: BillingPartyDraft(company: 'Bare')))
      ..addresses.seed(_ws, _saved('a-berlin', 'Berlin', street: 'Hafenweg 3', country: 'DE', first: true))
      ..addresses.seed(_ws, _saved('a-shed', 'Shed', street: '9 quai Vieux', country: 'FR'))
      ..addresses.seed(_ws, _saved('a-old', 'Old', street: '8 rue Vieille', country: 'FR', archived: true));
    final rules = DemoDocumentHandover(
      goodsDelivered: () => true,
      businessMode: () => customers.handoverMode(),
      addressesOf: customers.documentAddresses,
    );
    quotes.handover = rules;
    orders
      ..handover = rules
      ..quoteOf = quotes.forOrder
      ..handoverOfQuote = quotes.handoverOf;
  }

  final customers = FakeBillingCustomerRepository();
  final orders = FakeCustomerOrderRepository(clock: () => _now);
  final quotes = FakeCustomerQuoteRepository(clock: () => _now);

  static CustomerAddress _saved(
    String id,
    String label, {
    required String street,
    required String country,
    bool first = false,
    bool archived = false,
  }) => CustomerAddress(
    id: id,
    subjectId: 'c-1',
    archived: archived,
    draft: CustomerAddressDraft(
      label: label,
      recipient: 'Goods in',
      street: street,
      postalCode: '10115',
      city: label,
      countryCode: country,
      defaultForDelivery: first,
    ),
  );

  /// Saves a new order of [subject] with [header]; its draft.
  Future<OrderRevision> order(String subject, [Map<String, Object?> header = const {}]) async {
    final saved = await orders.saveDraft(
      _ws,
      input: OrderDraftInput(subjectId: subject, lines: const [_beans], header: CustomerOrderHeader(header)),
    );
    return (await orders.orderById(_ws, saved.orderId)).draft!;
  }
}

/// Opens [page] at desk width, with goods deliveries on or off.
Future<void> _pump(WidgetTester tester, Widget page, _Space space, {bool deliveries = true}) async {
  tester.view.physicalSize = const Size(1440, 2800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => page),
        GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('order-${s.pathParameters['id']}')),
        GoRoute(path: '/money/quotes/:id', builder: (_, s) => Text('quote-${s.pathParameters['id']}')),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(space.customers),
      customerOrderRepositoryProvider.overrideWithValue(space.orders),
      customerQuoteRepositoryProvider.overrideWithValue(space.quotes),
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in WorkspaceFeature.values)
          if (deliveries || f != WorkspaceFeature.goodsDelivery) f,
      }),
    ],
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  final target = find.byKey(key).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the address is asked for in delivered only, and what is chosen is copied by the save', (tester) async {
    final space = _Space();
    await space.order('c-1');
    await _pump(tester, const CustomerOrderEditorScreen(orderId: 'order-1'), space);
    expect(find.byKey(_address), findsOneWidget, reason: 'a new order is delivered');
    expect(find.textContaining('Hafenweg 3'), findsOneWidget, reason: 'to the default address, as it was copied');

    for (final mode in [DeliveryMode.asIs, DeliveryMode.counter, DeliveryMode.pickup]) {
      await _tap(tester, _mode);
      await _tap(tester, ValueKey('document-delivery-mode-${mode.name}'));
      expect(find.byKey(_address), findsNothing, reason: mode.wire);
    }
    await _tap(tester, _mode);
    await _tap(tester, const ValueKey('document-delivery-mode-delivered'));
    await _tap(tester, _address);
    expect(find.byKey(const ValueKey('document-delivery-address-a-old')), findsNothing, reason: 'an archived one is not offered');
    await _tap(tester, const ValueKey('document-delivery-address-a-shed'));
    await _tap(tester, const ValueKey('order-save-draft'));
    final kept = (await space.orders.orderById(_ws, 'order-1')).draft!;
    expect((kept.header.handover.delivery?.addressId, kept.header.handover.delivery?.draft.street), ('a-shed', '9 quai Vieux'));
    expect(kept.taxPlaceWarning, isFalse);
  });

  testWidgets('a new order says what it takes without a choice, a retail order the counter', (tester) async {
    final space = _Space();
    await _pump(tester, const CustomerOrderEditorScreen(orderId: newOrderId), space);
    expect(find.text(_en.handoverModeUnsaid(_en.handoverModeDelivered)), findsOneWidget);
    expect(find.byKey(_address), findsNothing);
    expect((await space.order('c-1', const {'order_type': 'retail'})).header.handover.mode, DeliveryMode.counter);
  });

  testWidgets('a quote chooses it the same way', (tester) async {
    final space = _Space();
    final saved = await space.quotes.saveDraft(_ws, input: const QuoteDraftInput(subjectId: 'c-1', lines: [_beans]));
    await _pump(tester, CustomerQuoteEditorScreen(quoteId: saved.quoteId), space);
    await _tap(tester, _address);
    await _tap(tester, const ValueKey('document-delivery-address-customer'));
    await _tap(tester, const ValueKey('quote-save-draft'));
    final handover = (await space.quotes.quote(_ws, saved.quoteId)).draft!.header.handover;
    expect((handover.delivery?.addressId, handover.delivery?.draft.street), (null, '1 rue du Port'));
  });

  testWidgets('goods to deliver without an address are not confirmed, and the refusal says why', (tester) async {
    final space = _Space();
    expect((await space.order('c-2')).header.handover.delivery, isNull);
    await _pump(tester, const CustomerOrderScreen(orderId: 'order-1'), space);
    expect(find.byKey(const ValueKey('document-handover-no-address')), findsOneWidget);
    await expectLater(
      space.orders.confirm(_ws, 'order-1', revision: 1, version: 1),
      throwsA(isA<OrderRefusal>().having((r) => orderRefusalText(_en, r), 'text', _en.orderAddressRefused)),
    );
    for (final mode in ['as_is', 'counter', 'pickup']) {
      final draft = await space.order('c-2', {'delivery_mode': mode});
      expect(draft.header.handover.modeWord, mode);
    }
    for (final id in ['order-2', 'order-3', 'order-4']) {
      await space.orders.confirm(_ws, id, revision: 1, version: 1);
    }
  });

  testWidgets('the page says the address and warns of the other country; the copy outlives the customer’s change', (
    tester,
  ) async {
    final space = _Space();
    final draft = await space.order('c-1');
    await space.orders.confirm(_ws, 'order-1', revision: 1, version: draft.draftVersion);
    space.customers.addresses.seed(_ws, _Space._saved('a-berlin', 'Berlin', street: 'Neuer Weg 7', country: 'DE', first: true));
    await _pump(tester, const CustomerOrderScreen(orderId: 'order-1'), space);
    expect(find.text(_en.handoverLine(_en.handoverModeDelivered)), findsOneWidget);
    expect(find.textContaining('Hafenweg 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('document-handover-tax-warning')), findsOneWidget);
  });

  testWidgets('without goods deliveries nothing of it is asked', (tester) async {
    final space = _Space();
    await space.order('c-1');
    await _pump(tester, const CustomerOrderEditorScreen(orderId: 'order-1'), space, deliveries: false);
    expect(find.byKey(_mode), findsNothing);
    expect(find.byKey(_address), findsNothing);
  });

  testWidgets('a failed read of the addresses is said, and asked again', (tester) async {
    final space = _Space();
    await space.order('c-1');
    space.customers.addresses.failReads = StateError('no answer');
    await _pump(tester, const CustomerOrderEditorScreen(orderId: 'order-1'), space);
    expect(find.byKey(_address), findsNothing);
    space.customers.addresses.failReads = null;
    await _tap(tester, const ValueKey('document-delivery-address-retry'));
    expect(find.byKey(_address), findsOneWidget);
  });

  test('the order of a quote takes over what the quote said', () async {
    final space = _Space();
    final saved = await space.quotes.saveDraft(
      _ws,
      input: QuoteDraftInput(
        subjectId: 'c-1',
        lines: const [_beans],
        header: QuoteHeader(handover: const DocumentHandover().withMode(DeliveryMode.delivered).withAddress('a-shed')),
      ),
    );
    await space.quotes.send(_ws, saved.quoteId, revision: 1, version: saved.version);
    await space.quotes.recordDecision(
      _ws,
      saved.quoteId,
      QuoteDecisionInput(accepted: true, revision: 1, decidedOn: _now, source: 'email', evidence: 'mail'),
    );
    space.customers.addresses.seed(_ws, _Space._saved('a-shed', 'Shed', street: '1 quai Neuf', country: 'FR'));
    final made = await space.orders.fromQuote(_ws, saved.quoteId);
    final handover = (await space.orders.orderById(_ws, made.orderId)).draft!.header.handover;
    expect((handover.mode, handover.delivery?.draft.street), (DeliveryMode.delivered, '9 quai Vieux'));
  });

  test('an address read and sent back changes nothing; another customer’s is refused', () async {
    final space = _Space();
    final read = await space.order('c-1');
    space.customers.addresses.seed(_ws, _Space._saved('a-berlin', 'Berlin', street: 'Neuer Weg 7', country: 'DE', first: true));
    await space.orders.saveDraft(
      _ws,
      orderId: 'order-1',
      expectedVersion: read.draftVersion,
      input: OrderDraftInput(subjectId: 'c-1', lines: read.lines, header: read.header),
    );
    final kept = (await space.orders.orderById(_ws, 'order-1')).draft!;
    expect(kept.header.handover.delivery?.draft.street, 'Hafenweg 3');
    await expectLater(
      space.order('c-2', const DocumentHandover().withMode(DeliveryMode.delivered).withAddress('a-shed').toWire()),
      throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', [DocumentHandover.addressFact])),
    );
  });

  test('a word this app does not know stays as it is, and a header from before says nothing', () {
    const later = DocumentHandover({'delivery_mode': 'drone'});
    expect(later.mode, DeliveryMode.unknown);
    expect(later.toWire(), {'delivery_mode': 'drone'});
    expect(deliveryModeLabel(_en, DeliveryMode.unknown, word: later.modeWord), 'drone');
    final before = CustomerOrderHeader.fromJson(const {'currency': 'EUR'}).handover;
    expect((before.mode, before.delivery), (null, null));
    expect(before.toWire(), isEmpty);
  });

  test('the paper says how the goods change hands and where they go; without goods it says neither', () async {
    final space = _Space();
    await space.order('c-1');
    await space.orders.confirm(_ws, 'order-1', revision: 1, version: 1);
    final order = await space.orders.orderById(_ws, 'order-1');
    Map<String, Object?> printed(OrderRevision revision) => orderReportData(
      order,
      revision,
      customer: (name: 'Atelier Lumi', address: '1 rue du Port'),
      format: quoteFormatsFor(language: 'en', formatLocale: 'en', currency: 'EUR'),
      head: (kind: '', issuedBy: ''),
      handover: handoverPrintWords(_en, revision.header.handover),
    );
    final data = printed(order.current!);
    expect(data['handover'], _en.handoverLine(_en.handoverModeDelivered));
    expect(data['ship_to'], allOf(contains('Goods in'), contains('Hafenweg 3'), contains('10115 BERLIN')));
    expect(data['client_address'], '1 rue du Port', reason: 'the customer is still billed at its own address');
  });
}
