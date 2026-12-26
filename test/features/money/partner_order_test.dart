// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A document goes to the linked business it is for from its page: the card in each of its states on a quote, a sales
// order and a purchase order, on a phone and at the desk, with a refusal in its own words, the business named on the
// button as the one it goes to, and nothing of it without the feature or the right.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_record.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(390, 844), _desk = Size(1440, 900);

/// The shared terms of the quote, 3,114.00 net.
const _terms = CounterpartTerms(
  reference: 'Q-7',
  currency: 'EUR',
  netCents: 311400,
  lines: [CounterpartLine(id: 'l1', description: 'Mats', quantity: 1, unitPriceCents: 311400)],
);

/// The page of a document for the linked business Coworkonti, and the shared orders behind it.
class _Page {
  _Page(this.shared, this.workspaceId, this.container);

  final FakeCounterpartRepository shared;
  final String workspaceId;
  final ProviderContainer container;

  /// Proposes the quote as its revision [revision] to the business [to], before the page is read again.
  String propose({int revision = 1, String to = 'buyer'}) => shared.seed(
    between: (seller: workspaceId, buyer: to),
    kind: CounterpartKind.quote,
    documentId: 'quote-1',
    terms: _terms,
    revision: revision,
  );
}

/// Lets the reads and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the page of the document of [kind] in [size]. [links] are the businesses its customer or supplier is linked
/// with, in the order the server lists them; [bothWays] false makes the server refuse each of them.
Future<_Page> _open(
  WidgetTester tester,
  Size size, {
  CounterpartKind kind = CounterpartKind.quote,
  bool on = true,
  Map<String, String> links = const {'buyer': 'Coworkonti'},
  Set<WorkspacePermission> may = const {
    WorkspacePermission.issueInvoices,
    WorkspacePermission.viewFinances,
    WorkspacePermission.managePurchases,
  },
  bool bothWays = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final today = DateTime(2026, 12, 22);
  final quotes = FakeCustomerQuoteRepository(clock: () => today);
  final orders = FakeCustomerOrderRepository(clock: () => today);
  final suppliers = FakeSupplierRepository();
  final supplier = await suppliers.save('ws', const SupplierDraft(name: 'Mats and more'));
  final purchases = FakePurchaseOrderRepository(
    suppliers: () => suppliers.suppliers,
    services: () => const [],
    now: () => today,
  );
  final bought = await purchases.save('ws', 'r-save', PurchaseOrderDraft(supplierId: supplier, lines: const [_wanted]));
  final sent = await purchases.markSent('ws', bought.id, bought.revision, 'r-sent');
  final shared = FakeCounterpartRepository(
    names: (id) => _businesses[id] ?? 'Coworkonti',
    clock: () => today,
    documentOf: (_, _, _) => (
      partners: bothWays ? links.keys.toSet() : const <String>{},
      revision: kind == CounterpartKind.purchaseOrder ? sent.revision : 1,
      terms: _terms,
      services: const <String>{},
    ),
    make: (_, _, _) async => (kind: CounterpartKind.purchaseOrder, documentId: 'po-1'),
  );
  await pumpApp(
    tester,
    switch (kind) {
      CounterpartKind.quote => const CustomerQuoteScreen(quoteId: 'quote-1'),
      CounterpartKind.salesOrder => const CustomerOrderScreen(orderId: 'order-1'),
      CounterpartKind.purchaseOrder => PurchaseOrderRecord(orderId: sent.id),
    },
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.salesOrders,
          WorkspaceFeature.customerQuotes,
          WorkspaceFeature.billingCustomers,
          WorkspaceFeature.purchases,
          WorkspaceFeature.purchaseOrders,
          if (on) WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(purchases),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      counterpartRepositoryProvider.overrideWithValue(shared),
      billingPartyLinksProvider.overrideWith(
        (ref, workspaceId) async => [
          for (final MapEntry(key: id, value: name) in links.entries)
            BillingPartyLink(
              id: 'link-$id',
              subjectId: 'c-1',
              targetWorkspaceId: id,
              state: BillingPartyLinkState.confirmed,
              requestedAt: today,
              decidedAt: today,
              business: name,
            ),
        ],
      ),
      partyLinksProvider.overrideWith(
        (ref, key) async => [
          for (final MapEntry(key: id, value: name) in links.entries)
            PartyLink(
              id: 'link-$id',
              kind: key.$2,
              subjectId: supplier,
              targetWorkspaceId: id,
              state: BillingPartyLinkState.confirmed,
              requestedAt: today,
              decidedAt: today,
              business: name,
            ),
        ],
      ),
      myPermissionsProvider.overrideWithValue(may),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  quotes.seedSent(
    workspaceId,
    subjectId: 'c-1',
    lines: const [_line],
    issuedOn: today,
    validUntil: DateTime(2027, 1, 20),
  );
  orders.seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_line], orderedOn: today);
  container
    ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')));
  await _settle(tester);
  return _Page(shared, workspaceId, container);
}

