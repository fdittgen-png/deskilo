// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the invoiced and the collected money read on the analysis page.
import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_contract.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';

FinanceSummaryKpi? _finance(BiMeasure m) => m.detail as FinanceSummaryKpi?;

/// [line] with the till's own line under it: never added to what was invoiced or collected. A business that never sold at a
/// till reads [line] alone.
String _withTill(String line, FinanceSummaryKpi k, AppLocalizations l10n, String locale, {required bool invoiced}) {
  final till = k.till;
  if (till == null) return line;
  if (!invoiced) return '$line\n${l10n.biFinanceTillReceived(biMoneyCell(till.receivedMinor, locale, k.currency))}';
  final sold = l10n.biFinanceTillSales(
    till.sales,
    biMoneyCell(till.salesMinor, locale, k.currency),
    biMoneyCell(till.correctionsMinor, locale, k.currency),
  );
  return '$line\n$sold';
}

/// How the figure is counted: what its one line had no room for, and that a zero was measured.
List<String> _financeCounted(BiMeasure m, AppLocalizations l10n, bool invoiced) => [
  ...biMeaning(m, l10n).skip(1),
  if (m.quality.contains(KpiQuality.knownZero))
    if (!invoiced)
      l10n.biFinanceCollectedZero
    // A month whose credit notes took everything off again did have invoices.
    else if (_finance(m)?.invoices == 0)
      l10n.biFinanceInvoicedZero,
];

/// What the figure is, which report shows the same one, and when it was read.
List<String> _financeDetails(
  BiMeasure m,
  AppLocalizations l10n,
  AppFormat format,
  bool invoiced,
) {
  final k = _finance(m);
  if (k == null) return const [];
  return [
    if (invoiced)
      l10n.biFinanceInvoicedDefinition
    else
      l10n.biFinanceCollectedDefinition,
    l10n.biFinanceNotProfit,
    l10n.biFinanceSameAsReport,
    if (k.lastChangeAt case final last?)
      l10n.biFinanceLastChange(format.date(last)),
    l10n.biFinanceComputed(format.date(k.computedAt)),
  ];
}

/// The views of the two figures of the finance summary.
final financeModuleViews = <String, BiModuleView>{
  'finance.invoiced': BiModuleView(
    title: (l10n) => l10n.biFinanceInvoiced,
    value: biMoneyCell,
    basis: (m, l10n, locale) => m.unknown ? '' : switch (_finance(m)) {
      final k? =>
        _withTill(
          l10n.biFinanceInvoicedBasis(
            k.invoices,
            biMoneyCell(k.creditNotesMinor, locale, k.currency),
          ),
          k, l10n, locale, invoiced: true,
        ),
      null => '',
    },
    note: (m, l10n, locale) => biMeaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _financeCounted(m, l10n, true),
    details: (m, l10n, format) => _financeDetails(m, l10n, format, true),
  ),
  'finance.collected': BiModuleView(
    title: (l10n) => l10n.biFinanceCollected,
    value: biMoneyCell,
    basis: (m, l10n, locale) => m.unknown ? '' : switch (_finance(m)) {
      final k? =>
        _withTill(l10n.biFinanceCollectedBasis(k.matches), k, l10n, locale, invoiced: false),
      null => '',
    },
    note: (m, l10n, locale) => biMeaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _financeCounted(m, l10n, false),
    details: (m, l10n, format) => _financeDetails(m, l10n, format, false),
  ),
};
