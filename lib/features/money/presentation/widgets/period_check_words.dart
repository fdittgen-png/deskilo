// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of a period in the reader's words: its parts, its states, each movement and each line. What the server says
// in English is never shown; a reason without words of its own reads as "not checked".
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/payment_provider.dart';
import '../../domain/period_check.dart';
import '../accounting_export_refusals.dart';
import '../books/book_chart_words.dart';
import '../invoicing/invoicing_customer_actions.dart' show customersPath;
import '../payment_provider_labels.dart';
import '../till_drawer/cash_reason_text.dart';

/// The name of [part].
String periodCheckPartLabel(AppLocalizations l, PeriodCheckPart part) =>
    switch (part) {
      PeriodCheckPart.receivables => l.periodCheckPartReceivables,
      PeriodCheckPart.postings => l.periodCheckPartPostings,
      PeriodCheckPart.provider => l.periodCheckPartProvider,
      PeriodCheckPart.checks => l.periodCheckPartChecks,
      PeriodCheckPart.exports => l.periodCheckPartExports,
    };

/// The word and the colour of a part with [differences] differences to look at.
({String label, StatusTone tone}) periodCheckStateWords(
  AppLocalizations l,
  PeriodCheckSection section, {
  required int differences,
}) {
  if (section.notLogged) {
    return (label: l.periodCheckStateNotLogged, tone: StatusTone.neutral);
  }
  if (section.state == PeriodCheckState.unknown) {
    return (label: l.periodCheckStateNotChecked, tone: StatusTone.warn);
  }
  return differences == 0 && section.shownUnderProvider == 0
      ? (label: l.periodCheckStateClean, tone: StatusTone.ok)
      : (
          label: l.periodCheckDifferences(
            differences + section.shownUnderProvider,
          ),
          tone: StatusTone.due,
        );
}

/// The name of a movement in the table.
String periodCheckMoveLabel(AppLocalizations l, PeriodCheckMove move) =>
    switch (move) {
      PeriodCheckMove.invoiced => l.periodCheckMoveInvoiced,
      PeriodCheckMove.credited => l.periodCheckMoveCredited,
      PeriodCheckMove.voided => l.periodCheckMoveVoided,
      PeriodCheckMove.grouped => l.periodCheckMoveGrouped,
      PeriodCheckMove.paid => l.periodCheckMovePaid,
      PeriodCheckMove.overpaid => l.periodCheckMoveOverpaid,
      PeriodCheckMove.refunded => l.periodCheckMoveRefunded,
      PeriodCheckMove.reopened => l.periodCheckMoveReopened,
      PeriodCheckMove.writtenOff => l.periodCheckMoveWrittenOff,
      PeriodCheckMove.unknown => l.periodCheckMoveOther,
    };

/// What one line says, a second sentence on why where there is one, and the address of what it is about.
typedef PeriodCheckLine = ({String text, String? why, String? path});

