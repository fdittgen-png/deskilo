// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the bills of the demo space, seeded: captured, approved and owed, part-paid and settled, waiting for a
// second person, and one in Swiss francs whose rate the approver confirms.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../../features/money/domain/purchase_match.dart';
import '../../../time/calendar_days.dart';
import '../../data/purchase_repository.dart';
import 'demo_purchase_documents.dart';
import 'demo_purchase_suppliers.dart';
import 'demo_purchasing_domain.dart';

/// Bills captured from supplier invoices (the rent at 20 %, the cleaning at
/// 20 %, the energy bill at 5.5 % and 20 %, a catering bill at 10 %, a bank
/// statement with no VAT), a credit note, and the receipts members paid.
void seedDemoBills(FakePurchaseRepository purchases, DateTime today) {
  final d = _Days(today);
  _seedCaptured(purchases, d);
  _seedOwed(purchases, d);
  _seedSettledCleaning(purchases, demoPurchaseSuppliers[1], today);
}

/// The days a seeded bill is dated by: received some days ago, due in some days but never after the year's end.
class _Days {
  _Days(this.today)
    : nextFirst = DateTime(today.year, today.month + 1),
      _endOfYear = DateTime(today.year, 12, 31);

  final DateTime today;
  final DateTime nextFirst;
  final DateTime _endOfYear;

  DateTime due(DateTime day) => day.isAfter(_endOfYear) ? _endOfYear : day;
  DateTime inDays(int days) => due(today.add(Duration(days: days)));
  DateTime ago(int days) => today.subtract(Duration(days: days));
}

const _draft = PurchaseState.draft;
const _bill = PurchaseKind.bill;

/// What was captured and not approved yet: drafts, a credit note, and the receipts members paid.
void _seedCaptured(FakePurchaseRepository purchases, _Days d) {
  final today = d.today;
  final cleaning = demoPurchaseSuppliers[1];
  purchases
    ..add(
      demoPurchaseDocument(
        'demo-bill-rent',
        _bill,
        _draft,
        demoMeta(
          'LOY-${d.nextFirst.year}-${twoDigits(d.nextFirst.month)}',
          today,
          supplier: demoPurchaseSuppliers[0],
          dueOn: d.due(d.nextFirst),
        ),
        [demoBought(1, 'Rent of the premises', 222000, 20)],
      ),
    )
    ..add(
      demoPurchaseDocument(
        'demo-bill-energy',
        _bill,
        _draft,
        demoMeta(
          'EDL-0457',
          d.ago(4),
          supplier: demoPurchaseSuppliers[5],
          dueOn: d.inDays(12),
        ),
        [
          demoBought(1, 'Electricity, subscription', 1500, 5.5),
          demoBought(2, 'Electricity, 1,740 kWh', 30360, 20),
        ],
      ),
    )
    ..add(
      demoPurchaseDocument(
        'demo-bill-energy-unread',
        _bill,
        _draft,
        demoMeta('EAU-17', d.ago(1), dueOn: d.inDays(25)),
        [demoBought(1, 'Water, quarter', 8620, null, kind: 'unresolved')],
      ),
    )
    ..add(
      demoPurchaseDocument(
        'demo-credit-cleaning',
        PurchaseKind.creditNote,
        _draft,
        demoMeta('NC-AV-12', today, supplier: cleaning),
        [demoBought(1, 'Cleaning, missed visit', 2400, 20)],
      ),
    )
    ..add(
      demoPurchaseDocument(
        'demo-receipt-pending',
        PurchaseKind.memberReceipt,
        PurchaseState.pending,
        demoMeta('', today),
        [demoBought(1, 'Coffee beans', 3600, 5.5)],
      ),
    )
    ..add(
      demoPurchaseDocument(
        'demo-receipt-refused',
        PurchaseKind.memberReceipt,
        PurchaseState.rejected,
        demoMeta('', d.ago(6)),
        [demoBought(1, 'Tools', 9000, 20)],
      ),
    );
}

