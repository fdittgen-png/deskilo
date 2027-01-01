// SPDX-License-Identifier: AGPL-3.0-or-later
import 'commercial_deposit.dart';
import 'invoice.dart';
import 'match_resolution.dart';

/// #2365 — which negative lines are money that ARRIVED. A ledger expense
/// credit is booked once, in the purchases journal, and a goodwill
/// adjustment is no cash at all: neither may reach the bank account. #5850:
/// nor may a deposit that is taken off, which was received for its own
/// invoice, nor a line with VAT, which gives something sold back.
extension InvoiceLineCash on InvoiceLine {
  bool get isMoneyIn =>
      amountCents < 0 && vatPercent == 0 && !takesBack && kind != 'expense' && kind != 'adjustment';
}

/// Which negative lines are money and no supply given back, for a document that gives something back.
extension InvoiceLineMoney on InvoiceLine {
  /// Whether this negative line without a rate is money on a credit note. A month's document (`invoice_lines_for`) takes
  /// off three kinds, each from a credit of the member's account; every other kind is something sold, so its negative
  /// line gives that back.
  bool get isMoneyOnCreditNote => switch (kind) {
    // what the member paid
    'payment' => true,
    // what the member laid out for the business and is paid back
    'expense' => true,
    // a credit kept on the account (paid too much, a credit note kept, a shared cost); only the cancelled charge of a
    // rental, which says so in its facts, gives a supply back under this kind
    'adjustment' => text?['kind'] != 'cancelled',
    // the free lines of the first documents say nothing of what they are: they could be either, so they are not stated
    '' => commercial == null,
    _ => false,
  };
}

/// What the lines of an invoice are to a structured document.
extension InvoiceStatedLines on Invoice {
  /// The lines that supply something or give it back, and the negative ones that are money, each in document order.
  ///
  /// On an invoice a negative line without a rate is money. On a credit note it is the supply given back, unless its kind
  /// is money ([InvoiceLineMoney.isMoneyOnCreditNote]) or the issued VAT breakdown leaves it out, as that of a month and
  /// of a regrouping does: stated as a supply it would contradict the totals the document was signed with.
  ({List<InvoiceLine> supplies, List<InvoiceLine> money}) get statedLines {
    final givenBack = isCreditNote && _breakdownHoldsGivenBack;
    bool supplies(InvoiceLine line) =>
        line.amountCents > 0 ||
        line.takesBack ||
        line.amountCents < 0 && (line.vatPercent > 0 || givenBack && !line.isMoneyOnCreditNote);
    return (
      supplies: [
        for (final line in lines)
          if (supplies(line)) line,
      ],
      money: [
        for (final line in lines)
          if (line.amountCents < 0 && !supplies(line)) line,
      ],
    );
  }

  /// The same for the papers and the books. They also take a credit note whose lines all say nothing of what they are, as
  /// those of the first documents: it gives back what it holds. A structured document refuses such a one.
  ({List<InvoiceLine> supplies, List<InvoiceLine> money}) get bookedLines {
    final stated = statedLines;
    if (!isCreditNote || stated.supplies.isNotEmpty) return stated;
    bool isMoney(InvoiceLine line) => line.kind.isNotEmpty && line.isMoneyOnCreditNote;
    return (
      supplies: [
        for (final line in stated.money)
          if (!isMoney(line)) line,
      ],
      money: stated.money.where(isMoney).toList(growable: false),
    );
  }

  /// The sum of the money lines, zero or below: what the document takes off its charges without giving a sale back.
  int get takenOffCents => bookedLines.money.fold(0, (sum, line) => sum + line.amountCents);

  /// The money that had arrived when the document was made and that it takes off.
  List<InvoiceLine> get moneyIn => bookedLines.money.where((line) => line.isMoneyIn).toList(growable: false);

  /// Whether the issued breakdown counts the lines without a rate that give a supply back: its amount at 0 % is their sum
  /// with the charges at 0 %. A document without a breakdown contradicts nothing.
  bool get _breakdownHoldsGivenBack {
    if (vatTotals.isEmpty) return true;
    final issued = vatTotals.where((t) => t.percent == 0).fold(0, (sum, t) => sum + t.grossCents);
    final stated = lines
        .where((l) => l.vatPercent == 0 && (l.amountCents > 0 || l.takesBack || !l.isMoneyOnCreditNote))
        .fold(0, (sum, l) => sum + l.amountCents);
    return issued == stated;
  }
}

/// #2365 — the money the workspace PAID OUT on a credit note: the standing
/// match of a refunded credit note (`settle_credit_invoice`, resolution
/// `refunded`, a positive `paid_cents`). Zero for everything else, and for
/// a refund still awaiting validation. It is bank money going OUT: every
/// exporter books it as the reverse of a receipt.
int refundedCents(Invoice invoice, InvoiceMatch? match) =>
    invoice.isCreditNote &&
        match != null &&
        !match.pending &&
        match.settles == MatchResolution.refunded &&
        match.paidCents > 0
    ? match.paidCents
    : 0;
