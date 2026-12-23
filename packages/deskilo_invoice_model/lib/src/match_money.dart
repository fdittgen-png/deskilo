// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The money behind the match of a document, as the books see it: what reached the bank or left it, on which day, and
// what was given up. Every writer of an export reads it here, so a refund in parts and a kept credit are the same in
// all of them and in the postings of the server.
import 'credit_note_refund.dart';
import 'invoice.dart';
import 'invoice_line_cash.dart';

/// Money that moved for a document on one day: [out] is money paid back, everything else money received.
typedef MoneyMove = ({int cents, DateTime on, bool out});

/// The money that moved for [invoice] by its [match], in the order of the days. A part of a credit note that was kept
/// as credit moved none, and neither did the part of an invoice that was paid from such a credit. A match that waits
/// for its approval moves nothing yet.
List<MoneyMove> moneyMovesOf(Invoice invoice, InvoiceMatch? match) {
  if (match == null || match.pending) return const [];
  final back = refundedCents(invoice, match);
  if (back > 0) {
    final told = match.refunds.fold(0, (sum, r) => sum + r.amountCents);
    return [
      for (final r in match.refunds)
        if (!r.keptAsCredit) (cents: r.amountCents, on: r.paidAt, out: true),
      // what no part explains is dated by the match, as is the whole where no part is known
      if (back > told) (cents: back - told, on: match.matchedAt, out: true),
    ];
  }
  final received = match.paidCents - match.keptCreditCents;
  if (match.keptCreditCents != 0 && received <= 0) return const [];
  return [(cents: received, on: match.matchedAt, out: false)];
}

/// What was given up of [invoice]: the amount kept with the write-off, else all that [match] left unpaid.
int writtenOffCents(Invoice invoice, InvoiceMatch match) => match.writeoffCents ?? invoice.totalCents - match.paidCents;

/// [matches], each match of a credit note with its confirmed parts of [refunds].
Map<String, InvoiceMatch> matchesWithRefunds(
  Map<String, InvoiceMatch> matches,
  Map<String, List<CreditNoteRefund>> refunds,
) => {
  for (final MapEntry(key: id, value: match) in matches.entries)
    id: switch (refunds[id]) {
      final parts? => match.copyWith(
        refunds: [
          for (final r in parts)
            if (!r.pending) r,
        ],
      ),
      null => match,
    },
};
