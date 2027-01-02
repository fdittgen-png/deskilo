// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who else reads the orders and the quotes: the choice of the order a return gives back, the figure of a customer's open orders, and
// the page of the quotes with more of them than one part holds, at a desk and on a phone.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quotes_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';
final _en = lookupAppLocalizations(const Locale('en'));
final _now = DateTime.utc(2026, 12, 3, 9);
const _hours = StandaloneLine(description: 'Hours', quantity: '1', unitCode: 'hour', unitLabel: 'h', unEceCode: 'HUR', unitPrice: '10');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// A server on which an order read already moves into the next part while the rest is read.
class _Moving extends FakeCustomerOrderRepository {
  _Moving() : super(clock: () => _now);

  CustomerOrderRow? _first;

  @override
  Future<SalesListPage<CustomerOrderRow>> ordersPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) async {
    final page = await super.ordersPage(workspaceId, query, after: after, limit: limit, known: known, fresh: fresh);
    final moved = _first ??= page.rows.first;
    if (after == null) return page;
    return SalesListPage(
      rows: [moved, ...page.rows],
      counts: page.counts,
      matched: page.matched,
      totals: page.totals,
      withoutTotal: page.withoutTotal,
      next: page.next,
    );
  }
}

void main() {
  test('an order that moves while all of them are read is in the choice once', () async {
    final orders = _Moving();
    for (var i = 0; i < 210; i++) {
      orders.seedConfirmed(_ws, subjectId: 'c-1', lines: const [_hours], orderedOn: _now);
    }
    final all = await everyOrder(orders, _ws, const SalesListQuery());
    expect((all.length, {for (final o in all) o.id}.length), (210, 210));
  });

  test('the choice of the order a return gives back holds every order of the customer, and the figure is counted', () async {
    final orders = FakeCustomerOrderRepository(clock: () => _now);
    for (var i = 0; i < 450; i++) {
      orders.seedConfirmed(_ws, subjectId: 'c-1', lines: const [_hours], orderedOn: _now);
    }
    orders
      ..seedInvoicedLast(_ws, 'INV-2026-0001')
      ..seedDraft(_ws, subjectId: 'c-1', lines: const [_hours], orderedOn: _now)
      ..seedDraft(_ws, subjectId: 'c-2', lines: const [_hours], orderedOn: _now);
    final c = ProviderContainer(overrides: [customerOrderRepositoryProvider.overrideWithValue(orders)]);
    addTearDown(c.dispose);
    const key = (workspaceId: _ws, subjectId: 'c-1');
    final all = await c.read(ordersOfCustomerProvider(key).future);
    expect((all.length, {for (final o in all) o.id}.length), (451, 451));
    expect(all.map((o) => o.subjectId).toSet(), {'c-1'});
    expect(orders.pagesAsked.map((a) => a.limit), [200, 200, 200]);
    orders.pagesAsked.clear();
    expect(await c.read(openOrdersOfCustomerProvider(key).future), 450, reason: 'the draft is open, the invoiced one is not');
    expect(orders.pagesAsked.map((a) => a.limit), [1], reason: 'counted by the server, not read');
  });

  for (final (name, size) in const [('at a desk', Size(1200, 900)), ('on a phone', Size(390, 800))]) {
    testWidgets('120 quotes $name: the last one is reached, a chip and a text are asked of the server', (tester) async {
      final quotes = FakeCustomerQuoteRepository(clock: () => _now);
      for (var i = 0; i < 118; i++) {
        quotes.seedSent(_ws, subjectId: 'c-1', lines: const [_hours], issuedOn: _now, validUntil: _now.add(const Duration(days: 30)));
      }
      for (var i = 0; i < 2; i++) {
        quotes.seedDraft(_ws, subjectId: 'c-1', lines: const [_hours], issuedOn: _now, validUntil: _now.add(const Duration(days: 30)));
      }
      final oldest = quotes.of(_ws).first.reference!;
      await pumpApp(
        tester,
        null,
        router: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const CustomerQuotesScreen())]),
        size: size,
        overrides: [
          ...standardTestOverrides(),
          billingCustomerRepositoryProvider.overrideWithValue(
            FakeBillingCustomerRepository()
              ..seed(_ws, const BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'))),
          ),
          billingCustomersReadableProvider.overrideWithValue(true),
          customerQuoteRepositoryProvider.overrideWithValue(quotes),
          myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
          enabledFeaturesSyncProvider.overrideWithValue({
            WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.billingCustomers, WorkspaceFeature.customerQuotes, //
          }),
        ],
      );
      await _settle(tester);
      expect(find.textContaining(_en.recordsPartOf(50, 120)), findsOneWidget);
      expect(find.textContaining('${_en.quoteStatusSent} 118'), findsOneWidget, reason: 'the chip of the sent ones counts all of them');
      final rows = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
      for (var i = 0; i < 30 && find.textContaining(oldest).evaluate().isEmpty; i++) {
        await tester.drag(rows, const Offset(0, -6000));
        await _settle(tester);
      }
      expect(find.textContaining(oldest), findsWidgets);
      for (var i = 0; i < 4; i++) {
        await tester.drag(rows, const Offset(0, 6000));
        await _settle(tester);
      }
      await tester.tap(find.textContaining('${_en.quoteStatusSent} 118').first);
      await _settle(tester);
      expect(quotes.pagesAsked.last.query.status, 'sent');
      await tester.enterText(find.byType(TextField).first, oldest);
      await tester.pump(const Duration(milliseconds: 350));
      await _settle(tester);
      expect(quotes.pagesAsked.last.query.toWire(), {'status': 'sent', 'text': oldest});
      expect(find.textContaining(oldest), findsWidgets);
    });
  }
}
