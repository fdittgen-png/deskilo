// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5851 -- a page that is read again under the person who looks at it keeps what they typed, ticked and unfolded.
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_order_status.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_approvals_screen.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_approvals_desk.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'decide_alone_kit.dart';

/// An order with ten things in its history, two to a page.
class _Order extends Fake implements CustomerOrderRepository {
  int events = 10;

  @override
  Future<OrderHistoryPage> history(
    String workspaceId,
    String orderId, {
    int limit = orderHistoryPageSize,
    Map<String, Object?>? before,
  }) async {
    final from = (before?['at'] as int?) ?? events;
    return OrderHistoryPage(
      events: [
        for (var n = from; n > from - 2 && n > 0; n--)
          OrderEvent(kind: OrderEventKind.confirmed, at: DateTime.utc(2026, 11, n), revision: n),
      ],
      next: from > 2 ? {'at': from - 2} : null,
    );
  }
}

void main() {
  for (final entrance in Entrance.values) {
    testWidgets('a reason being typed is sent after the bill was read again, from the ${entrance.name}', (tester) async {
      final business = OwnBusiness();
      await business.open(tester, entrance);
      final reads = ProviderScope.containerOf(tester.element(rejectButton));
      await tester.tap(rejectButton);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('purchase-reject-reason')), 'Two desks are missing');
      business.takes = const Duration(milliseconds: 100);
      reads
        ..invalidate(purchaseDecisionProvider)
        ..invalidate(purchaseDetailProvider)
        ..invalidate(purchaseApprovalDetailProvider);
      await tester.pump(const Duration(milliseconds: 10));
      expect(approveButton, findsNothing, reason: 'what may no longer hold is not offered');
      await tester.pumpAndSettle();
      business.takes = Duration.zero;
      await tester.tap(find.byKey(const ValueKey('purchase-reject-confirm')));
      await tester.pumpAndSettle();
      expect(business.state, PurchaseState.rejected);
    });
  }

  testWidgets('the queue stays in its place while it is read again, and nothing is mixed from two readings', (tester) async {
    var version = 'v1';
    PurchaseSummary bill(String id) => PurchaseSummary(
      id: id,
      kind: PurchaseKind.bill,
      state: PurchaseState.pending,
      category: '',
      reference: 'R-$id',
      currency: 'EUR',
      grossCents: 500,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          purchaseApprovalPageProvider.overrideWith((ref, key) async {
            final said = version;
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return PurchaseApprovalPage(rows: [bill(said)], count: 1, version: said);
          }),
          purchasesProvider.overrideWith((ref, id) async => const []),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: PurchaseApprovalsView(workspaceId: 'ws')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final table = find.byType(PurchaseApprovalsTable);
    final before = tester.element(table);
    version = 'v2';
    ProviderScope.containerOf(before).invalidate(purchaseApprovalPageProvider);
    await tester.pump(const Duration(milliseconds: 10));
    expect(tester.element(table), same(before));
    expect(tester.widget<PurchaseApprovalsTable>(table).docs.single.id, 'v1');
    await tester.pumpAndSettle();
    expect(tester.element(table), same(before));
    expect(tester.widget<PurchaseApprovalsTable>(table).docs.single.id, 'v2');
  });

  test('the history of an order goes back as far as before when it is read again', () async {
    final order = _Order();
    final reads = ProviderContainer(overrides: [customerOrderRepositoryProvider.overrideWithValue(order)]);
    addTearDown(reads.dispose);
    final history = customerOrderHistoryProvider((workspaceId: 'ws', orderId: 'o'));
    reads.listen(history, (_, _) {});
    await reads.read(history.future);
    await reads.read(history.notifier).showEarlier();
    expect(reads.read(history).requireValue.events.map((e) => e.revision), [10, 9, 8, 7]);
    order.events = 11;
    reads.invalidate(history);
    final now = await reads.read(history.future);
    expect(now.events.map((e) => e.revision), [11, 10, 9, 8]);
    expect(now.next, isNotNull);
  });
}
