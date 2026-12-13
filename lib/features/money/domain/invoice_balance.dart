// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4892 — where an invoice stands and what it still owes, as pure domain
// code: the screens (through invoice_status.dart, which re-exports it), the
// printed documents and the reminders read this one definition.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// Where an invoice stands in the 0067 lifecycle. Derived from the
/// document plus its match — ONE definition, used by the archive rows,
/// the open cards and the detail sheet, so a badge can never say one
/// thing on one screen and another elsewhere.
enum InvoiceLifecycle {
  /// Issued, waiting for its payment. The only state that still accepts
  /// reminders, correction and matching.
  open,

  /// Matched, but a validation quorum has not decided yet (0067).
  awaitingValidation,

  /// Matched and standing — DEFINITIVE (0068): no void, no replacement.
  paid,

  /// Matched to a payment that did NOT cover the whole invoice
  /// (resolution `under_accepted`) and the remainder NOT yet written
  /// off (#504): the invoice is STILL OPEN — the rest is owed until an
  /// explicit, validated cancellation.
  partiallyPaid,

  /// Partially paid AND the outstanding remainder was cancelled through
  /// the validation framework (#504) — only now is it archived.
  remainderCancelled,

  /// A NEGATIVE document (credit note, #508) the workspace refunded:
  /// the payout is booked and the avoir is closed.
  refunded,

  /// Tagged erroneous (0061); a replacement may carry the corrected data.
  erroneous,

  /// #4959 -- matched under a resolution this app does not know (a newer server): neither paid nor owing a figure it
  /// could only invent. Its remainder is unknown, nothing is collected or reminded, until it is verified.
  unverified,
}

InvoiceLifecycle invoiceLifecycleOf(Invoice invoice, InvoiceMatch? match) {
  if (invoice.isVoided) return InvoiceLifecycle.erroneous;
  if (match == null) return InvoiceLifecycle.open;
  if (match.pending) return InvoiceLifecycle.awaitingValidation;
  return switch (match.settles) {
    MatchResolution.refunded => InvoiceLifecycle.refunded,
    MatchResolution.underAccepted =>
      match.writeoffAt == null
          ? InvoiceLifecycle.partiallyPaid
          : InvoiceLifecycle.remainderCancelled,
    MatchResolution.exact ||
    MatchResolution.overCreditNote ||
    MatchResolution.overForced => InvoiceLifecycle.paid,
    // #4959 -- a resolution this app does not know is not read as paid: awaiting verification.
    MatchResolution.unknown => InvoiceLifecycle.unverified,
  };
}

/// #4854 — what an invoice still owes, the ONE definition every surface
/// reads (the register, the invoice rows and sheet, the statement at the
/// desk and on the phone): its total less what was paid and what its credit
/// notes credited. Positive [remainingCents] = still to pay; negative = the
/// workspace owes a refund (an open credit note, #508); zero = settled.
class InvoiceBalance {
  const InvoiceBalance({
    required this.totalCents,
    required this.paidCents,
    required this.creditedCents,
    required this.remainingCents,
    this.remainingUnknown = false,
  });

  final int totalCents;

  /// What a STANDING match paid; a payment awaiting validation pays nothing yet.
  final int paidCents;

  /// What the live credit notes citing the invoice gave back, as a positive amount.
  final int creditedCents;
  final int remainingCents;

  /// #4959 -- matched under a resolution this app does not know: what remains is not known (never 0, never invented);
  /// [remainingCents] is 0 so nothing is collected or reminded until it is verified.
  final bool remainingUnknown;

  /// Something was paid or credited and something is still left: the
  /// reader is shown what was paid and what remains, not only the total.
  bool get showsRemainder =>
      remainingUnknown || totalCents > 0 && remainingCents != 0 && (paidCents > 0 || creditedCents > 0);

  /// #4892 — a payment or a credit changed what is owed: a printed document
  /// states the total, what was credited and paid, and what remains, a zero
  /// included (paper carries no status chip); otherwise the total is the
  /// balance due, as it always printed.
  bool get moved =>
      remainingCents != totalCents && (paidCents != 0 || creditedCents != 0);
}

/// The balance of [invoice] under [match]; [all] holds its credit notes
/// (#4558, `creditOfInvoiceId`). Open or awaiting validation: the total less
/// what was credited (a pending payment does not make the balance disappear);
/// partly paid: less the confirmed part too; paid, written off, refunded or
/// erroneous: nothing. An invoice never owes less than nothing because of a
/// credit — a credit beyond what is owed is the credit note's own refund.
InvoiceBalance invoiceBalanceOf(
  Invoice invoice,
  InvoiceMatch? match, {
  Iterable<Invoice> all = const [],
}) {
  final lifecycle = invoiceLifecycleOf(invoice, match);
  final paid = match == null || match.pending ? 0 : match.paidCents;
  final credited = invoice.totalCents <= 0
      ? 0
      : -all
          .where((c) => c.creditOfInvoiceId == invoice.id && !c.isVoided)
          .fold<int>(0, (sum, c) => sum + c.totalCents);
  final owed = switch (lifecycle) {
    InvoiceLifecycle.open ||
    InvoiceLifecycle.awaitingValidation =>
      invoice.totalCents - credited,
    InvoiceLifecycle.partiallyPaid => invoice.totalCents - paid - credited,
    _ => 0,
  };
  return InvoiceBalance(
    totalCents: invoice.totalCents,
    paidCents: paid,
    creditedCents: credited,
    remainingCents: invoice.totalCents > 0 && owed < 0 ? 0 : owed,
    remainingUnknown: lifecycle == InvoiceLifecycle.unverified,
  );
}