/// The line of [f].
PeriodCheckLine periodCheckLine(
  AppLocalizations l,
  AppFormat format,
  PeriodCheckFinding f,
) {
  final number = f.number ?? l.periodCheckNoNumber;
  final money = format.moneyIn(f.currency);
  final amount = money.formatMinor(f.amountCents ?? 0);
  String day() => switch (f.at) {
    null => '',
    final at => format.date(at),
  };
  return (
    text: switch (f.reason) {
      PeriodCheckReason.doesNotAddUp when f.documentId == null =>
        l.periodCheckCreditDoesNotAddUp(amount),
      PeriodCheckReason.doesNotAddUp => l.periodCheckDoesNotAddUp(
        number,
        amount,
      ),
      PeriodCheckReason.otherSite => _otherSiteWords(l, format, f, number),
      PeriodCheckReason.noPosting => l.periodCheckNoPosting(number, amount),
      PeriodCheckReason.blocked =>
        _blockWords(l, f.block, f.subject ?? number) ?? l.periodCheckUnknown,
      PeriodCheckReason.taxPointOtherMonth => l.periodCheckTaxOtherMonth(
        number,
        amount,
      ),
      PeriodCheckReason.lateVatCorrection => _lateVatWords(l, f, amount),
      PeriodCheckReason.capturedNotCredited => l.periodCheckCaptured(
        f.provider ?? l.periodCheckPartProvider,
        amount,
        day(),
      ),
      PeriodCheckReason.capturedPaymentUncredited ||
      PeriodCheckReason.matchCreditAmount ||
      PeriodCheckReason.matchCrossesWorkspaces ||
      PeriodCheckReason.extraPaymentUnbacked ||
      PeriodCheckReason.invoiceCrossesWorkspaces ||
      PeriodCheckReason.ledgerCrossesWorkspaces =>
        _standingWords(l, f.reason, number) ?? l.periodCheckUnknown,
      PeriodCheckReason.neverExported => l.periodCheckNeverSent(number),
      PeriodCheckReason.changedAfterExport => l.periodCheckChangedAfterSent(
        number,
        day(),
      ),
      PeriodCheckReason.closedReceipt => _closedReceiptWords(
        l,
        format,
        f,
        number,
      ),
      PeriodCheckReason.feeOtherCurrency ||
      PeriodCheckReason.feeKindMissing ||
      PeriodCheckReason.feeVatToCheck => _feeLine(l, f, amount),
      PeriodCheckReason.tillDayOpen ||
      PeriodCheckReason.tillDayOtherDate ||
      PeriodCheckReason.tillInTransit ||
      PeriodCheckReason.tillCardsUnpaid ||
      PeriodCheckReason.tillVouchersUnpaid => _tillWords(l, format, f, number, amount),
      PeriodCheckReason.unknown => l.periodCheckUnknown,
    },
    why: _whyOf(l, format, f, number),
    path: _pathOf(f),
  );
}

/// The entry of another site, by its [number], or how many of them there are and what they come to.
String _otherSiteWords(
  AppLocalizations l,
  AppFormat format,
  PeriodCheckFinding f,
  String number,
) => switch (f.documents) {
  null => l.periodCheckOtherSite(number),
  final documents => l.periodCheckOtherSites(
    documents,
    format.moneyIn(f.currency).formatMinor(f.closingCents ?? 0),
  ),
};

/// What the check says about the fees of [amount] that [f] stands for.
String _feeLine(AppLocalizations l, PeriodCheckFinding f, String amount) =>
    switch (f.reason) {
      PeriodCheckReason.feeOtherCurrency => l.periodCheckFeeOtherCurrency(
        _providerName(l, f),
        amount,
      ),
      PeriodCheckReason.feeKindMissing => l.periodCheckFeeKindMissing(
        _providerName(l, f),
        amount,
      ),
      _ => l.periodCheckFeeVatToCheck(amount),
    };

/// What the check says about the till: the sales of [amount] on a day nobody closed, or the day report [number] that was
/// closed on another day than the sales it holds, or the money that is left on money in transit, or the card takings or
/// meal vouchers the bank has not received.
String _tillWords(AppLocalizations l, AppFormat format, PeriodCheckFinding f, String number, String amount) {
  if (f.reason == PeriodCheckReason.tillInTransit) return _transitWords(l, format, f);
  if (_isUnpaid(f)) return _cardWords(l, format, f, amount);
  final day = f.day;
  if (day == null) return l.periodCheckUnknown;
  final dates = format.dates(DateShape.weekdayDate);
  if (f.reason == PeriodCheckReason.tillDayOpen) {
    return l.periodCheckTillDayOpen(f.documents ?? 0, dates.format(day), f.till ?? l.periodCheckTillUnnamed, amount);
  }
  final closed = f.closeDay;
  return closed == null
      ? l.periodCheckUnknown
      : l.periodCheckTillDayOtherDate(number, dates.format(closed), dates.format(day));
}

