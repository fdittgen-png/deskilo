// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was charged and what was paid in a member's month, line by line, next to the figures the server works out (the
// fee, what was used beyond it). One sign for all of them, the statement's own: a charge is negative, a payment or a
// credit is positive, and together with the server's figures they add up to the balance the page shows.
import 'dart:math' as math;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'invoice_balance.dart';
import 'statement.dart';

/// What a line of the month stands for. All but [charge], [payment] and [unread] say where an amount was counted
/// already, so that a line that is shown and a balance that leaves it out still agree.
enum StatementMovementKind {
  /// A service, a day pass, a correction: what the member owes for it.
  charge,

  /// Money received from the member or returned to them, an approved expense, a correction in their favour.
  payment,

  /// Charges and payments the page could not read one by one: their sum only.
  unread,

  /// The charges an invoice of their own bills: that invoice asks for them, not the month.
  ownInvoice,

  /// Charges the month lists and another document counts.
  movedCharges,

  /// What of the month's payments invoices have used already.
  usedForInvoices,

  /// What was paid on the invoices of this month, whenever it arrived.
  paidOnInvoices,

  /// What credit notes took off the invoices of this month.
  creditedOnInvoices,

  /// What was paid back to the member on credit notes of this month.
  paidBack,

  /// What the invoices of this month state beyond the lines above, such as taxes.
  invoiceRest,
}

/// One line: its [cents] signed as the balance, and the entry of the account it shows, where it is one.
typedef StatementMovement = ({String id, StatementMovementKind kind, int cents, LedgerEntry? entry});

/// Whether [entry] is money that went one way or the other, which is never a charge for something used.
bool _isMoney(LedgerEntry entry) =>
    entry.kind == LedgerKind.credit ||
    entry.category == LedgerCategory.payment ||
    entry.category == LedgerCategory.refund ||
    entry.category == LedgerCategory.reimbursement;

/// The lines of the month of [s] besides the server's own figures: its [entries] one by one, then where the balance
/// counts an amount elsewhere, one line that says so.
///
/// [entries] is the whole account, null while it could not be read: the sum the server sent then stands alone, called
/// what it is. [settlement] holds the invoices of the month, whose balance the page shows once there is one.
List<StatementMovement> statementMovements(Statement s, {List<LedgerEntry>? entries, PeriodSettlement? settlement}) {
  if (entries == null) {
    return [if (s.creditsCents != 0) _line('credits', StatementMovementKind.unread, s.creditsCents)];
  }
  final month = [
    for (final e in entries)
      if (e.period == s.period && e.amountCents != 0) e,
  ]..sort((a, b) => a.on.compareTo(b.on));
  int signed(LedgerEntry e) => e.kind == LedgerKind.credit ? e.amountCents : -e.amountCents;
  final ownInvoice = month.where((e) => e.ownInvoiceNumber != null).fold<int>(0, (sum, e) => sum - signed(e));
  // The server counts neither what an invoice has used of a payment nor a charge that moved to another document.
  final elsewhere = s.creditsCents - ownInvoice - month.fold<int>(0, (sum, e) => sum + signed(e));
  final onInvoices = _onInvoices(s, settlement);
  // A payment of this month that paid an invoice of this month is said once, by itself: its use and the amount paid on
  // the invoice are the same money.
  final same = math.min(math.max(0, -elsewhere), onInvoices.paid);
  return [
    for (final e in month)
      (
        id: e.id,
        kind: _isMoney(e) ? StatementMovementKind.payment : StatementMovementKind.charge,
        cents: signed(e),
        entry: e,
      ),
    if (ownInvoice != 0) _line('own-invoice', StatementMovementKind.ownInvoice, ownInvoice),
    if (elsewhere > 0) _line('moved', StatementMovementKind.movedCharges, elsewhere),
    if (elsewhere < 0 && elsewhere + same != 0) _line('used', StatementMovementKind.usedForInvoices, elsewhere + same),
    if (onInvoices.paid - same != 0) _line('paid', StatementMovementKind.paidOnInvoices, onInvoices.paid - same),
    if (onInvoices.credited != 0) _line('credited', StatementMovementKind.creditedOnInvoices, onInvoices.credited),
    if (onInvoices.paidBack != 0) _line('paid-back', StatementMovementKind.paidBack, -onInvoices.paidBack),
    if (onInvoices.rest != 0) _line('invoice-rest', StatementMovementKind.invoiceRest, onInvoices.rest),
  ];
}

/// A line that is no entry of the account.
StatementMovement _line(String id, StatementMovementKind kind, int cents) =>
    (id: id, kind: kind, cents: cents, entry: null);

/// What leads from the balance of the account to the one the invoices of the month decide: paid and credited on them,
/// paid back on credit notes, and the rest, signed. All zero without an invoice, and where no balance can be stated.
({int paid, int credited, int paidBack, int rest}) _onInvoices(Statement s, PeriodSettlement? settlement) {
  final balance = settlement == null ? null : monthBalanceCents(s.balanceCents, settlement);
  if (settlement == null || balance == null) return (paid: 0, credited: 0, paidBack: 0, rest: 0);
  final documents = settlement.documents.isEmpty
      ? [(invoice: settlement.invoice, balance: settlement.balance)]
      : [for (final d in settlement.documents) (invoice: d.invoice, balance: d.balance)];
  var paid = 0, credited = 0, paidBack = 0;
  for (final (:invoice, balance: of) in documents) {
    if (invoice.isCreditNote) {
      credited += of.totalCents.abs();
      paidBack += of.totalCents.abs() - of.remainingCents.abs();
    } else {
      credited += of.creditedCents;
      // what was paid beyond the invoice stays on the account, where it is counted
      paid += math.min(of.paidCents, math.max(0, of.totalCents - of.creditedCents - of.remainingCents));
    }
  }
  return (
    paid: paid,
    credited: credited,
    paidBack: paidBack,
    rest: balance - s.balanceCents - paid - credited + paidBack,
  );
}