/// #4851 — the month's balance as the member reads it, one rule for the
/// phone and the desk, signed as the statement (negative = owed): once an
/// invoice covers the month, what that invoice still owes; before, the
/// statement's own ledger balance.
int monthBalanceCents(int statementBalanceCents, PeriodSettlement? settlement) =>
    settlement == null ? statementBalanceCents : -settlement.monthRemainingCents;

/// How one billing PERIOD stands once an invoice covers it (#510): the
/// covering document, its lifecycle, and its [InvoiceBalance].
typedef PeriodSettlement = ({
  Invoice invoice,
  InvoiceMatch? match,
  InvoiceLifecycle lifecycle,
  InvoiceBalance balance,

  /// #4957 -- what EVERY effective document of the month still owes (an April subscription unpaid beside a paid April
  /// usage still owes the subscription): the month's balance, while [invoice] is the latest document shown.
  int monthRemainingCents,

  /// #4957 -- every effective document of the month, oldest first, each with its own state and balance: the bill's
  /// breakdown. A credit note linked to an invoice is inside that invoice's balance, not a document of its own here.
  List<PeriodDocument> documents,
});

/// One effective document of a month as its member reads it (#4957).
typedef PeriodDocument = ({Invoice invoice, InvoiceLifecycle lifecycle, InvoiceBalance balance});

/// The settlement of [period], or null while no invoice covers it (the
/// raw ledger balance stays authoritative then). Voided and replaced
/// documents don't count; if several cover the month, the latest is the one shown, and the month's balance is what all
/// of them still owe (#4957: [PeriodSettlement.monthRemainingCents]).
///
/// This is the member-side twin of the hub's open list: once the month
/// is INVOICED the debt lives on the document — the payment that
/// settles it is usually recorded in a LATER month, so the month's own
/// ledger arithmetic can never read settled (#510).
///
/// #4957 -- with [currency], a document in another currency is not of this month's bill: amounts in two currencies are
/// never added.
PeriodSettlement? settlementOfPeriod(
  String period,
  String memberId,
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches, {
  String? currency,
}) {
  final replaced = {for (final i in invoices) ?i.replacesInvoiceId};
  Invoice? covering;
  var remaining = 0;
  final documents = <PeriodDocument>[];
  for (final invoice in invoices) {
    // The member filter matters for ADMINS: their RLS scope holds the
    // whole workspace's archive, but their own bill must only ever
    // reflect their own documents.
    if (invoice.isVoided ||
        replaced.contains(invoice.id) ||
        invoice.memberId != memberId ||
        invoice.period != period ||
        (currency != null && invoice.currency != currency)) {
      continue;
    }
    if (covering == null || invoice.issuedAt.isAfter(covering.issuedAt)) {
      covering = invoice;
    }
    // A credit note linked to an invoice is already subtracted from it (invoiceBalanceOf): counted once.
    if (invoice.creditOfInvoiceId == null) {
      final balance = invoiceBalanceOf(invoice, matches[invoice.id], all: invoices);
      remaining += balance.remainingCents;
      documents.add((invoice: invoice, lifecycle: invoiceLifecycleOf(invoice, matches[invoice.id]), balance: balance));
    }
  }
  if (covering == null) return null;
  final match = matches[covering.id];
  return (
    invoice: covering,
    match: match,
    lifecycle: invoiceLifecycleOf(covering, match),
    balance: invoiceBalanceOf(covering, match, all: invoices),
    monthRemainingCents: remaining,
    documents: documents..sort((a, b) => a.invoice.issuedAt.compareTo(b.invoice.issuedAt)),
  );
}

/// #4959 -- a document of the month awaits verification: what it still owes is not in the month's balance, and every
/// surface that states that balance says so.
bool monthCoverageIncomplete(PeriodSettlement? settlement) =>
    settlement != null && monthBalanceOf(settlement).remainingUnknown;

/// #4957 -- the month's balance as one [InvoiceBalance]: every document of [settlement] added up (what they total, what
/// was paid and credited on them, what they still owe), so a printed statement states paid and credited for the same
/// documents its balance counts. A settlement without its documents reads its covering invoice's balance.
InvoiceBalance monthBalanceOf(PeriodSettlement settlement) {
  final documents = settlement.documents;
  if (documents.isEmpty) return settlement.balance;
  var total = 0, paid = 0, credited = 0, remaining = 0;
  var unknown = false;
  for (final d in documents) {
    total += d.balance.totalCents;
    paid += d.balance.paidCents;
    credited += d.balance.creditedCents;
    remaining += d.balance.remainingCents;
    unknown = unknown || d.balance.remainingUnknown;
  }
  return InvoiceBalance(
    totalCents: total,
    paidCents: paid,
    creditedCents: credited,
    remainingCents: remaining,
    remainingUnknown: unknown,
  );
}
