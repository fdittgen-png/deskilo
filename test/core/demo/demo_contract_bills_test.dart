// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every period of a contract the Demo shows as matched names a bill the space holds: opening it from the contract shows that
// bill, approved, from the supplier of the contract, with the amount that was matched.
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/seed/demo_lease_seed.dart';
import 'package:deskilo/core/demo/seed/demo_purchase_history_seed.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final now in [DateTime(2026, 12, 21, 10), DateTime(2031, 1, 5, 10)]) {
    final day = '${now.year}-${now.month}-${now.day}';
    late FakePurchaseRepository purchases;

    setUp(() => seedDemoPurchaseHistory(purchases = FakePurchaseRepository(), now));

    test('$day: each matched period opens an approved bill with the matched amount', () async {
      final matches = [
        for (final periods in seedDemoCommitments(now).occurrencesByLease.values)
          for (final period in periods) ...period.matches,
      ];
      expect(matches, isNotEmpty);
      final held = {for (final p in await purchases.fetchPurchases('ws-1')) p.id};
      expect({for (final m in matches) m.purchaseId}.difference(held), isEmpty, reason: 'matched to a bill nobody holds');
      for (final m in matches) {
        final bill = await purchases.fetchDetail('ws-1', m.purchaseId);
        expect((bill.summary.state, bill.summary.reference), (PurchaseState.approved, m.reference), reason: m.purchaseId);
        expect(bill.lines.singleWhere((l) => l.lineNo == m.lineNo).grossCents, m.lineGrossCents, reason: m.purchaseId);
      }
    });

    test('$day: the telephone has a paid bill for each of its three months', () async {
      final bills = [
        for (final p in await purchases.fetchPurchases('ws-1'))
          if (p.supplierId == 'demo-supplier-telecom') p,
      ];
      expect(bills, hasLength(demoPhoneMatchedMonths));
      expect({for (final b in bills) b.grossCents}, {demoPhoneContractCents});
      expect({for (final b in bills) b.reference}, hasLength(demoPhoneMatchedMonths), reason: 'each bill has a number of its own');
      final owed = await purchases.fetchPayables('ws-1', kind: CreditorKind.supplier);
      final own = {for (final b in bills) b.id};
      expect([for (final o in owed) if (own.contains(o.obligation.purchaseId)) o.obligation.remainingCents], [0, 0, 0]);
    });
  }
}
