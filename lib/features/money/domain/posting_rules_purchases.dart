// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 — the purchase side of the posting rules: a supplier's bill and its
// payments, held to the server engine (`compute_postings`).
//
//   * supplier bill (approved, a supplier's): per line, Dr `expenses` (or,
//     for a line bought as equipment, stock, a prepayment or a deposit, its
//     own role, #2573) the net plus the tax that cannot be recovered, Dr `vat_input:<group>` the
//     recoverable tax / Cr `suppliers` the gross. A supplier's credit note
//     mirrors it, once it was applied, also when its bill was paid already
//     and the supplier owes all of it.
//   * supplier payment (a paid allocation on the supplier's payable, not
//     reversed): Dr `suppliers` / Cr `bank` on the day it was paid. A credit
//     note applied to the payable, the later use of what the supplier owes
//     and an offset move no money and book nothing here: both sides are
//     the supplier's account.
//   * the tax of a bought service that comes due with the money waits on
//     `vat_pending`; each day the bill is settled releases its share
//     (purchase_tax_points.dart). A credit note is settled whole on the day it
//     was applied, and a later use of it settles the later bill only.
//   * a taxed line without a rate or a deductible share, or with a tax off
//     its rate, blocks its bill (unclassifiedTax, named by the reference):
//     never guessed.
//
// A member's receipt (0524) is the same entry credited to the member's
// account (`customers`) instead of `suppliers`; the invoice that later nets
// that credit books no expense (posting_rules.dart), so it is booked once.
// A reimbursement paid to the member is Dr `customers` / Cr `bank`.
//
// A supplier's bill in another currency than the space's is booked, with
// its payments, in the space's currency at the rate recorded with it
// (`postingAtRate`); each line keeps its original amount. Without a recorded
// rate the bill and its payments block, named `reference (currency)`.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'posting_rules.dart';
import 'purchase.dart';
import 'purchase_tax_points.dart';

/// The postings of [purchases] on [book]. [groupOf] names the rate group of
/// a line's tax rate. A document in another currency than [functional] is
/// converted at its rate in [rates] (by document id).
List<Posting> purchasePostingsOf({
  required List<PurchaseDetail> purchases,
  required PostingBook book,
  required String Function(double percent) groupOf,
  String? functional,
  Map<String, FxRate> rates = const {},
}) => [
  for (final d in purchases)
    if (d.summary.state == PurchaseState.approved &&
        (d.summary.kind == PurchaseKind.memberReceipt ||
            d.booking.creditApplied ||
            d.summary.withdraws ||
            d.obligations.any(
              (o) => o.creditorKind == CreditorKind.supplier,
            ))) ...[
      ...?_inBookCurrency(
        d,
        [?_bill(d, book, groupOf), ..._payments(d, book)],
        book,
        functional,
        rates[d.summary.id],
      ),
      ..._released(d, book, groupOf, functional, rates[d.summary.id]),
    ],
];

/// The tax of the bought services of [d] released as the document is
/// settled: one entry per day and rate group, in the currency of the books.
/// It carries the number of the settlement it follows.
List<Posting> _released(
  PurchaseDetail d,
  PostingBook book,
  String Function(double) groupOf,
  String? functional,
  FxRate? rate,
) {
  final sums = <(DateTime, int, String), int>{};
  for (final t in purchaseTaxPointsOf(d, functional: functional, rate: rate)) {
    if (!t.released) continue;
    final key = (t.on, t.part, groupOf(t.percent));
    sums[key] = (sums[key] ?? 0) + t.deductibleCents;
  }
  final currency = functional ?? d.summary.currency;
  return [
    for (final MapEntry(key: (on, part, group), value: tax) in sums.entries)
      if (tax != 0)
        Posting(
          journal: PostingJournal.other,
          date: on,
          kind: PostingKind.vatRelease,
          part: part,
          documentId: d.summary.id,
          documentNumber: d.summary.reference,
          lines: [
            ?postingLine(
              BookRole.vatInput,
              book.code(BookRole.vatInput, on, qualifier: group.isEmpty ? null : group),
              AccountingAmount(currency, tax),
              debitSide: true,
              qualifier: group.isEmpty ? null : group,
            ),
            ?postingLine(
              BookRole.vatPending,
              book.code(BookRole.vatPending, on),
              AccountingAmount(currency, tax),
              debitSide: false,
            ),
          ],
        ),
  ];
}

/// [postings] of [d] in [functional] currency; null (and [d] named on
/// [book]) when [d] is in another currency and has no recorded [rate].
List<Posting>? _inBookCurrency(
  PurchaseDetail d,
  List<Posting> postings,
  PostingBook book,
  String? functional,
  FxRate? rate,
) {
  final currency = d.summary.currency.toUpperCase();
  if (functional == null || currency == functional || postings.isEmpty) {
    return postings;
  }
  if (rate == null ||
      rate.base.toUpperCase() != currency ||
      rate.quote.toUpperCase() != functional) {
    final named = d.summary.reference.isEmpty
        ? d.summary.id
        : d.summary.reference;
    book.block(PostingBlock.missingRate, '$named ($currency)');
    return null;
  }
  return [for (final p in postings) postingAtRate(p, rate)];
}