/// What a second person approved and is now owed, and the bill still waiting for one.
void _seedOwed(FakePurchaseRepository purchases, _Days d) {
  final cleaning = demoPurchaseSuppliers[1];
  purchases
    // Approved by a second person and now owed to the supplier: the cleaning
    // bill part-paid and an earlier bill settled; the bank charges are paid
    // in full, and the catering bill waits.
    ..addApprovedBill(
      demoPurchaseDocument(
        'demo-bill-cleaning',
        _bill,
        _draft,
        demoMeta('NC-8810', d.ago(9), supplier: cleaning, dueOn: d.inDays(20)),
        [demoBought(1, 'Cleaning, month', 14400, 20)],
      ),
      'demo-supplier-cleaning',
      payments: [
        SettlementAllocation(
          id: 'demo-sup-alloc-1',
          isReversal: false,
          amountCents: 10000,
          method: 'bank_transfer',
          reference: 'Wire NC-8810 (part)',
          paidOn: d.ago(3),
        ),
      ],
    )
    ..addApprovedBill(
      demoPurchaseDocument(
        'demo-bill-bank',
        _bill,
        _draft,
        demoMeta(
          'BQ-Q3',
          d.ago(15),
          supplier: demoPurchaseSuppliers[4],
          dueOn: d.inDays(5),
        ),
        [demoBought(1, 'Bank charges', 1500, 0)],
      ),
      'demo-supplier-bank',
      payments: [
        SettlementAllocation(
          id: 'demo-sup-alloc-2',
          isReversal: false,
          amountCents: 1500,
          method: 'card',
          reference: 'Direct debit',
          paidOn: d.ago(12),
        ),
      ],
    )
    // #4968 -- the roaster charged the 24 bags of the partly received order, 4 of which were rejected torn: the bill
    // is 21.60 against the 18.00 the 20 accepted bags come to, beyond the tolerance, so it stands held until the
    // owner releases it with a reason.
    ..addHeldBill(
      demoPurchaseDocument(
        'demo-bill-beans-held',
        _bill,
        _draft,
        demoMeta('TM-5512', d.ago(6), supplier: demoPurchaseSuppliers[3], dueOn: d.inDays(24)),
        [demoBought(1, 'Coffee beans, 24 bags', 2592, 20)],
      ),
      'demo-supplier-coffee',
      expectedCents: expectedPayableCents(acceptedCents: acceptedGoodsCents([(accepted: 20, unitPriceCents: 90)])),
    )
    // Approved and not paid yet: the first line of To pay.
    ..addApprovedBill(
      demoPurchaseDocument(
        'demo-bill-internet',
        _bill,
        _draft,
        demoMeta(
          'OT-2026-4380',
          d.ago(12),
          supplier: demoPurchaseSuppliers[2],
          dueOn: d.inDays(10),
        ),
        [demoBought(1, 'Internet and phone, month', 4790, 20)],
      ),
      'demo-supplier-telecom',
    )
    // Captured by Chiara and sent for approval: the owner decides it.
    ..addPendingBill(
      demoPurchaseDocument(
        'demo-bill-catering',
        _bill,
        _draft,
        demoMeta('TR-3321', d.ago(2), dueOn: d.inDays(30)),
        [demoBought(1, 'Catering, open evening', 22000, 10)],
      ),
    );
}

/// The earlier bill makes the same supplier's paid and part-paid states visible.
void _seedSettledCleaning(
  FakePurchaseRepository purchases,
  Supplier supplier,
  DateTime today,
) {
  DateTime ago(int days) => today.subtract(Duration(days: days));
  purchases.addApprovedBill(
    demoPurchaseDocument(
      'demo-bill-cleaning-paid',
      PurchaseKind.bill,
      PurchaseState.draft,
      demoMeta('NC-previous', ago(40), supplier: supplier, dueOn: ago(10)),
      [demoBought(1, 'Cleaning, previous month', 6000, 20)],
    ),
    'demo-supplier-cleaning',
    payments: [
      SettlementAllocation(
        id: 'demo-sup-alloc-cleaning-paid',
        isReversal: false,
        amountCents: 6000,
        method: 'bank_transfer',
        reference: 'Wire NC-previous',
        paidOn: ago(15),
      ),
    ],
  );
}

/// A yearly software licence billed in Swiss francs, sent for approval
/// with the rate it was entered at: the approver confirms the rate.
void seedDemoForeignBill(FakePurchaseRepository purchases, DateTime today) {
  final received = addCalendarDays(today, -5);
  final licence = demoPurchaseDocument(
    'demo-bill-licence-chf',
    PurchaseKind.bill,
    PurchaseState.draft,
    demoMeta('CH-2026-118', received, dueOn: addCalendarDays(today, 25)),
    [demoBought(1, 'Booking software, yearly licence', 48000, null)],
    currency: 'CHF',
  );
  purchases
    ..rememberRate(
      licence.summary,
      ExchangeRateEntry(
        rate: ExactDecimal.parse('1.0657'),
        rateDate: received,
        source: 'tax_authority',
      ),
    )
    ..addPendingBill(licence);
}