/// Reads the shared orders of the page again.
Future<void> _again(WidgetTester tester, _Page page) async {
  page.container.invalidate(counterpartsProvider);
  await _settle(tester);
}

final _card = find.byKey(const ValueKey('counterpart-card'));
final _send = find.byKey(const ValueKey('counterpart-send'));

/// The businesses one customer is linked with, by their id.
const _businesses = {'first': 'Atelier Nord', 'second': 'Atelier Sud'};

/// The button that sends to the business [id] where there are several.
Finder _sendTo(String id) => find.byKey(ValueKey('counterpart-send-$id'));

/// Finds [words] inside the card.
Finder _says(String words) => find.descendant(of: _card, matching: find.textContaining(words));

void main() {
  for (final size in const [_phone, _desk]) {
    final at = size.width.round();

    testWidgets('a quote is sent to the linked business with one tap at $at', (tester) async {
      final page = await _open(tester, size);
      await tester.ensureVisible(_send);
      await tester.tap(_send);
      await _settle(tester);
      expect((await page.shared.of(page.workspaceId))!.single.state, CounterpartState.proposed);
      expect(_says('Waits for Coworkonti since'), findsOneWidget);
      expect(_send, findsNothing);
    });

    testWidgets('each answer is said, with what comes next, at $at', (tester) async {
      final page = await _open(tester, size);
      final id = page.propose();
      final sent = (await page.shared.of('buyer'))!.single;
      await page.shared.refuse('buyer', id, version: sent.version, reason: 'Fewer mats', requestId: 'r1');
      await _again(tester, page);
      expect(_says('Fewer mats'), findsOneWidget);
      expect(_send, findsNothing, reason: 'the quote is changed first');

      page.propose();
      final current = (await page.shared.of('buyer'))!.single;
      await page.shared.accept('buyer', id, version: current.version, requestId: 'r2');
      await _again(tester, page);
      expect(_says('Coworkonti accepted'), findsOneWidget);
      expect(_send, findsNothing);

      page.shared.end(id);
      await _again(tester, page);
      expect(_says('has ended'), findsOneWidget);
    });
  }

  testWidgets('a newer revision than the one that waits is offered as the new version', (tester) async {
    final page = await _open(tester, _phone);
    page.propose(revision: 0);
    await _again(tester, page);
    expect(find.descendant(of: _send, matching: find.text('Send the new version')), findsOneWidget);
  });

  testWidgets('a customer linked with two businesses: each button sends to the business it names', (tester) async {
    final page = await _open(tester, _phone, links: _businesses);
    expect(_send, findsNothing);
    expect(find.descendant(of: _sendTo('first'), matching: find.textContaining('Atelier Nord')), findsOneWidget);
    expect(find.descendant(of: _sendTo('second'), matching: find.textContaining('Atelier Sud')), findsOneWidget);
    await tester.ensureVisible(_sendTo('second'));
    await tester.tap(_sendTo('second'));
    await _settle(tester);
    expect((await page.shared.of('second'))!.single.state, CounterpartState.proposed);
    expect(await page.shared.of('first'), isEmpty);
    expect(_says('Waits for Atelier Sud since'), findsOneWidget);
  });

  testWidgets('what was sent keeps its business, whatever the order of the links', (tester) async {
    final page = await _open(tester, _phone, links: _businesses);
    page.propose(to: 'second', revision: 0);
    await _again(tester, page);
    expect(_says('Waits for Atelier Sud since'), findsOneWidget);
    expect(_says('Atelier Nord'), findsNothing);
    await tester.ensureVisible(_send);
    await tester.tap(_send);
    await _settle(tester);
    expect((await page.shared.of('second'))!.single.version, 2);
    expect(await page.shared.of('first'), isEmpty);
  });

  testWidgets('a new version waits until a link to the same business stands', (tester) async {
    final page = await _open(tester, _phone, links: const {'first': 'Atelier Nord'});
    page.propose(to: 'second', revision: 0);
    await _again(tester, page);
    expect(_says('Waits for Atelier Sud since'), findsOneWidget);
    expect(_send, findsNothing);
  });

  testWidgets('its link ended, the document can go to the business the customer is linked with now', (tester) async {
    final page = await _open(tester, _phone, links: const {'first': 'Atelier Nord'});
    page.shared.end(page.propose(to: 'second'));
    await _again(tester, page);
    expect(_says('The link with Atelier Sud has ended'), findsOneWidget);
    await tester.ensureVisible(_send);
    expect(find.descendant(of: _send, matching: find.text('Send to Atelier Nord in DesKilo')), findsOneWidget);
    await tester.tap(_send);
    await _settle(tester);
    expect((await page.shared.of('first'))!.single.state, CounterpartState.proposed);
    expect(_says('Waits for Atelier Nord since'), findsOneWidget);
  });

  testWidgets('what one business accepted is offered to no other', (tester) async {
    final page = await _open(tester, _phone, links: const {'first': 'Atelier Nord'});
    final id = page.propose(to: 'second');
    await page.shared.accept('second', id, version: 1, requestId: 'r-1');
    page.shared.end(id);
    await _again(tester, page);
    expect(_says('The link with Atelier Sud has ended'), findsOneWidget);
    expect(_send, findsNothing);
  });

  for (final kind in const [CounterpartKind.salesOrder, CounterpartKind.purchaseOrder]) {
    testWidgets('the ${kind.wire} is sent from its page and says that it waits', (tester) async {
      final page = await _open(tester, _phone, kind: kind);
      await tester.ensureVisible(_send);
      await tester.tap(_send);
      await _settle(tester);
      final row = (await page.shared.of('buyer'))!.single;
      expect((row.origin, row.state, row.received), (kind, CounterpartState.proposed, true));
      expect(_says('Waits for Coworkonti since'), findsOneWidget);
      expect(_send, findsNothing);
    });
  }

  testWidgets('a refusal is said where the button is', (tester) async {
    await _open(tester, _phone, bothWays: false);
    await tester.ensureVisible(_send);
    await tester.tap(_send);
    await _settle(tester);
    expect(_says('no longer linked both ways'), findsOneWidget);
  });

  testWidgets('the title of the card opens its section of the guide', (tester) async {
    await _open(tester, _phone);
    final help = find.descendant(of: _card, matching: find.byType(HelpDot));
    expect(tester.widget<HelpDot>(help).anchor, 'user.money.orders.linked');
  });

  testWidgets('nothing is offered without the feature, the link or the right', (tester) async {
    await _open(tester, _phone, on: false);
    expect(_card, findsNothing);
    await _open(tester, _phone, links: const {});
    expect(_card, findsNothing);
    await _open(tester, _phone, may: const {WorkspacePermission.viewFinances});
    expect(_card, findsNothing);
  });
}

/// The one line of the quote.
const _line = StandaloneLine(
  description: 'Mats',
  quantity: '1',
  unitCode: 'piece',
  unitLabel: 'Piece',
  unEceCode: 'C62',
  unitPrice: '3114',
);

/// The one line of the purchase order.
const _wanted = PurchaseOrderLineDraft(description: 'Mats', quantity: 1, unitPriceCents: 311400);
