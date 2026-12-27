// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a refused fee rule, fee statement or invoice link (DKO18).
import '../../../core/failure/problem_report.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_fee_refusal.dart';

/// What the refusal the server's [details] name says to the person who settles the fees. Reasons that ask the same of the
/// person share their words.
String sessionFeeRefusalWords(AppLocalizations l10n, String? details) =>
    switch (SessionFeeRefusalReason.of(details)) {
      SessionFeeRefusalReason.ruleUnknown ||
      SessionFeeRefusalReason.engagementUnknown ||
      SessionFeeRefusalReason.serviceUnknown ||
      SessionFeeRefusalReason.supplierUnknown ||
      SessionFeeRefusalReason.teacherUnknown ||
      SessionFeeRefusalReason.statementUnknown ||
      SessionFeeRefusalReason.lineUnknown ||
      SessionFeeRefusalReason.invoiceUnknown => l10n.refusalSessionFeeUnknown,
      SessionFeeRefusalReason.ruleOverlap => l10n.refusalSessionFeeRuleOverlap,
      SessionFeeRefusalReason.ruleUsed => l10n.refusalSessionFeeRuleUsed,
      SessionFeeRefusalReason.engagementNotFreelance =>
        l10n.refusalSessionFeeNotFreelance,
      SessionFeeRefusalReason.basis ||
      SessionFeeRefusalReason.amount ||
      SessionFeeRefusalReason.share ||
      SessionFeeRefusalReason.dates ||
      SessionFeeRefusalReason.label ||
      SessionFeeRefusalReason.lineKind ||
      SessionFeeRefusalReason.onConfirm ||
      SessionFeeRefusalReason.periodMissing => l10n.refusalSessionFeeEntry,
      SessionFeeRefusalReason.periodFuture ||
      SessionFeeRefusalReason.periodRunning => l10n.refusalSessionFeePeriod,
      SessionFeeRefusalReason.supplierWithoutTeacher =>
        l10n.refusalSessionFeeNoTeacher,
      SessionFeeRefusalReason.supplierArchived =>
        l10n.refusalSessionFeeSupplierArchived,
      SessionFeeRefusalReason.statementConfirmed =>
        l10n.refusalSessionFeeConfirmed,
      SessionFeeRefusalReason.toSettle => l10n.refusalSessionFeeToSettle,
      SessionFeeRefusalReason.negativeTotal => l10n.refusalSessionFeeNegative,
      SessionFeeRefusalReason.correctedElsewhere =>
        l10n.refusalSessionFeeCorrectedElsewhere,
      SessionFeeRefusalReason.nothingToCorrect =>
        l10n.refusalSessionFeeNothingToCorrect,
      SessionFeeRefusalReason.invoiceOtherSupplier ||
      SessionFeeRefusalReason.invoiceNotLive ||
      SessionFeeRefusalReason.invoiceLinked ||
      SessionFeeRefusalReason.invoiceCurrency ||
      SessionFeeRefusalReason.invoicePaid => l10n.refusalSessionFeeInvoice,
      SessionFeeRefusalReason.documentApproved =>
        l10n.refusalSessionFeeInvoiceApproved,
      SessionFeeRefusalReason.approvedWithoutTax ||
      SessionFeeRefusalReason.approvedOtherAmount ||
      SessionFeeRefusalReason.twoPayables => l10n.refusalSessionFeeBillApproved,
      SessionFeeRefusalReason.withdrawalRight =>
        l10n.refusalSessionFeeWithdrawalRight,
      SessionFeeRefusalReason.other => causeUnknown(
        l10n,
        l10n.refusalSessionFeeOther,
      ),
    };
