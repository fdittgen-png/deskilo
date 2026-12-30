// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a month's balance is made of, where a page or a printed bill has to name it.
import 'dart:math' as math;

import '../../../core/failure/app_failure.dart' show TypedRefusal;
import 'invoice_balance.dart';

/// What of the month [period] no invoice holds could not be read, so nothing that states its balance is printed.
class MonthPartUnread implements TypedRefusal {
  /// Names the month alone: the text may reach a log.
  const MonthPartUnread(this.period);

  /// The month asked for, 'yyyy-MM'.
  final String period;

  @override
  String toString() => 'MonthPartUnread($period)';
}

/// One part of a month's balance that is named in words.
enum MonthPartKind {
  /// Still to pay on the documents of the month.
  documents,

  /// To be paid back on the documents of the month.
  refund,

  /// Used in the month and on no document yet.
  notInvoiced,

  /// Received or credited, and used by no document yet.
  notAssigned,

  /// Paid, and waiting for its approval: still in what is to be paid.
  waiting,

  /// What no document holds could not be read: the month has no amount.
  unread,
}

/// A part with its amount, never below zero.
typedef MonthPart = ({MonthPartKind kind, int cents});

/// The parts of the month of [settlement] that are named beside its balance, in the order they are read. Documents and
/// what is on none are named only where both are there; a payment that waits for its approval always is.
List<MonthPart> monthPartsOf(PeriodSettlement? settlement) {
  if (settlement == null) return const [];
  final unbilled = settlement.unbilled;
  if (unbilled == null) return const [(kind: MonthPartKind.unread, cents: 0)];
  final owed = settlement.monthRemainingCents;
  final received = unbilled.paymentsCents + unbilled.creditsCents;
  final waiting = settlement.documents.fold(
    0,
    (sum, d) => sum + math.min(d.balance.pendingCents, math.max(0, d.balance.remainingCents)),
  );
  return [
    if (owed != 0 && (unbilled.chargesCents != 0 || received != 0)) ...[
      (kind: owed > 0 ? MonthPartKind.documents : MonthPartKind.refund, cents: owed.abs()),
      if (unbilled.chargesCents != 0) (kind: MonthPartKind.notInvoiced, cents: unbilled.chargesCents),
      if (received != 0) (kind: MonthPartKind.notAssigned, cents: received),
    ],
    if (waiting > 0) (kind: MonthPartKind.waiting, cents: waiting),
  ];
}
