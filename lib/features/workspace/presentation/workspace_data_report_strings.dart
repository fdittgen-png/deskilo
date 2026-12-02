// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The data report's words and formats in the reader's language: its own
// keys first, then the workbook's sheet, column and value names, so a
// column reads the same in the PDF as in the Excel file.
import 'package:intl/intl.dart';

import '../../../core/i18n/money_format.dart';
import '../../../core/i18n/rate_format.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/dictionary_labels.dart';
import '../domain/workspace_data_report_pdf.dart';
import '../domain/workspace_data_report_values.dart';
import 'workspace_configuration_report_strings.dart';

/// The sheet whose name titles a table of the report.
const _tableSheets = {'balances': 'ledger', 'purchases': 'purchase_documents'};

/// [l10n]'s lookup [select], falling back to [fallback] when it has no
/// word of its own for [key] (an ICU select answers the key itself).
String Function(String) _first(
  String Function(String) select,
  String Function(String) fallback,
) => (key) {
  final word = select(key);
  return word == key ? fallback(key) : word;
};

String _purchaseWord(AppLocalizations l10n, String key) => switch (DataReportPurchaseWord.fromWire(key)) {
  DataReportPurchaseWord.bill => l10n.purchasesKindBill,
  DataReportPurchaseWord.creditNote => l10n.purchasesKindCreditNote,
  DataReportPurchaseWord.memberReceipt => l10n.purchasesKindReceipt,
  DataReportPurchaseWord.draft => l10n.purchasesStateDraft,
  DataReportPurchaseWord.pending => l10n.purchasesStatePending,
  DataReportPurchaseWord.approved => l10n.purchasesStateApproved,
  DataReportPurchaseWord.rejected => l10n.purchasesStateRejected,
  DataReportPurchaseWord.cancelled => l10n.purchasesStateCancelled,
  DataReportPurchaseWord.archived => l10n.dataReportArchived,
  DataReportPurchaseWord.other => l10n.exportValueName(key),
};

/// The report's strings in [l10n], amounts in [currency].
WorkspaceDataReportStrings workspaceDataReportStrings(
  AppLocalizations l10n, {
  required String currency,
  String? locale,
}) {
  final money = moneyFormat(currency, locale: locale);
  final numbers = NumberFormat.decimalPattern(locale)
    ..maximumFractionDigits = 1;
  return WorkspaceDataReportStrings(
    title: l10n.dataReportTitle,
    contents: l10n.dataReportContents,
    workspace: l10n.exportAboutWorkspace,
    period: l10n.exportColumnName('period'),
    generatedOn: l10n.exportAboutGeneratedOn,
    timeZone: l10n.workspaceTimezoneLabel,
    currency: l10n.workspaceCurrencyLabel,
    total: l10n.exportColumnName('total'),
    none: l10n.dataReportNone,
    yes: l10n.compareYes,
    no: l10n.compareNo,
    pageLabel: l10n.invoicePdfPage,
    part: (part) => l10n.dataReportPart(part.name),
    table: (key) => l10n.exportSheetName(_tableSheets[key] ?? key),
    column: _first(l10n.dataReportColumn, l10n.exportColumnName),
    word: (key) => _purchaseWord(l10n, key),
    role: (key) => switch (DataReportRole.fromWire(key)) {
      DataReportRole.owner => l10n.memberRoleOwner,
      DataReportRole.admin => l10n.memberRoleAdmin,
      DataReportRole.kiosk => l10n.exportColumnName('kiosk'),
      DataReportRole.member => l10n.memberRoleMember,
    },
    wholeLevel: workspaceConfigurationStrings(l10n).levelBookable,
    money: money.formatMinor,
    day: DateFormat.yMMMd(locale).format,
    month: DateFormat.yMMMM(locale).format,
    number: numbers.format,
    percent: (p) => ratePercentText(p, locale: locale),
  );
}
