// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the purchases' pure rules, as the server states them: a claim of the demo space, an obligation restated
// after a settlement, a document in another state, a supplier's payable once a bill is approved, a reversal.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../../../time/calendar_days.dart';
import 'demo_purchase_book.dart' show DemoCategory;
import 'demo_purchases_domain.dart';

/// The day the demo claims arrived: three weeks before [today], by the calendar.
DateTime? demoThreeWeeksBefore(DateTime? today) =>
    today == null ? null : addCalendarDays(today, -21);

/// A member's approved claim of [amount] for [category], with what was [settled] of it so far.
PayableRow demoClaimRow(
  String id,
  String member,
  int amount,
  String category, {
  ({int paid, List<SettlementAllocation> allocations, DateTime? received})
  settled = (
    paid: 0,
    allocations: const [],
    received: null,
  ),
}) => PayableRow(
  obligation: PurchaseObligation(
    id: id,
    purchaseId: 'p-$id',
    creditorKind: CreditorKind.member,
    creditorId: member,
    amountCents: amount,
    currency: 'EUR',
    paidCents: settled.paid,
    appliedCents: 0,
    remainingCents: amount - settled.paid,
    allocations: settled.allocations,
  ),
  purchase: PurchaseSummary(
    id: 'p-$id',
    kind: PurchaseKind.memberReceipt,
    state: PurchaseState.approved,
    category: category,
    reference: '',
    currency: 'EUR',
    grossCents: amount,
    receivedOn: settled.received,
  ),
);

/// [o] with [paid] settled through [allocations], at its next revision.
PurchaseObligation demoRestate(
  PurchaseObligation o, {
  required int paid,
  required List<SettlementAllocation> allocations,
  ObligationState? state,
  ObligationHold? hold,
  PurchaseWithdrawal? withdrawal,
}) => PurchaseObligation(
  id: o.id,
  purchaseId: o.purchaseId,
  creditorKind: o.creditorKind,
  creditorId: o.creditorId,
  creditorName: o.creditorName,
  amountCents: o.amountCents,
  currency: o.currency,
  state: state ?? o.state,
  dueOn: o.dueOn,
  paidCents: paid,
  appliedCents: o.appliedCents,
  remainingCents: o.amountCents - paid - o.appliedCents,
  revision: o.revision + 1,
  mine: o.mine,
  allocations: allocations,
  appliedInvoice: o.appliedInvoice,
  hold: hold ?? o.hold,
  withdrawal: withdrawal ?? o.withdrawal,
);

/// [o] at the same revision, with the credit [notes] applied to its bill.
PurchaseObligation demoWithNotes(PurchaseObligation o, List<SupplierCredit> notes) => PurchaseObligation(
  id: o.id,
  purchaseId: o.purchaseId,
  creditorKind: o.creditorKind,
  creditorId: o.creditorId,
  creditorName: o.creditorName,
  amountCents: o.amountCents,
  currency: o.currency,
  state: o.state,
  dueOn: o.dueOn,
  paidCents: o.paidCents,
  appliedCents: o.appliedCents,
  remainingCents: o.remainingCents,
  revision: o.revision,
  mine: o.mine,
  own: o.own,
  allocations: o.allocations,
  appliedInvoice: o.appliedInvoice,
  hold: o.hold,
  creditNotes: notes,
  withdrawal: o.withdrawal,
);

/// #4968 -- [o] held for a variance, [expectedCents] being what the accepted goods came to.
PurchaseObligation demoHeld(PurchaseObligation o, int expectedCents) => demoRestate(
  o,
  paid: o.paidCents,
  allocations: o.allocations,
  state: ObligationState.held,
  hold: ObligationHold(reason: ObligationHold.variance, expectedCents: expectedCents),
);

/// [d] in [state], everything else as it was.
PurchaseDetail demoInState(PurchaseDetail d, PurchaseState state) => _restated(d, state: state);

/// The bill [d], withdrawn [by] what took its place; everything else as it was.
PurchaseDetail demoWithdrawn(PurchaseDetail d, PurchaseWithdrawal by) => _restated(d, withdrawal: by);

/// The draft [d] filed under [categoryId] (null: none), as `set_purchase_category_v1` stores it: its next revision,
/// the category's [text] beside the id (empty for none), everything else as it was.
PurchaseDetail demoRefiled(PurchaseDetail d, String? categoryId, {String text = ''}) =>
    _restated(d, category: (id: categoryId, text: text), revision: d.revision + 1);

