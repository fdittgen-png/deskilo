// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A quote of a linked customer goes to that business from its page: the card in each of its states, on a phone and at
// the desk, with a refusal in its own words, and nothing of it without the feature or the right.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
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

/// The page of a sent quote whose customer is the business Coworkonti, and the shared orders behind it.
class _Page {
  _Page(this.shared, this.workspaceId, this.container);

  final FakeCounterpartRepository shared;
  final String workspaceId;
  final ProviderContainer container;

  /// Proposes the quote as its first revision, before the page is read again.
  String propose({int revision = 1}) => shared.seed(
    between: (seller: workspaceId, buyer: 'buyer'),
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

/// Opens the quote's page in [size]; [linked] false leaves its customer without a business, [refusal] is what a proposal
/// is answered with instead of being taken.
Future<_Page> _open(
  WidgetTester tester,
  Size size, {
  bool on = true,
  bool linked = true,
  Set<WorkspacePermission> may = const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
  bool bothWays = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final today = DateTime(2026, 12, 22);
  final quotes = FakeCustomerQuoteRepository(clock: () => today);
  final customers = FakeBillingCustomerRepository();
  final shared = FakeCounterpartRepository(
    names: (_) => 'Coworkonti',
    clock: () => today,
    documentOf: (workspaceId, kind, documentId) =>
        bothWays ? (seller: workspaceId, buyer: 'buyer', revision: 1, terms: _terms) : null,
    make: (_, _, _) async => (kind: CounterpartKind.purchaseOrder, documentId: 'po-1'),
  );
  await pumpApp(
    tester,
    const CustomerQuoteScreen(quoteId: 'quote-1'),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.salesOrders,
          WorkspaceFeature.customerQuotes,
          WorkspaceFeature.billingCustomers,
          if (on) WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      counterpartRepositoryProvider.overrideWithValue(shared),
      billingPartyLinksProvider.overrideWith(
        (ref, workspaceId) async => [
          if (linked)
            BillingPartyLink(
              id: 'link-1',
              subjectId: 'c-1',
              targetWorkspaceId: 'buyer',
              state: BillingPartyLinkState.confirmed,
              requestedAt: today,
              decidedAt: today,
              business: 'Coworkonti',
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
  container.invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')));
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

  testWidgets('a refusal is said where the button is', (tester) async {
    await _open(tester, _phone, bothWays: false);
    await tester.ensureVisible(_send);
    await tester.tap(_send);
    await _settle(tester);
    expect(_says('no longer linked both ways'), findsOneWidget);
  });

  testWidgets('nothing is offered without the feature, the link or the right', (tester) async {
    await _open(tester, _phone, on: false);
    expect(_card, findsNothing);
    await _open(tester, _phone, linked: false);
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
