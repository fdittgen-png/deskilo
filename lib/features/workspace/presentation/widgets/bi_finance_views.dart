// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the invoiced and the collected money read on the analysis page.
import 'package:intl/intl.dart';

import '../../../../core/time/workspace_time.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_contract.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';

FinanceSummaryKpi? _finance(BiMeasure m) => m.detail as FinanceSummaryKpi?;

/// How the figure is counted: what its one line had no room for, and that a zero was measured.
List<String> _financeCounted(BiMeasure m, AppLocalizations l10n, bool invoiced) => [
  ...biMeaning(m, l10n).skip(1),
  if (m.quality.contains(KpiQuality.knownZero))
    if (invoiced) l10n.biFinanceInvoicedZero else l10n.biFinanceCollectedZero,
];

/// What the figure is, which report shows the same one, and when it was read.
List<String> _financeDetails(
  BiMeasure m,
  AppLocalizations l10n,
  String locale,
  bool invoiced,
) {
  final k = _finance(m);
  if (k == null) return const [];
  final date = DateFormat.yMMMd(locale);
  return [
    if (invoiced)
      l10n.biFinanceInvoicedDefinition
    else
      l10n.biFinanceCollectedDefinition,
    l10n.biFinanceNotProfit,
    l10n.biFinanceSameAsReport,
    if (k.lastChangeAt case final last?)
      l10n.biFinanceLastChange(date.format(WorkspaceTime.wall(last))),
    l10n.biFinanceComputed(date.format(WorkspaceTime.wall(k.computedAt))),
  ];
}

/// The views of the two figures of the finance summary.
final financeModuleViews = <String, BiModuleView>{
  'finance.invoiced': BiModuleView(
    title: (l10n) => l10n.biFinanceInvoiced,
    value: biMoneyCell,
    basis: (m, l10n, locale) => m.unknown ? '' : switch (_finance(m)) {
      final k? =>
        l10n.biFinanceInvoicedBasis(
              k.invoices,
              biMoneyCell(k.creditNotesMinor, locale, k.currency),
            ),
      null => '',
    },
    note: (m, l10n, locale) => biMeaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _financeCounted(m, l10n, true),
    details: (m, l10n, format) => _financeDetails(m, l10n, format.locale, true),
  ),
  'finance.collected': BiModuleView(
    title: (l10n) => l10n.biFinanceCollected,
    value: biMoneyCell,
    basis: (m, l10n, locale) => m.unknown ? '' : switch (_finance(m)) {
      final k? =>
        l10n.biFinanceCollectedBasis(k.matches),
      null => '',
    },
    note: (m, l10n, locale) => biMeaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _financeCounted(m, l10n, false),
    details: (m, l10n, format) => _financeDetails(m, l10n, format.locale, false),
  ),
};
