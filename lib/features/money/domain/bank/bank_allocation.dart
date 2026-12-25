// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the money of a movement in went: the invoices its payment paid, also
// through a credit note one of them made, each with its own amount. As the
// server lists it (bank_statement_lines_v1). Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// One part of a split as the person decided it: [amountCents] for the invoice
/// [invoiceId], which owed [dueCents] when they saw it. The server refuses the
/// split when that amount changed meanwhile.
typedef BankSplitPart = ({String invoiceId, int amountCents, int dueCents});

/// One part of a movement's payment: what one invoice took of it.
@immutable
class BankAllocation {
  const BankAllocation({
    required this.invoiceId,
    required this.number,
    required this.amountCents,
    this.stillDueCents = 0,
    this.pending = false,
    this.day,
    this.memberId,
    this.customer = '',
    this.receiptId,
  });

  /// An entry of the line's `allocations`.
  factory BankAllocation.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank allocation');
    final day = r.dateTimeOrNull('day');
    return BankAllocation(
      invoiceId: r.string('invoice_id'),
      number: r.stringOr('number'),
      amountCents: r.integer('amount_cents'),
      stillDueCents: r.intOrNull('still_due_cents') ?? 0,
      pending: r.boolOr('pending', fallback: false),
      day: day == null ? null : DateTime.utc(day.year, day.month, day.day),
      memberId: r.stringOrNull('member_id'),
      customer: r.stringOr('customer'),
      receiptId: r.stringOrNull('receipt_id'),
    );
  }

  final String invoiceId;
  final String number;

  /// What the invoice took, without the credit note the part made.
  final int amountCents;

  /// What the invoice still owes after all its payments.
  final int stillDueCents;

  /// The part awaits its approval.
  final bool pending;

  /// The day the part was made, not the day the money moved.
  final DateTime? day;

  /// The customer whose invoice it is: a part's, never the movement's. Null from an older server.
  final String? memberId;

  /// The name on that invoice; empty from an older server.
  final String customer;

  /// The payment of the movement the part is of: one per customer on a movement spread over several. Null from an older
  /// server.
  final String? receiptId;

  /// This part with its customer called [name], as a filmed page shows it.
  BankAllocation withCustomer(String name) => BankAllocation(
    invoiceId: invoiceId,
    number: number,
    amountCents: amountCents,
    stillDueCents: stillDueCents,
    pending: pending,
    day: day,
    memberId: memberId,
    customer: name,
    receiptId: receiptId,
  );
}
