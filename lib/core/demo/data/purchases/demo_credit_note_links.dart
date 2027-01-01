// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a supplier's credit note and its bill know of each other in the Demo, as `purchase_detail_v1` reads them: the page of
// the note names the bill, the page of the bill lists its notes.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchases_domain.dart';

/// The bill that the draft [draft] corrects, refused as `save_purchase_draft_v1` refuses it when it is no bill of the space
/// or in another currency; null for a draft that corrects none.
PurchaseDetail? demoCorrectedBill(DemoPurchaseBook b, PurchaseDraft draft) {
  if (draft is! SupplierCreditNoteDraft) return null;
  final at = b.doc(draft.billId);
  if (at < 0 || b.held[at].summary.kind != PurchaseKind.bill) {
    throw demoFieldRefused('original_document_id', 'unknown', 'a credit note reverses a bill of this space');
  }
  final bill = b.held[at];
  String named(String? currency) => currency == null || currency.isEmpty ? b.functionalCurrency : currency;
  if (named(bill.summary.currency) != named(draft.currency)) {
    throw demoFieldRefused('currency', 'not_of_the_bill', 'a credit note is in the currency of its bill');
  }
  return bill;
}

/// The document [d] with the bill it corrects, or the notes that correct it, and the [rule] on who may apply a note for it.
PurchaseDetail demoWithNoteLinks(DemoPurchaseBook b, PurchaseDetail d, {CreditNoteRule? rule}) {
  final named = d.originalDocumentId == null ? -1 : b.doc(d.originalDocumentId!);
  final bill = named < 0 ? null : b.held[named].summary;
  // the oldest paper first, one without a date last
  final notes = [
    for (final n in b.held)
      if (n.originalDocumentId == d.summary.id && n.summary.isCreditNote) n,
  ]..sort((x, y) => (x.summary.originalDate ?? DateTime(9999)).compareTo(y.summary.originalDate ?? DateTime(9999)));
  return demoWithObligations(
    d,
    d.obligations,
    links: (
      bill: bill == null ? null : CorrectedBill(id: bill.id, reference: bill.reference, date: bill.originalDate),
      notes: [for (final n in notes) _listed(n)],
      rule: rule,
    ),
  );
}

/// The note [n] as the page of its bill lists it.
BillCreditNote _listed(PurchaseDetail n) => BillCreditNote(
  id: n.summary.id,
  reference: n.summary.reference,
  grossCents: n.grossCents,
  date: n.summary.originalDate,
  applied: n.summary.state == PurchaseState.approved,
  withdrawn: const {PurchaseState.rejected, PurchaseState.cancelled}.contains(n.summary.state),
  lines: [
    for (final l in n.lines)
      if (!l.priceOnly)
        (
          description: l.description,
          quantity: ExactQuantity.tryParse(l.quantity.toString()).value ?? ExactQuantity.zero,
          unit: l.unit,
          grossCents: l.grossCents,
        ),
  ],
  prices: [
    for (final l in n.lines)
      if (l.priceOnly) (description: l.description, unit: l.unit, netCents: l.netCents, grossCents: l.grossCents),
  ],
);
