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
import '../../domain/period_check.dart';
import '../accounting_export_refusals.dart';
import '../books/book_chart_words.dart';
import '../invoicing/invoicing_customer_actions.dart' show customersPath;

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
      PeriodCheckReason.otherSite when f.documents != null =>
        l.periodCheckOtherSites(
          f.documents!,
          money.formatMinor(f.closingCents ?? 0),
        ),
      PeriodCheckReason.otherSite => l.periodCheckOtherSite(number),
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
      PeriodCheckReason.unknown => l.periodCheckUnknown,
    },
    why: _whyOf(l, format, f, number),
    path: _pathOf(f),
  );
}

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

/// Where a line leads: its document, else its customer, else the chart of accounts for an account nobody set.
String? _pathOf(PeriodCheckFinding f) {
  if (f.documentId case final id?) return Routes.invoice(id);
  if (f.customerId case final id?) {
    return '$customersPath/${Uri.encodeComponent(id)}';
  }
  return switch (f.block) {
    PeriodCheckBlock.unmappedRole ||
    PeriodCheckBlock.badAccount => booksStepPath(BookStep.accounts),
    _ => null,
  };
}
