// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a credit note that more than one surface says: its reason in the
// reader's language, and each refusal of issuing it or paying it back.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/credit_note_check.dart';
import '../../domain/credit_note_refusal.dart';
import '../../domain/deposit_refusal.dart';
import '../../domain/goods_not_there.dart';

/// [reason] as chosen from the list.
String creditNoteReasonName(AppLocalizations l10n, CreditNoteReason reason) =>
    switch (reason) {
      CreditNoteReason.damaged => l10n.creditReasonDamaged,
      CreditNoteReason.wrongItem => l10n.creditReasonWrongItem,
      CreditNoteReason.priceAgreedLater => l10n.creditReasonPriceAgreed,
      CreditNoteReason.serviceNotProvided => l10n.creditReasonServiceNotProvided,
      CreditNoteReason.serviceNotAsAgreed => l10n.creditReasonServiceNotAsAgreed,
    };

/// The recorded reason [text] as a person reads it: a code in words, a
/// person's own words as they were written.
String creditNoteReasonText(AppLocalizations l10n, String text) =>
    switch (CreditNoteReason.fromWire(text.trim())) {
      final reason? => creditNoteReasonName(l10n, reason),
      null => text.trim(),
    };

/// [way] as a person reads it; null for one this app does not know.
String? refundWayName(AppLocalizations l10n, RefundWay way) => switch (way) {
  RefundWay.cash => l10n.paymentMethodCash,
  RefundWay.transfer => l10n.paymentMethodBankTransfer,
  RefundWay.card => l10n.paymentMethodCard,
  RefundWay.other => l10n.paymentMethodOther,
  RefundWay.credit => l10n.payBackWayCredit,
  RefundWay.unknown => null,
};

/// The sentence for the [refusal] of a credit note, of its figures or of
/// paying it back.
String creditNoteRefusalText(AppLocalizations l10n, Refusal refusal) =>
    switch (creditNoteRefusalOf(refusal)) {
      CreditNoteRefusal.overLeft => l10n.invoiceCreditNoteRefusedOver,
      CreditNoteRefusal.voided => l10n.invoiceCreditNoteRefusedVoided,
      CreditNoteRefusal.featureOff => l10n.invoiceCreditNoteRefusedOff,
      CreditNoteRefusal.approval => l10n.creditRefusedApproval,
      CreditNoteRefusal.goods => l10n.creditRefusedGoods,
      CreditNoteRefusal.goodsPlace => l10n.creditRefusedPlace,
      CreditNoteRefusal.reasonTooLong => l10n.creditRefusedReasonLong(
        creditNoteReasonMax,
      ),
      CreditNoteRefusal.refundAmount => l10n.creditRefusedAmount,
      CreditNoteRefusal.refundWay => l10n.creditRefusedWay,
      CreditNoteRefusal.refundDayFuture => l10n.creditRefusedDayFuture,
      CreditNoteRefusal.refundDayBefore => l10n.creditRefusedDayBefore,
      CreditNoteRefusal.refundWaits => l10n.creditRefusedWaits,
      CreditNoteRefusal.refundBeyond => l10n.creditRefusedBeyond,
      CreditNoteRefusal.closedPeriod => l10n.creditRefusedClosed,
      CreditNoteRefusal.nothingToRefund => l10n.refusalNothingToRefund,
      CreditNoteRefusal.noRight => l10n.refusalPermission,
      CreditNoteRefusal.depositLine => l10n.creditRefusedDepositLine,
      CreditNoteRefusal.depositDeducted => l10n.creditRefusedDepositDeducted(depositDeductedBy(refusal) ?? ''),
      CreditNoteRefusal.other => causeUnknown(
        l10n,
        l10n.invoiceCreditNoteRefusedOther,
      ),
    };

/// Why [invoice] may not be marked erroneous: its credit notes correct it, or another document reckons with it. Null for
/// any other [refusal], which keeps its general sentence.
String? invoiceVoidRefusalText(AppLocalizations l10n, Refusal refusal, Invoice invoice) {
  if (depositDeductedBy(refusal) case final number? when refusal.code == DkCode.dki04) {
    return invoice.isCreditNote ? l10n.invoiceVoidCreditKept(number) : l10n.invoiceVoidDepositDeducted(number);
  }
  if (refusal.code != DkCode.dki04) return null;
  final details = refusal.details ?? '';
  if (details.contains('goods_unanswered')) return l10n.invoiceVoidGoodsUnanswered;
  if (goodsNotThere(refusal) case (:final goods, :final place)?) return l10n.creditVoidGoodsNotThere(goods, place);
  return details.contains('credited') ? l10n.invoiceVoidCredited : null;
}
