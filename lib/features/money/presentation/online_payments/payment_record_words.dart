// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words for what a provider reported about an online payment and for what a person said about it.
import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/payment_adjustment.dart';
import '../../domain/payment_provider.dart';
import '../../domain/reported_payment.dart';
import '../payment_provider_labels.dart';

/// What the record is, in one everyday word.
String recordKindWord(AppLocalizations l10n, AdjustmentKind kind) => switch (kind) {
  AdjustmentKind.refund => l10n.payRecordRefund,
  AdjustmentKind.dispute => l10n.payRecordDispute,
  AdjustmentKind.fee => l10n.payRecordFee,
  AdjustmentKind.unknown => l10n.payRecordOther,
};

/// Where the record stands at the provider.
String recordStateWord(AppLocalizations l10n, PaymentAdjustment record) => switch (record.state) {
  AdjustmentState.open when record.kind == AdjustmentKind.dispute => l10n.payRecordDisputeOpen,
  AdjustmentState.open => l10n.payRecordUnderWay,
  AdjustmentState.done => l10n.payRecordDone,
  AdjustmentState.failed => l10n.payRecordFailed,
  AdjustmentState.won => l10n.payRecordWon,
  AdjustmentState.lost => l10n.payRecordLost,
  AdjustmentState.ended => l10n.payRecordEnded,
  AdjustmentState.unknown => l10n.payRecordStateUnknown,
};

/// The amount in the record's own currency, or that it was not reported: never a zero.
String recordAmountWord(AppLocalizations l10n, AppFormat format, PaymentAdjustment record) => switch (record.amountCents) {
  null => l10n.payRecordAmountUnreported,
  final cents => format.money(cents, currency: record.currency),
};

/// The provider's name, or its stored word when this app does not know it.
String paidWithWord(AppLocalizations l10n, String wire) => switch (PaymentProvider.fromWire(wire)) {
  null => wire,
  final known => paymentProviderLabel(l10n, known),
};

/// The lines over all records of [payment]: what is gone and when, what is left, and why a sum is missing.
List<String> remainderLines(AppLocalizations l10n, AppFormat format, ReportedPayment payment) {
  final rest = payment.remainder;
  String each(PaymentAdjustment r) =>
      l10n.payRecordOnDay(recordAmountWord(l10n, format, r), format.date(r.day ?? r.reportedAt));
  final paid = format.money(payment.paidCents, currency: payment.currency);
  final gone = rest.gone.map(each).join(', ');
  return [
    if (rest.unreported)
      l10n.payRecordLeftUnknown
    else if (rest.gone.isEmpty && rest.others.isEmpty)
      l10n.payRecordAllThere(paid)
    else if (rest.leftCents case final left?)
      l10n.payRecordGoneAndLeft(gone, format.money(left, currency: payment.currency))
    else if (rest.gone.isNotEmpty)
      l10n.payRecordGone(gone),
    if (rest.overPaid(payment.paidCents)) l10n.payRecordMoreThanPaid,
    if (rest.others.isNotEmpty) l10n.payRecordOtherCurrency(rest.others.map(each).join(', ')),
  ];
}

/// What a person said the record was.
String answerWord(AppLocalizations l10n, AppFormat format, AdjustmentAnswer answer, String currency) => switch (answer.what) {
  AdjustmentWhat.creditNote when answer.creditNoteId != null => l10n.payRecordSaidCreditNote(answer.creditNoteNumber),
  AdjustmentWhat.refund when answer.refundId != null && answer.refundCents != null => l10n.payRecordSaidRefund(
    format.money(answer.refundCents!, currency: currency),
    answer.refundPaidAt == null ? '' : format.date(answer.refundPaidAt!),
  ),
  AdjustmentWhat.creditNote || AdjustmentWhat.refund => l10n.payRecordSaidGone,
  AdjustmentWhat.fee => l10n.payRecordFee,
  AdjustmentWhat.words => answer.sentence,
  AdjustmentWhat.earlierApp || AdjustmentWhat.unknown => l10n.payRecordSaidEarlier,
};

/// Whether the customer owes the money again, as it was said; null where it was not asked.
String? owesWord(AppLocalizations l10n, OwesAgain? owes) => switch (owes) {
  null => null,
  OwesAgain.yes => l10n.payRecordOwesYes,
  OwesAgain.no => l10n.payRecordOwesNo,
  OwesAgain.undecided => l10n.payRecordOwesOpen,
};
