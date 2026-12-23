// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The part of a credit note that a movement out of the bank paid back.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// What a movement out paid back of the credit note it names.
@immutable
class BankRefundPart {
  const BankRefundPart({required this.amountCents, this.refundId, this.refundedOn, this.leftCents = 0});

  /// The part of a line of `bank_statement_lines_v1`; null when it holds none.
  static BankRefundPart? fromJson(Object? json) {
    if (json == null) return null;
    final r = JsonReader.of(json, context: 'bank refund part');
    final day = r.dateTimeOrNull('refunded_on');
    return BankRefundPart(
      amountCents: r.integer('amount_cents'),
      refundId: r.stringOrNull('refund_id'),
      refundedOn: day == null ? null : DateTime.utc(day.year, day.month, day.day),
      leftCents: r.intOrNull('left_cents') ?? 0,
    );
  }

  /// The recorded part; null for a refund that was recorded without one.
  final String? refundId;

  /// What the movement paid back, positive.
  final int amountCents;

  /// The day of the part.
  final DateTime? refundedOn;

  /// What stays to pay back on the credit note.
  final int leftCents;
}