/// Whether [f] is about takings of the till that somebody else owes: the bank for cards, a company for meal vouchers.
bool _isUnpaid(PeriodCheckFinding f) =>
    f.reason == PeriodCheckReason.tillCardsUnpaid || f.reason == PeriodCheckReason.tillVouchersUnpaid;

/// What the check says about card takings or meal vouchers the bank has not received: [amount] of one day, or of several
/// between two dates.
String _cardWords(AppLocalizations l, AppFormat format, PeriodCheckFinding f, String amount) {
  final (day, count) = (f.day, f.documents);
  if (day == null || count == null || f.amountCents == null) return l.periodCheckUnknown;
  final dates = format.dates(DateShape.date);
  final words = f.reason == PeriodCheckReason.tillVouchersUnpaid ? l.periodCheckTillVouchers : l.periodCheckTillCards;
  return words(count, amount, dates.format(day), dates.format(f.lastDay ?? day));
}

/// What the check says about the money of the drawer left on money in transit: how much, which way it went, and by which
/// cash reason or other cause.
String _transitWords(AppLocalizations l, AppFormat format, PeriodCheckFinding f) {
  final cents = f.amountCents ?? 0;
  final amount = format.moneyIn(f.currency).formatMinor(cents.abs());
  final what = switch ((f.cashReason, f.waiting)) {
    (final code?, _) => f.name ?? builtinCashReasonName(l, code) ?? code,
    (null, final waiting?) => tillQualifierLabel(l, BookRole.clearing, waiting.wire),
    _ => null,
  };
  if (what == null) return l.periodCheckUnknown;
  return cents < 0 ? l.periodCheckTillTransitIn(what, amount) : l.periodCheckTillTransitOut(what, amount);
}

/// The provider [f] is about, by its name; one this build does not know as the server names it.
String _providerName(AppLocalizations l, PeriodCheckFinding f) =>
    switch (PaymentProvider.fromWire(f.provider)) {
      null => f.provider ?? l.periodCheckPartProvider,
      final provider => paymentProviderLabel(l, provider),
    };

/// The VAT correction [f] of [amount]: with its number, or as a purchase where it has none.
String _lateVatWords(AppLocalizations l, PeriodCheckFinding f, String amount) =>
    switch (f.number) {
      null => l.periodCheckLateVatPurchase(amount),
      final number => l.periodCheckLateVat(number, amount),
    };

/// What the closed period of [f] holds for the invoice [number], beside what the payments of its days come to.
String _closedReceiptWords(
  AppLocalizations l,
  AppFormat format,
  PeriodCheckFinding f,
  String number,
) {
  final closed = f.closed;
  if (closed == null) return l.periodCheckUnknown;
  final money = format.moneyIn(f.currency);
  return l.periodCheckClosedReceipt(
    number,
    format.date(closed.from),
    format.date(closed.to),
    money.formatMinor(closed.bookedCents),
    money.formatMinor(closed.paidCents),
  );
}

/// What a standing check found, about the document [number]. Null for a reason that is none of them.
String? _standingWords(
  AppLocalizations l,
  PeriodCheckReason reason,
  String number,
) => switch (reason) {
  PeriodCheckReason.capturedPaymentUncredited => l.periodCheckCapturedElsewhere,
  PeriodCheckReason.matchCreditAmount => l.periodCheckMatchAmount(number),
  PeriodCheckReason.matchCrossesWorkspaces => l.periodCheckMatchElsewhere(
    number,
  ),
  PeriodCheckReason.extraPaymentUnbacked => l.periodCheckExtraPayment(number),
  PeriodCheckReason.invoiceCrossesWorkspaces => l.periodCheckInvoiceElsewhere(
    number,
  ),
  PeriodCheckReason.ledgerCrossesWorkspaces => l.periodCheckEntryElsewhere,
  _ => null,
};

