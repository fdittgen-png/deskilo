// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4892 — where an invoice stands and what it still owes, as pure domain
// code: the screens (through invoice_status.dart, which re-exports it), the
// printed documents and the reminders read this one definition.
import 'dart:math' as math;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'month_unbilled.dart';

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

  /// An invoice its payments and its credit notes settle together: neither covers it alone, nothing is owed any more.
  settledWithCredit,

  /// An invoice its credit notes took back whole: nothing is owed on it, whatever was paid before.
  credited,

  /// A credit note that lowered what its invoice owes: nothing is to be paid back on it.
  takenOffInvoice,
}

/// The lifecycle of [invoice] under [match]. [all] holds the documents its credit notes (for a credit note: the invoice
/// it credits) are read from, [matches] their matches by document: without them an invoice reads as if nothing was
/// credited, a credit note as if all of it was to be paid back.
InvoiceLifecycle invoiceLifecycleOf(
  Invoice invoice,
  InvoiceMatch? match, {
  Iterable<Invoice> all = const [],
  Map<String, InvoiceMatch> matches = const {},
}) {
  if (invoice.isVoided) return InvoiceLifecycle.erroneous;
  if (match != null && match.pending) return InvoiceLifecycle.awaitingValidation;
  if (match != null) {
    switch (match.settles) {
      case MatchResolution.refunded:
        // Paid back in part: the rest stays open until all of it is given back.
        return creditNoteRefundDueCents(invoice, all: all, matches: {...matches, invoice.id: match}) > 0
            ? InvoiceLifecycle.open
            : InvoiceLifecycle.refunded;
      case MatchResolution.unknown:
        // #4959 -- a resolution this app does not know is not read as paid: awaiting verification.
        return InvoiceLifecycle.unverified;
      case MatchResolution.underAccepted ||
          MatchResolution.exact ||
          MatchResolution.overCreditNote ||
          MatchResolution.overForced:
        break;
    }
    if (match.writeoffAt != null) return InvoiceLifecycle.remainderCancelled;
  }
  if (invoice.isCreditNote) {
    return creditNoteRefundDueCents(invoice, all: all, matches: matches) > 0
        ? InvoiceLifecycle.open
        : InvoiceLifecycle.takenOffInvoice;
  }
  final credited = liveCreditNotesOf(invoice, all).fold(0, (sum, c) => sum - c.totalCents);
  if (credited > 0 && credited >= invoice.totalCents) return InvoiceLifecycle.credited;
  if (match == null) return InvoiceLifecycle.open;
  // The figures decide, not the word of the match: a credit note cancelled after its invoice was settled leaves the
  // invoice partly paid again, and one issued after a part was paid can settle it.
  if (_settledCents(invoice, match, all, matches) < invoice.totalCents) return InvoiceLifecycle.partiallyPaid;
  return match.paidCents >= invoice.totalCents ? InvoiceLifecycle.paid : InvoiceLifecycle.settledWithCredit;
}

/// The live credit notes of [invoice] among [all], the ones the server counts: not cancelled, in the invoice's currency,
/// and not carried by a settlement.
Iterable<Invoice> liveCreditNotesOf(Invoice invoice, Iterable<Invoice> all) => all.where(
  (c) =>
      c.creditOfInvoiceId == invoice.id &&
      c.isCreditNote &&
      c.currency == invoice.currency &&
      !c.isVoided &&
      c.settledByInvoiceId == null,
);

/// What of credit note [note] is not paid back; a payout that awaits its approval counts as paid back.
int _notPaidBack(Invoice note, Map<String, InvoiceMatch> matches) {
  final match = matches[note.id];
  return -note.totalCents - (match?.settles == MatchResolution.refunded ? match!.paidCents.abs() : 0);
}

/// What the live credit notes of [invoice] take off it, less what was paid back on them.
int _creditedCents(Invoice invoice, Iterable<Invoice> all, Map<String, InvoiceMatch> matches) =>
    liveCreditNotesOf(invoice, all).fold(0, (sum, c) => sum + _notPaidBack(c, matches));

