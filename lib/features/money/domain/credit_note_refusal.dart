// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server refuses a credit note or its payout, decoded once from the
// code and the detail it answers.
import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import 'deposit_refusal.dart';

/// Why the server refused a credit note, its figures or its payout, as the
/// app words it.
enum CreditNoteRefusal {
  /// A line was already credited meanwhile: less is left than was asked.
  overLeft,

  /// The invoice was marked erroneous meanwhile.
  voided,

  /// Credit notes are off for this business.
  featureOff,

  /// The payout waits for a second person.
  approval,

  /// Where the goods go is not one of the choices.
  goods,

  /// The place chosen for the goods takes none.
  goodsPlace,

  /// The reason has more characters than a credit note takes.
  reasonTooLong,

  /// The amount to pay back is not accepted.
  refundAmount,

  /// The way of paying back is not accepted.
  refundWay,

  /// The payout is dated in the future.
  refundDayFuture,

  /// The payout is dated before the credit note.
  refundDayBefore,

  /// A payout already waits, or everything is paid back.
  refundWaits,

  /// Nothing is to be paid back.
  nothingToRefund,

  /// More than is due was asked to be paid back.
  refundBeyond,

  /// The person has no right to it.
  noRight,

  /// The day lies in a closed period of the books.
  closedPeriod,

  /// The invoice takes a deposit off, and that line is not credited with the rest.
  depositLine,

  /// The invoice asks a deposit that a final invoice takes off.
  depositDeducted,

  /// Anything else: the invoice is no longer one a credit note corrects.
  other,
}

/// [refusal] in the app's terms, by its code and, where one code says several
/// things, by its detail. A closed period is told by DKB08 or, where the match of a
/// payment refuses it, by its sentence.
CreditNoteRefusal creditNoteRefusalOf(Refusal refusal) {
  final details = refusal.details ?? '';
  return switch (refusal.code) {
    DkCode.dki03 => CreditNoteRefusal.voided,
    DkCode.dki06 => CreditNoteRefusal.refundWaits,
    DkCode.dki11 => CreditNoteRefusal.nothingToRefund,
    DkCode.dk409 => CreditNoteRefusal.refundBeyond,
    DkCode.dkn01 => CreditNoteRefusal.noRight,
    DkCode.dkb08 => CreditNoteRefusal.closedPeriod,
    DkCode.dki01 when depositDeductedBy(refusal) != null => CreditNoteRefusal.depositDeducted,
    DkCode.dki01 => _essentialOf(details),
    DkCode.dkb02 => switch (details) {
      'refund_amount' => CreditNoteRefusal.refundAmount,
      'refund_way' => CreditNoteRefusal.refundWay,
      'refund_day_future' => CreditNoteRefusal.refundDayFuture,
      'refund_day_before' => CreditNoteRefusal.refundDayBefore,
      _ => CreditNoteRefusal.other,
    },
    _ when (refusal.message ?? '').contains('closed period') =>
      CreditNoteRefusal.closedPeriod,
    _ => CreditNoteRefusal.other,
  };
}

/// What DKI01 misses, by its [details].
CreditNoteRefusal _essentialOf(String details) => switch (details) {
  'approval_required' => CreditNoteRefusal.approval,
  'goods' => CreditNoteRefusal.goods,
  'goods_place' => CreditNoteRefusal.goodsPlace,
  'reason_too_long' => CreditNoteRefusal.reasonTooLong,
  'deposit_line' => CreditNoteRefusal.depositLine,
  _ when details.contains('invoice_feature_disabled') =>
    CreditNoteRefusal.featureOff,
  _ when details.contains('_quantity_over') => CreditNoteRefusal.overLeft,
  _ => CreditNoteRefusal.other,
};