/// #2573 — what a line is for decides its debit: equipment, stock, a
/// prepayment or a deposit is not an operating cost, and an unmapped role
/// blocks; a line nobody classified stays an expense. Goods for resale are a
/// purchase of goods where [book] has an account for that on [day].
BookRole _debitRole(PurchasePurpose purpose, PostingBook book, DateTime day) => switch (purpose) {
  PurchasePurpose.asset => BookRole.fixedAssets,
  PurchasePurpose.stock => book.goodsRole(BookRole.purchasesGoods, BookRole.stock, day),
  PurchasePurpose.prepayment => BookRole.prepayments,
  PurchasePurpose.deposit => BookRole.deposits,
  PurchasePurpose.operating || PurchasePurpose.unresolved => BookRole.expenses,
};

AccountingAmount _amount(PurchaseDetail d, int minor) =>
    AccountingAmount(d.summary.currency, minor);

Posting? _bill(
  PurchaseDetail d,
  PostingBook book,
  String Function(double) groupOf,
) {
  final day = d.bookedOn;
  if (day == null) return null;
  // Tax that is not stated whole is never guessed: the bill waits, named.
  if (d.lines.any(
        (l) => (l.taxCents ?? 0) != 0 && l.recoverableTaxCents == null,
      ) ||
      countsPurchaseTax(d) &&
          (purchaseTaxProblem(d)?.blocksLedger ?? false)) {
    book.block(PostingBlock.unclassifiedTax, d.summary.reference);
    return null;
  }
  // A credit note mirrors its bill: the same lines, the other side.
  final sign = d.summary.kind == PurchaseKind.creditNote ? -1 : 1;
  final lines = <PostingLine>[];
  var gross = 0;
  for (final l in d.lines) {
    final tax = l.taxCents ?? 0;
    final recoverable = l.recoverableTaxCents ?? 0;
    final net = l.netCents ?? l.grossCents - tax;
    gross += l.grossCents;
    final group = l.taxRatePercent == null ? null : groupOf(l.taxRatePercent!);
    final debit = _debitRole(l.purpose, book, day);
    lines.addAll([
      ?postingLine(
        debit,
        book.code(debit, day),
        _amount(d, sign * (net + tax - recoverable)),
        debitSide: true,
      ),
      if (recoverable != 0)
        if (purchaseTaxWaits(d, l))
          ?postingLine(
            BookRole.vatPending,
            book.code(BookRole.vatPending, day),
            _amount(d, sign * recoverable),
            debitSide: true,
          )
        else
          ?postingLine(
            BookRole.vatInput,
            book.code(BookRole.vatInput, day, qualifier: group),
            _amount(d, sign * recoverable),
            debitSide: true,
            qualifier: group,
          ),
    ]);
  }
  final member = d.summary.kind == PurchaseKind.memberReceipt;
  final owed = member ? BookRole.customers : BookRole.suppliers;
  final creditor = postingLine(
    owed,
    book.code(owed, day),
    _amount(d, sign * gross),
    debitSide: false,
  );
  if (creditor != null) lines.add(creditor);
  return Posting(
    journal: PostingJournal.purchases,
    date: day,
    kind: member
        ? PostingKind.memberReceipt
        : d.summary.withdraws
        ? PostingKind.supplierBillWithdrawn
        : sign < 0
        ? PostingKind.supplierCreditNote
        : PostingKind.supplierBill,
    documentId: d.summary.id,
    documentNumber: d.summary.reference,
    lines: lines,
  );
}

List<Posting> _payments(PurchaseDetail d, PostingBook book) => [
  for (final o in d.obligations)
    for (final a in o.allocations)
      if (a.paidOn case final day?
          when !a.isReversal && !a.isOffset && !a.isCredit && !a.reversed)
        _paid(d, o.creditorKind, a.amountCents, day, book),
];

/// [cents] paid to the creditor of [d] on [day]: a supplier, or the member
/// whose receipt it reimburses.
Posting _paid(
  PurchaseDetail d,
  CreditorKind creditor,
  int cents,
  DateTime day,
  PostingBook book,
) {
  final member = creditor == CreditorKind.member;
  final owed = member ? BookRole.customers : BookRole.suppliers;
  return Posting(
    journal: PostingJournal.bank,
    date: day,
    kind: member ? PostingKind.reimbursement : PostingKind.supplierPayment,
    documentId: d.summary.id,
    documentNumber: d.summary.reference,
    lines: [
      ?postingLine(
        owed,
        book.code(owed, day),
        _amount(d, cents),
        debitSide: true,
      ),
      ?postingLine(
        BookRole.bank,
        book.code(BookRole.bank, day),
        _amount(d, cents),
        debitSide: false,
      ),
    ],
  );
}