/// What of the payment of [invoice] was kept as a credit on the customer's account: what it paid above the amount due
/// when it was matched. The app does not read the credit itself, so the amount due on that day is worked out again from
/// the credit notes that stood then.
int _keptCents(Invoice invoice, InvoiceMatch match, Iterable<Invoice> all, Map<String, InvoiceMatch> matches) {
  if (match.settles != MatchResolution.overCreditNote) return 0;
  bool stood(DateTime at) => !at.isAfter(match.matchedAt);
  var due = invoice.totalCents;
  for (final c in all) {
    final voided = c.voidedAt;
    if (c.creditOfInvoiceId != invoice.id ||
        c.totalCents >= 0 ||
        c.currency != invoice.currency ||
        !stood(c.issuedAt) ||
        (voided != null && stood(voided))) {
      continue;
    }
    final back = matches[c.id];
    due += c.totalCents;
    if (back != null && back.settles == MatchResolution.refunded && stood(back.matchedAt)) due += back.paidCents.abs();
  }
  return math.max(0, match.paidCents - math.max(0, due));
}

/// What is settled of [invoice], as the server's `invoice_settled_cents`: what its credit notes took off and what its
/// standing match paid, less what of that was kept as a credit.
int _settledCents(
  Invoice invoice,
  InvoiceMatch? match,
  Iterable<Invoice> all,
  Map<String, InvoiceMatch> matches,
) {
  final credited = _creditedCents(invoice, all, matches);
  if (match == null || match.pending) return credited;
  return credited + match.paidCents - _keptCents(invoice, match, all, matches);
}

/// What is to be paid back on credit note [note], as the server's `credit_note_refund_due_cents`: what its invoice has
/// beyond its total, the newest credit note first, at most its own amount. One that names no invoice, or whose invoice a
/// settlement carries, is to be paid back whole.
int creditNoteRefundDueCents(
  Invoice note, {
  required Iterable<Invoice> all,
  required Map<String, InvoiceMatch> matches,
}) {
  if (note.totalCents >= 0 || note.isVoided || note.settledByInvoiceId != null) return 0;
  final own = _notPaidBack(note, matches);
  final credited = all.where((i) => i.id == note.creditOfInvoiceId).firstOrNull;
  if (credited == null || credited.settledByInvoiceId != null) return math.max(0, own);
  final newer = liveCreditNotesOf(credited, all)
      .where((c) => switch (c.issuedAt.compareTo(note.issuedAt)) {
        0 => c.id.compareTo(note.id) > 0,
        final later => later > 0,
      })
      .fold(0, (sum, c) => sum + _notPaidBack(c, matches));
  final beyond = _settledCents(credited, matches[credited.id], all, matches) - credited.totalCents - newer;
  return math.max(0, math.min(own, beyond));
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
    this.pendingCents = 0,
    this.remainingUnknown = false,
  });

  final int totalCents;

  /// What a STANDING match paid; a payment awaiting validation pays nothing yet.
  final int paidCents;

  /// What the live credit notes citing the invoice took off it, less what was paid back on them, as a positive amount.
  final int creditedCents;
  final int remainingCents;

  /// What a payment awaiting its approval would pay: still in [remainingCents], no longer in [stillDueCents].
  final int pendingCents;

  /// What a further payment may still settle, as the server's `invoice_still_due_cents`; never below zero.
  int get stillDueCents => math.max(0, remainingCents - pendingCents);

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

/// What an original of [invoice] says was paid: the payment of [match] when it was made on the day of the sale, which is
/// then one document with its payment; null for any later payment, which never changes an original, and for one that
/// still awaits its approval.
InvoiceBalance? balancePaidWithSale(Invoice invoice, InvoiceMatch? match) {
  if (match == null || match.pending) return null;
  final sold = invoice.issuedAt.toLocal(), paid = match.matchedAt.toLocal();
  final sameDay = sold.year == paid.year && sold.month == paid.month && sold.day == paid.day;
  return sameDay ? invoiceBalanceOf(invoice, match) : null;
}

