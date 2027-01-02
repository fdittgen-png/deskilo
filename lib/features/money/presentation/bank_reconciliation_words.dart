// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/bank/bank_records.dart';
import '../domain/bank/bank_statement_check.dart';
import '../domain/bank/reconciliation_report.dart';
import '../domain/invoice_report.dart';
import '../providers/money_workspace_seam.dart' show memberNamesAsSentProvider;
import 'bank_labels.dart';
import 'bank_statement_check_words.dart';

/// The words of the report with the true names of the customers, read before a paper is made from them: the page shows a
/// name as soon as it is there, a paper is made once.
Future<BankReconciliationWords> readBankReconciliationWords(WidgetRef ref, AppLocalizations l10n) async =>
    bankReconciliationWordsOf(l10n, names: await ref.read(memberNamesAsSentProvider));

/// The words of the report in the reader's language. [names] are the customers' names by member, for a payment whose
/// movement names nobody: whoever makes the paper reads them first.
@visibleForTesting
BankReconciliationWords bankReconciliationWordsOf(AppLocalizations l10n, {required Map<String, String> names}) =>
    BankReconciliationWords(
      account: l10n.bankReconAccount,
      coverageUnavailable: l10n.bankReconCoverage,
      recordedDateRange: l10n.bankReconObservedDates,
      requestedDateRange: l10n.bankReconRequestedPeriod,
      valueDate: l10n.bankReconValueDate,
      separateReadsNotice: l10n.bankReconSeparateReads,
      sourceUnavailableOrInaccessible: l10n.bankReconOriginalUnavailable,
      sourceAssociationUnavailable: l10n.bankReconSourceUnassociated,
      opening: l10n.bankReconOpening,
      closing: l10n.bankReconClosing,
      statementDifference: l10n.bankReconArithmeticDifference,
      clearingUnavailable: l10n.bankReconClearingUnavailable,
      bookDifferenceUnavailable: l10n.bankReconBooksUnavailable,
      check: (check, money) => BankStatementCheckWords(l10n, check, money).all,
      section: (section, count) => switch (section) {
        BankReportSection.matched => l10n.bankReportMatched(count),
        BankReportSection.setAside => l10n.bankReportSetAside(count),
        BankReportSection.toClarify => l10n.bankReportToClarify(count),
        BankReportSection.open => l10n.bankReportOpen(count),
      },
      total: l10n.bookReportTotal,
      status: (line, money, date) =>
          bankToClarifyLabel(l10n, line) ?? bankLineStatusLabel(l10n, line, names: names, money: money, date: date),
      unmappedLabel: l10n.bankReconUnmappedCount,
      fileArithmeticScope: l10n.bankReconFileArithmeticScope,
      sourceIssueText: (issue) => switch (issue) {
        BankSourceIssue.notRetained => l10n.bankReconSourceNotRetained,
        BankSourceIssue.csvMapping => l10n.bankReconCsvMappingUnavailable,
        BankSourceIssue.unsupportedFormat => l10n.bankReconFormatUnavailable,
        BankSourceIssue.verificationFailed =>
          l10n.bankReconSourceVerificationFailed,
        BankSourceIssue.ambiguousIdentity => l10n.bankReconIdentityAmbiguous,
        BankSourceIssue.readUnavailable => l10n.bankReconReadUnavailable,
      },
    );

/// The reservations at the foot of the report, each once and only where it
/// applies. They belong to the report, not to its editable template; [money]
/// writes the difference found in the original file.
@visibleForTesting
List<String> bankReconciliationNotices(
  BankReconciliationWords words,
  BankReconciliationReport report, {
  String Function(int cents)? money,
}) {
  final check = report.check;
  final difference = report.statementDifferenceCents ?? 0;
  final unmapped = report.unmappedSourceCount ?? 0;
  return [
    if (check.continuity != BankContinuity.follows || check.differenceCents != 0) words.coverageUnavailable,
    words.separateReadsNotice,
    // The figures on top are of the movements kept here; the original file may say something else.
    if (difference != 0 && money != null) ...[
      '${words.statementDifference}: ${money(difference)}',
      if (words.fileArithmeticScope.isNotEmpty) words.fileArithmeticScope,
    ],
    words.bookDifferenceUnavailable,
    if (report.lines.any((l) => l.status == BankLineStatus.payout)) words.clearingUnavailable,
    // An original that could not be read is one reservation, whichever read met it.
    if (report.sourceIssue case final issue?)
      words.sourceIssueText(issue)
    else if (report.sourceUnavailableOrInaccessible)
      words.sourceUnavailableOrInaccessible,
    if (unmapped > 0)
      '${words.unmappedLabel}: $unmapped'
    else if (report.sourceAssociationUnavailable)
      words.sourceAssociationUnavailable,
  ];
}

/// What the letter of [report] prints: its rows, and the reservations at its
/// foot. Amounts and days are written as [format] writes them on the screen.
({Map<String, Object?> data, List<String> notices}) bankReconciliationContent(
  BankReconciliationReport report,
  BankReconciliationWords words,
  AppFormat format,
) => (
  data: bankReconciliationReportData(
    report,
    words: words,
    money: (cents, currency) => format.moneyIn(currency).formatMinor(cents),
    date: format.dates(DateShape.date).format,
  ),
  notices: bankReconciliationNotices(words, report, money: format.moneyIn(report.statement.currency).formatMinor),
);

/// Notices are outside editable bands, including the quick preview.
InvoiceReport withBankReconciliationNotices(
  InvoiceReport report,
  List<String> notices,
) => InvoiceReport(
  header: report.header,
  body: [...report.body, for (final notice in notices) ReportText(notice)],
  footer: report.footer,
  continuation: report.continuation,
  numberFirstPage: report.numberFirstPage,
);