/// [d] with the parts given changed. [category] is a record so that "file it under none" (an id of null) differs
/// from "leave it" (no record); its text replaces the old one, since every reader of the text reads the category held.
PurchaseDetail _restated(
  PurchaseDetail d, {
  PurchaseState? state,
  ({String? id, String text})? category,
  int? revision,
  PurchaseWithdrawal? withdrawal,
}) {
  final x = d.summary;
  return PurchaseDetail(
    summary: PurchaseSummary(
      id: x.id,
      kind: x.kind,
      state: state ?? x.state,
      category: category == null ? x.category : category.text,
      reference: x.reference,
      currency: x.currency,
      grossCents: x.grossCents,
      receivedOn: x.receivedOn,
      originalDate: x.originalDate,
      supplierId: x.supplierId,
      categoryId: category == null ? x.categoryId : category.id,
      legacy: x.legacy,
      withdrawal: withdrawal ?? x.withdrawal,
    ),
    revision: revision ?? d.revision,
    lines: d.lines,
    sources: d.sources,
    supplierName: d.supplierName,
    supplierNumber: d.supplierNumber,
    dueOn: d.dueOn,
    originalDocumentId: d.originalDocumentId,
  );
}

/// [d] as its detail reads, with the [obligations] it gave rise to, what the books take from it ([booking]) and, for an
/// applied credit note, what it did ([credit]).
PurchaseDetail demoWithObligations(
  PurchaseDetail d,
  List<PurchaseObligation> obligations, {
  PurchaseBooking? booking,
  SupplierCredit? credit,
  CreditedGoods? creditedGoods,
  ({CorrectedBill? bill, List<BillCreditNote> notes, CreditNoteRule? rule})? links,
}) => PurchaseDetail(
  summary: d.summary,
  revision: d.revision,
  lines: d.lines,
  sources: d.sources,
  obligations: obligations,
  supplierName: d.supplierName,
  supplierNumber: d.supplierNumber,
  dueOn: d.dueOn,
  booking: booking ?? d.booking,
  originalDocumentId: d.originalDocumentId,
  credit: credit ?? d.credit,
  correctedBill: links?.bill ?? d.correctedBill,
  creditNotes: links?.notes ?? d.creditNotes,
  creditNoteRule: links?.rule ?? d.creditNoteRule,
  creditedGoods: creditedGoods ?? d.creditedGoods,
);

/// What the approved bill [bill] owes its supplier [supplierId] in [currency], [paid] of it through [payments].
PayableRow demoSupplierPayable(
  PurchaseDetail bill,
  String supplierId, {
  required String currency,
  List<SettlementAllocation> payments = const [],
}) {
  final paid = payments.fold(0, (s, p) => s + p.amountCents);
  return PayableRow(
    obligation: PurchaseObligation(
      id: 'demo-payable-${bill.summary.id}',
      purchaseId: bill.summary.id,
      creditorKind: CreditorKind.supplier,
      creditorId: supplierId,
      creditorName: bill.supplierName,
      amountCents: bill.grossCents,
      currency: currency,
      dueOn: bill.dueOn,
      paidCents: paid,
      appliedCents: 0,
      remainingCents: bill.grossCents - paid,
      allocations: payments,
    ),
    purchase: bill.summary,
  );
}

/// The allocations of [o] once [a] is reversed for [reason]: [a] marked reversed, and its reversal after them.
List<SettlementAllocation> demoReversed(
  PurchaseObligation o,
  SettlementAllocation a,
  String reason,
) => [
  for (final x in o.allocations)
    if (x.id == a.id)
      SettlementAllocation(
        id: x.id,
        isReversal: false,
        isCredit: x.isCredit,
        amountCents: x.amountCents,
        method: x.method,
        reference: x.reference,
        paidOn: x.paidOn,
        reversed: true,
        supplierCreditId: x.supplierCreditId,
      )
    else
      x,
  SettlementAllocation(
    id: 'demo-reversal-${o.allocations.length + 1}',
    isReversal: true,
    amountCents: -a.amountCents,
    method: a.method,
    reference: reason,
    supplierCreditId: a.supplierCreditId,
  ),
];

/// A refusal of the Demo's purchases, coded as the server codes it, with the server's [details] when it sends any.
PostgrestException demoRefused(String code, String message, [Map<String, Object?>? details]) =>
    PostgrestException(message: message, code: code, details: details == null ? null : jsonEncode(details));

/// Refuses the supplier's document [d] whose tax is more than a cent off a line's rate, naming the line, as the server
/// does when a bill is sent or a credit note is set against its bill.
void demoRefuseTaxOffRate(PurchaseDetail d) {
  for (final (n, l) in d.lines.indexed) {
    if (l.taxRatePercent case final rate? when purchaseTaxOffRate(l.grossCents, rate, l.taxCents ?? 0)) {
      throw demoFieldRefused('lines[$n].tax_cents', 'not_the_rate', 'the tax of a line does not follow from its rate');
    }
  }
}

