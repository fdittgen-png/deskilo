// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How an invoice stands with its payments: the one sum per document, beside the document that never changes.
import 'package:freezed_annotation/freezed_annotation.dart';

import 'credit_note_refund.dart';
import 'invoice_receipt.dart';
import 'match_resolution.dart';

part 'invoice_match.freezed.dart';

/// An invoice's payment MATCH (0067): the lifecycle metadata beside the
/// immutable document. `pending` while a validation quorum decides;
/// rejects delete the match (the invoice reopens), so a loaded match is
/// either awaiting validation or standing.
@freezed
sealed class InvoiceMatch with _$InvoiceMatch {
  const factory InvoiceMatch({
    required String invoiceId,
    required int paidCents,
    required String resolution,
    @Default('') String note,
    @Default('confirmed') String status,
    // 0068 — the REGISTERED payment this match consumed.
    String? paymentLedgerId,
    required DateTime matchedAt,
    @Default('') String byName,

    /// #504 — when the outstanding remainder of an under-paid match was
    /// written off through the validation framework. Null = the
    /// invoice is STILL OPEN and owed.
    DateTime? writeoffAt,

    /// #841 — the event that had to be validated before this match
    /// stood. Null on matches recorded before the column was read, and
    /// on the ones no rule ever governed.
    String? eventId,

    /// #2380 — the value date of the reconciled bank statement line that
    /// became the one payment this invoice consumed (0641): the day the
    /// money moved at the bank, beside [matchedAt], which still dates the
    /// booking. Null when no line, or more than one, explains the payment,
    /// and on every match not read from the accounting source.
    DateTime? valueDate,

    /// #2380 — that line's reference, null when it has none.
    String? bankReference,

    /// What of [paidCents] came from a credit note that was kept as credit:
    /// the invoice is paid, and no money arrived for it. Told by the
    /// accounting source, zero on every other match.
    @Default(0) int keptCreditCents,

    /// What was still due when the rest was given up, credit notes counted.
    /// Null while nothing was, and on a write-off that kept no amount.
    int? writeoffCents,

    /// The parts in which a credit note was paid back, the first day first.
    /// Empty where only their sum is known.
    @Default(<CreditNoteRefund>[]) List<CreditNoteRefund> refunds,

    /// The receipts of the books behind this match, told by the accounting
    /// source. Null: one plain payment, as the match says. Empty: nothing it
    /// was paid with is money received.
    List<InvoiceReceipt>? receipts,
  }) = _InvoiceMatch;

  const InvoiceMatch._();

  bool get pending => standing == MatchStatus.pending;

  /// #4418 -- [resolution] decoded: a value this app does not know is
  /// [MatchResolution.unknown].
  MatchResolution get settles => MatchResolution.fromWire(resolution);
}
