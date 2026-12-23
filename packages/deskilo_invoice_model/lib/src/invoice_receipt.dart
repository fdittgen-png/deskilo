// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One receipt of the books, as the accounting source tells it beside a match that is more than one plain payment.

/// One entry on the bank account for a payment of an invoice. The server has already applied the rule for closed
/// months, so the books and every file show exactly these.
class InvoiceReceipt {
  const InvoiceReceipt({
    required this.invoiceId,
    required this.day,
    required this.cents,
    this.part = 1,
    this.valueDate,
    this.bankReference,
    this.receivedOn,
  });

  /// The invoice it pays; on the match of a grouping, the invoice of the grouping.
  final String invoiceId;

  /// The calendar day it is booked on.
  final DateTime day;
  final int cents;

  /// Which payment of the invoice it is, counted from 1 in their order. It names the entry in a file, so it stays when
  /// an earlier payment moved no money and has no receipt.
  final int part;

  /// The value date and the reference of its own bank line, null when none or more than one explains it.
  final DateTime? valueDate;
  final String? bankReference;

  /// The day the money came in, told only when it is another one than [day]: a payment that waited for its approval.
  final DateTime? receivedOn;

  @override
  bool operator ==(Object other) =>
      other is InvoiceReceipt &&
      other.invoiceId == invoiceId &&
      other.day == day &&
      other.cents == cents &&
      other.part == part &&
      other.valueDate == valueDate &&
      other.bankReference == bankReference &&
      other.receivedOn == receivedOn;

  @override
  int get hashCode => Object.hash(invoiceId, day, cents, part, valueDate, bankReference, receivedOn);
}
