// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Changes of shared orders that wait for an answer of the open business, above its lists of orders: one tap opens the
// document they change.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/presentation/orders/counterpart_proposals.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(390, 844), _desk = Size(1440, 900);

/// The terms of the shared order.
const _terms = CounterpartTerms(
  reference: 'SO-4',
  currency: 'EUR',
  netCents: 3000,
  lines: [CounterpartLine(id: 'l1', description: 'Mats', quantity: 3, unitPriceCents: 1000)],
);

/// A shared order the open business has as [side], with a change of [kind] of the other one that [canAnswer] here.
Counterpart _order(CounterpartSide side, {CounterpartAskKind kind = CounterpartAskKind.revise, bool canAnswer = true}) {
  const statement = CounterpartStatement(state: CounterpartDocumentState.stands, terms: _terms);
  final buys = side == CounterpartSide.buyer;
  return Counterpart(
    id: 'c-${side.name}',
    side: side,
    partner: 'Boismont',
    partnerId: 'partner',
    origin: CounterpartKind.salesOrder,
    received: buys,
    state: CounterpartState.linked,
    version: 1,
    revision: 1,
    terms: _terms,
    proposedAt: DateTime(2026, 12, 22),
    accepted: true,
    documents: {if (buys) CounterpartKind.purchaseOrder: 'po-1' else CounterpartKind.salesOrder: 'so-1'},
    sync: CounterpartSync(
      state: buys ? CounterpartSyncState.pendingBuyer : CounterpartSyncState.pendingSeller,
      mine: statement,
      theirs: statement,
      asks: [
        CounterpartAsk(
          id: 'a1',
          number: 1,
          side: buys ? CounterpartSide.seller : CounterpartSide.buyer,
          kind: kind,
          madeAt: DateTime(2026, 12, 23),
          canAnswer: canAnswer,
        ),
      ],
    ),
  );
}

/// The orders [rows], read and never changed here.
class _Rows implements CounterpartRepository {
  _Rows(this.rows);

  final List<Counterpart> rows;

  @override
  Future<List<Counterpart>?> of(String workspaceId) async => rows;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Opens a list of orders of [side] in [size] with what waits of [rows] above it.
Future<void> _open(
  WidgetTester tester,
  CounterpartSide side,
  List<Counterpart> rows, {
  Size size = _phone,
  Set<WorkspacePermission> may = const {WorkspacePermission.issueInvoices, WorkspacePermission.managePurchases},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: CounterpartProposals(workspaceId: 'ws', side: side, child: const Text('the orders')),
          ),
        ),
        GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('sales order ${s.pathParameters['id']}')),
        GoRoute(
          path: '/money/purchase-orders/order/:id',
          builder: (_, s) => Text('purchase order ${s.pathParameters['id']}'),
        ),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.salesOrders,
          WorkspaceFeature.billingCustomers,
          WorkspaceFeature.purchases,
          WorkspaceFeature.purchaseOrders,
          WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      counterpartRepositoryProvider.overrideWithValue(_Rows(rows)),
      myPermissionsProvider.overrideWithValue(may),
    ],
  );
  await _settle(tester);
}

/// Lets the reads and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The row of the order of [side].
Finder _row(CounterpartSide side) => find.byKey(ValueKey('counterpart-change-c-${side.name}'));

void main() {
  for (final (side, page) in [
    (CounterpartSide.buyer, 'purchase order po-1'),
    (CounterpartSide.seller, 'sales order so-1'),
  ]) {
    for (final size in [_phone, _desk]) {
      testWidgets('a change for the ${side.name} waits above its orders and opens the document at ${size.width}', (tester) async {
        await _open(tester, side, [for (final s in CounterpartSide.values) _order(s)], size: size);
        expect(_row(side), findsOneWidget);
        expect(find.descendant(of: _row(side), matching: find.textContaining('Boismont')), findsWidgets);
        expect(
          _row(side == CounterpartSide.buyer ? CounterpartSide.seller : CounterpartSide.buyer),
          findsNothing,
          reason: 'each list has its own',
        );
        await tester.tap(_row(side));
        await _settle(tester);
        expect(find.text(page), findsOneWidget);
      });
    }
  }

  testWidgets('a cancellation says so, other than a change of the terms', (tester) async {
    Future<String> said(CounterpartAskKind kind) async {
      await _open(tester, CounterpartSide.buyer, [_order(CounterpartSide.buyer, kind: kind)]);
      final row = tester.widget<ListTile>(_row(CounterpartSide.buyer));
      return (row.subtitle! as Text).data!;
    }

    expect(await said(CounterpartAskKind.cancel), isNot(await said(CounterpartAskKind.revise)));
  });

  testWidgets('what cannot be answered here, and what is not the person’s to answer, does not wait', (tester) async {
    await _open(tester, CounterpartSide.buyer, [_order(CounterpartSide.buyer, canAnswer: false)]);
    expect(find.text('the orders'), findsOneWidget);
    expect(_row(CounterpartSide.buyer), findsNothing);
    await _open(tester, CounterpartSide.buyer, [_order(CounterpartSide.buyer)], may: const {WorkspacePermission.issueInvoices});
    expect(_row(CounterpartSide.buyer), findsNothing);
  });
}
