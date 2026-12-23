// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a credit note that more than one surface says: its reason in the
// reader's language, and each refusal of issuing it or paying it back.
import '../../../../core/failure/app_failure.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/issue_credit_note.dart';
import '../../domain/credit_note_check.dart';

/// [reason] as chosen from the list.
String creditNoteReasonName(AppLocalizations l10n, CreditNoteReason reason) =>
    switch (reason) {
      CreditNoteReason.damaged => l10n.creditReasonDamaged,
      CreditNoteReason.wrongItem => l10n.creditReasonWrongItem,
      CreditNoteReason.priceAgreedLater => l10n.creditReasonPriceAgreed,
    };

/// The recorded reason [text] as a person reads it: a code in words, a
/// person's own words as they were written.
String creditNoteReasonText(AppLocalizations l10n, String text) =>
    switch (CreditNoteReason.fromWire(text.trim())) {
      final reason? => creditNoteReasonName(l10n, reason),
      null => text.trim(),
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
      CreditNoteRefusal.other => l10n.invoiceCreditNoteRefusedOther,
    };