/// The balance of [invoice] under [match]; [all] holds its credit notes
/// (#4558, `creditOfInvoiceId`) and [matches] what was paid back on them. An
/// invoice: its total less what is settled of it; a payment that awaits its
/// approval does not make the balance disappear. A credit note: what is to be
/// paid back, below zero. Written off, refunded or erroneous: nothing. An
/// invoice never owes less than nothing because of a credit: a credit beyond
/// what is owed is the credit note's own refund.
InvoiceBalance invoiceBalanceOf(
  Invoice invoice,
  InvoiceMatch? match, {
  Iterable<Invoice> all = const [],
  Map<String, InvoiceMatch> matches = const {},
}) {
  final lifecycle = invoiceLifecycleOf(invoice, match, all: all, matches: matches);
  final isCredit = invoice.isCreditNote;
  final owed = switch (lifecycle) {
    // A payout that awaits its approval keeps the amount in sight until it is decided.
    InvoiceLifecycle.awaitingValidation when isCredit => -match!.paidCents.abs(),
    // The match handed in counts, whether or not [matches] holds it too.
    InvoiceLifecycle.open when isCredit => -creditNoteRefundDueCents(
      invoice,
      all: all,
      matches: {...matches, invoice.id: ?match},
    ),
    InvoiceLifecycle.open ||
    InvoiceLifecycle.awaitingValidation ||
    InvoiceLifecycle.partiallyPaid => math.max(0, invoice.totalCents - _settledCents(invoice, match, all, matches)),
    _ => 0,
  };
  return InvoiceBalance(
    totalCents: invoice.totalCents,
    paidCents: match == null || match.pending ? 0 : match.paidCents,
    creditedCents: isCredit ? 0 : _creditedCents(invoice, all, matches),
    remainingCents: owed,
    pendingCents: match != null && match.pending && !isCredit ? match.paidCents : 0,
    remainingUnknown: lifecycle == InvoiceLifecycle.unverified,
  );
}

/// #4851 — the month's balance as the member reads it, one rule for every
/// page and every printed document, signed as the statement (negative =
/// owed): once an invoice covers the month, what its documents still owe
/// and what of the month none of them holds; before, the statement's own
/// ledger balance. Null when the part without a document is not known: no
/// amount is stated then.
int? monthBalanceCents(int statementBalanceCents, PeriodSettlement? settlement) {
  if (settlement == null) return statementBalanceCents;
  final unbilled = settlement.unbilled;
  if (unbilled == null) return null;
  return unbilled.paymentsCents + unbilled.creditsCents - unbilled.chargesCents - settlement.monthRemainingCents;
}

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

  /// What of the month none of its documents holds, null when that is not known.
  MonthUnbilled? unbilled,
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
///
/// [monthLines] are the lines a bill of the whole month is made of today (`previewInvoice`), null when they could not
/// be read: what of them no document holds is the month's other part.
PeriodSettlement? settlementOfPeriod(
  String period,
  String memberId,
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches, {
  required Iterable<InvoiceLine>? monthLines,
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
      final match = matches[invoice.id];
      final balance = invoiceBalanceOf(invoice, match, all: invoices, matches: matches);
      remaining += balance.remainingCents;
      documents.add((
        invoice: invoice,
        lifecycle: invoiceLifecycleOf(invoice, match, all: invoices, matches: matches),
        balance: balance,
      ));
    }
  }
  if (covering == null) return null;
  final match = matches[covering.id];
  return (
    invoice: covering,
    match: match,
    lifecycle: invoiceLifecycleOf(covering, match, all: invoices, matches: matches),
    balance: invoiceBalanceOf(covering, match, all: invoices, matches: matches),
    monthRemainingCents: remaining,
    documents: documents..sort((a, b) => a.invoice.issuedAt.compareTo(b.invoice.issuedAt)),
    unbilled: unbilledOf(monthLines, [for (final d in documents) d.invoice]),
  );
}

/// #4959 -- a document of the month awaits verification: what it still owes is not in the month's balance, and every
/// surface that states that balance says so.
bool monthCoverageIncomplete(PeriodSettlement? settlement) =>
    settlement != null &&
    (settlement.documents.isEmpty
        ? settlement.balance.remainingUnknown
        : settlement.documents.any((d) => d.balance.remainingUnknown));

/// #4957 -- the month's balance as one [InvoiceBalance]: every document of [settlement] added up (what they total, what
/// was paid and credited on them, what they still owe), so a printed statement states paid and credited for the same
/// documents its balance counts. A settlement without its documents reads its covering invoice's balance.
///
/// What no document holds is in it too: what was used in the total, a payment in what was paid, another credit in what
/// was credited, so that the figures a document prints together also add up.
InvoiceBalance monthBalanceOf(PeriodSettlement settlement) {
  final documents = settlement.documents;
  final unbilled = settlement.unbilled;
  if (documents.isEmpty && unbilled == (chargesCents: 0, paymentsCents: 0, creditsCents: 0)) return settlement.balance;
  final charges = unbilled?.chargesCents ?? 0, payments = unbilled?.paymentsCents ?? 0, credits = unbilled?.creditsCents ?? 0;
  var total = charges, paid = payments, credited = credits, remaining = charges - payments - credits;
  var unknown = unbilled == null;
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