/// The refusal of [field] for [reason], with the server's code and detail for a named field and what else it says
/// there ([more], such as the most that is possible).
PostgrestException demoFieldRefused(
  String field,
  String reason,
  String message, [
  Map<String, Object?> more = const {},
]) => demoRefused(DkCode.dkg11, message, {'field': field, 'reason': reason, ...more});

/// Refuses a [draft] whose own kind is a supplier bill or credit note when the actor [mayCapture] none, as
/// `save_purchase_draft_v1` does (DKN01) before it looks for the document the draft names: a new
/// draft and an edit alike, so a member without the right neither creates a bill nor learns which ids exist. A member
/// receipt passes; whether the document it edits is a bill is asked later, by `demoRefuseDraftEdit`.
void demoRefuseDraftKind(PurchaseDraft draft, {required bool mayCapture}) {
  if (draft.kind != PurchaseKind.memberReceipt && !mayCapture) {
    throw demoRefused(DkCode.dkn01, 'not allowed to capture supplier bills');
  }
}

/// Refuses the save of [draft] over the document [heldAt] in [held] (-1: none) as `save_purchase_draft_v1` refuses an
/// edit, in its order: an unknown purchase and a change of kind (DKG11, the field named), a document no longer a draft
/// (DKD01), a stale revision (DK409), and without the right (DKN01): a member receipt [submitter]
/// did not save when [actor] is someone else, a supplier bill or credit note when the actor [mayCapture] none, a change
/// of kind, a document no longer a draft, a stale revision. Returns normally when the save may go on to its category.
void demoRefuseDraftEdit(
  List<PurchaseDetail> held,
  int heldAt,
  PurchaseDraft draft, {
  required String? submitter,
  required String actor,
  required bool mayCapture,
}) {
  PostgrestException refused(String message) => demoRefused(DkCode.dkn01, message);
  if (heldAt < 0) throw demoFieldRefused('purchase', 'unknown', 'unknown purchase');
  final d = held[heldAt];
  // a receipt handed over without a saver names no one, so nobody is refused it
  if (d.summary.kind == PurchaseKind.memberReceipt && submitter != null && submitter != actor) {
    throw refused('not your purchase');
  }
  // the held document's kind is asked, not the draft's: a receipt sent over a bill still edits a bill
  if (d.summary.kind != PurchaseKind.memberReceipt && !mayCapture) {
    throw refused('not allowed to capture supplier bills');
  }
  if (d.summary.kind != draft.kind) throw demoFieldRefused('kind', 'changed', 'the kind of a purchase does not change');
  if (d.summary.state != PurchaseState.draft) throw demoRefused(DkCode.dkd01, 'only a draft can be edited');
  if (d.revision != draft.expectedRevision) throw demoRefused(DkCode.dk409, 'stale revision');
}

/// Refuses a new [draft] (one naming no document) sent with a revision other than 0, as `save_purchase_draft_v1`
/// does (DK409): a draft not yet saved holds no revision, so any other one was read elsewhere.
/// Checked before its category, as on the server.
void demoRefuseNewDraft(PurchaseDraft draft) {
  if (draft.expectedRevision != 0) throw demoRefused(DkCode.dk409, 'stale revision');
}

/// The category a purchase is filed under, by the server's one rule at every door (`expense_category_resolve`): named
/// by its [id] when one is given, otherwise by the [text] read as a code (trimmed, case-folded), as a member receipt
/// names it. It is one of the business's own [offered] categories and active, or the retired one the draft already
/// [held]; anything else is refused with DKX01 and the reason the app reads. Returns null when nothing is named (a
/// draft not yet filed) or when [offered] is null (the space wired no categories: a test), so nothing is checked.
DemoCategory? demoResolveCategory(List<DemoCategory>? offered, {String? id, String text = '', required String? held}) {
  final code = text.trim().toLowerCase();
  if (offered == null || (id == null && code.isEmpty)) return null;
  // an id wins over the text, as on the server: a bill names its category by id and sends no text
  final named = offered.where((c) => id != null ? c.id == id : c.code == code).firstOrNull;
  // the held one stays allowed once retired, so a draft saved again keeps what it was filed under; any other
  // retired pick is refused, or a retired category would come back through the draft save
  if (named == null || (named.retired && named.id != held)) {
    throw const PostgrestException(
      message: 'expense_category_unknown',
      code: DkCode.dkx01,
      details: 'expense_category_unknown',
    );
  }
  return named;
}
