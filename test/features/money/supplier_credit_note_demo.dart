// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's purchases with the held bill of the credit note kit: forty bags billed, 35 of them accepted.
import 'package:deskilo/core/demo/data/purchase_repository.dart';

import 'supplier_credit_note_kit.dart';

/// The Demo with 'bill-1' of the kit approved and held for its five rejected bags. 'me' acts; with [second] Bea decides
/// purchases too, and 'me' decides their own only below [limitUnits]. Without [decides] 'me' records bills but decides none.
Future<FakePurchaseRepository> demoWithHeldBill({bool second = false, int limitUnits = 0, bool decides = true}) async {
  return FakePurchaseRepository(actor: () => 'me')
    ..varianceTolerancePercent = 0
    // 35 bags at 18.50 and the delivery
    ..orderOfBill = ((id) => id == 'bill-1' ? (orderId: noteOrder.id, acceptedCents: 35 * 1850 + 1273, acceptedGrossCents: null, acceptedLines: 1, currency: 'EUR') : null)
    ..decisionFacts = ((_) async => (
      people: [
        (id: 'me', name: 'Ada', rights: {if (decides) 'approveExpenses', 'managePurchases'}),
        if (second) (id: 'bea', name: 'Bea', rights: {'approveExpenses'}),
      ],
      limitUnits: limitUnits,
      checkerUnits: 0,
      settingsOn: true,
      testSide: false,
      practises: false,
      now: DateTime(2026, 12, 20),
    ))
    ..addApprovedBill(noteBill('bill-1'), 's-1')
    ..holdOnVariance('bill-1');
}