/// The second sentence of a line: what holds the entry up, what a person can do about a receipt in a closed period, or
/// the provider's own reference, which finds the payment there.
String? _whyOf(
  AppLocalizations l,
  AppFormat format,
  PeriodCheckFinding f,
  String number,
) {
  if (f.reason == PeriodCheckReason.closedReceipt) {
    // without its sign: the line above says which of the two amounts is higher
    final difference = (f.amountCents ?? 0).abs();
    return l.periodCheckClosedReceiptHelp(
      format.moneyIn(f.currency).formatMinor(difference),
    );
  }
  if (f.reason == PeriodCheckReason.noPosting) {
    return _blockWords(l, f.block, number);
  }
  if (f.reason == PeriodCheckReason.tillInTransit) {
    if (f.cashReason != null) return l.periodCheckTillTransitReasonHelp;
    return switch (f.waiting) {
      PeriodCheckWaiting.cashDeposit => l.periodCheckTillTransitDepositHelp,
      PeriodCheckWaiting.supplierBill => l.periodCheckTillTransitBillHelp,
      _ => null,
    };
  }
  if ((f.reason, f.days) case (PeriodCheckReason.tillCardsUnpaid, final days?)) return l.periodCheckTillCardsHelp(days);
  if ((f.reason, f.days) case (PeriodCheckReason.tillVouchersUnpaid, final days?)) return l.periodCheckTillVouchersHelp(days);
  if (f.reason != PeriodCheckReason.capturedNotCredited) return null;
  final reference = factLine(l, [f.reference]);
  return reference.isEmpty ? null : reference;
}

/// Why the books hold no entry, about [subject]: an entry kind, a document or a currency. Null for a block without
/// words.
String? _blockWords(
  AppLocalizations l,
  PeriodCheckBlock? block,
  String subject,
) => switch (block) {
  PeriodCheckBlock.unmappedRole => l.periodCheckBlockRole(_kind(l, subject)),
  PeriodCheckBlock.badAccount => l.periodCheckBlockAccount(_kind(l, subject)),
  PeriodCheckBlock.unclassifiedTax => l.periodCheckBlockTax(subject),
  PeriodCheckBlock.unbalanced => l.periodCheckBlockUnbalanced(subject),
  PeriodCheckBlock.missingRate => l.periodCheckBlockRate(subject),
  PeriodCheckBlock.noIssuer => l.periodCheckBlockIssuer(subject),
  PeriodCheckBlock.unknown || null => null,
};

/// The entry kind [wire] in words; one this build has no words for as sent.
String _kind(AppLocalizations l, String wire) =>
    switch (BookRole.values.where((r) => r.wire == wire).firstOrNull) {
      final role? => bookRoleLabel(l, role),
      null => wire,
    };

/// Where a line leads: its document, else its customer, else the step of the books for an account nobody set or for the
/// choice about a provider's fees.
String? _pathOf(PeriodCheckFinding f) {
  if (f.documentId case final id?) return Routes.invoice(id);
  if (f.customerId case final id?) {
    return '$customersPath/${Uri.encodeComponent(id)}';
  }
  if (f.reason == PeriodCheckReason.tillInTransit) {
    if (f.cashReason != null) return Routes.tillCashReasons;
    return switch (f.waiting) {
      PeriodCheckWaiting.cashDeposit => Routes.moneyBankToMatch,
      PeriodCheckWaiting.supplierBill => Routes.tillBills,
      _ => null,
    };
  }
  if (_isUnpaid(f)) return Routes.moneyBankToMatch;
  if (f.reason == PeriodCheckReason.feeKindMissing) {
    return booksStepPath(BookStep.fees);
  }
  return switch (f.block) {
    PeriodCheckBlock.unmappedRole ||
    PeriodCheckBlock.badAccount => booksStepPath(BookStep.accounts),
    _ => null,
  };
}
