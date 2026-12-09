// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a member's expense claim reimbursed in full, and what an offset against a claim does to the invoice it
// settles.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../time/calendar_days.dart';
import '../../data/demo_money.dart';
import '../../data/purchase_repository.dart';
import 'demo_purchase_documents.dart';
import 'demo_purchasing_domain.dart';

/// A receipt Chiara paid out of pocket, approved and reimbursed in full:
/// the end of a member's expense claim.
void seedDemoReimbursedReceipt(
  FakePurchaseRepository purchases,
  DateTime today,
) {
  final paidOn = addCalendarDays(today, -8);
  final receipt = demoPurchaseDocument(
    'demo-receipt-ink',
    PurchaseKind.memberReceipt,
    PurchaseState.approved,
    demoMeta('', addCalendarDays(today, -14)),
    [demoBought(1, 'Printer ink', 4200, 20)],
  );
  purchases
    ..add(receipt)
    ..payables.add(
      PayableRow(
        obligation: PurchaseObligation(
          id: 'demo-claim-ink',
          purchaseId: receipt.summary.id,
          creditorKind: CreditorKind.member,
          creditorId: 'member-3',
          amountCents: 4200,
          currency: 'EUR',
          paidCents: 4200,
          appliedCents: 0,
          remainingCents: 0,
          allocations: [
            SettlementAllocation(
              id: 'demo-allocation-ink',
              isReversal: false,
              amountCents: 4200,
              method: 'bank_transfer',
              reference: 'Reimbursement, printer ink',
              paidOn: paidOn,
            ),
          ],
        ),
        purchase: receipt.summary,
      ),
    )
    ..claimRates['demo-receipt-ink'] = 20;
}

/// An offset settles an invoice: a standing partial until the last cent.
void demoSettleOffset(
  DemoMoney money,
  String invoiceId,
  int cents,
  DateTime now,
) {
  final invoice = money.invoices.where((i) => i.id == invoiceId).firstOrNull;
  if (invoice == null) return;
  final paid = (money.invoiceMatchesStore[invoiceId]?.paidCents ?? 0) + cents;
  money.invoiceMatchesStore[invoiceId] = InvoiceMatch(
    invoiceId: invoiceId,
    paidCents: paid,
    resolution: paid >= invoice.totalCents ? 'exact' : 'under_accepted',
    note: paid >= invoice.totalCents
        ? ''
        : 'part offset against an expense claim',
    matchedAt: now,
    byName: 'Offset',
  );
}
