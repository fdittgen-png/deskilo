// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5206 — the bank cards of the analytics page: what entered and left each
// account and what is still unexplained, the bank's booking day as their
// date, the days the statements cover, and what is reported apart.
import 'package:intl/intl.dart';

import '../../../../core/i18n/app_format.dart' show DateShape;
import '../../../../core/time/workspace_time.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_bank.dart';
import 'bi_module_section.dart';

BankMovementsKpi? _bank(BiMeasure m) => m.detail as BankMovementsKpi?;

String _money(int minor, String locale, String currency) =>
    biMoneyCell(minor, locale, currency);

/// What each account says beside the figure: its own figure when several
/// are shown apart, the days its statements cover, and what is reported
/// apart of it.
List<String> _accountLines(
  BankMovementsKpi k,
  String moduleId,
  AppLocalizations l10n,
  String locale,
) {
  final date = DateFormat.yMMMd(locale);
  final several = k.accounts.length > 1;
  return [
    for (final a in k.accounts) ...[
      if (several)
        l10n.biBankAccountFigure(
          a.account,
          _money(a.figure(moduleId), locale, a.currency),
        ),
      l10n.biBankCoverage(
        a.account,
        date.format(a.firstDay),
        date.format(a.lastDay),
      ),
      if (moduleId == bankInflowsKpiId && a.recordedInMinor != 0)
        l10n.biBankRecordedApart(_money(a.recordedInMinor, locale, a.currency)),
      if (moduleId == bankInflowsKpiId && a.setAsideInMinor != 0)
        l10n.biBankSetAsideApart(_money(a.setAsideInMinor, locale, a.currency)),
      if (moduleId == bankOutflowsKpiId && a.setAsideOutMinor != 0)
        l10n.biBankSetAsideApart(
          _money(a.setAsideOutMinor, locale, a.currency),
        ),
    ],
  ];
}

BiModuleView _bankView(
  String moduleId,
  String Function(AppLocalizations l10n) title,
  String Function(AppLocalizations l10n) definition,
) => BiModuleView(
  title: title,
  value: biMoneyCell,
  basis: (m, l10n, locale) => switch (_bank(m)?.single) {
    final a? when !m.unknown =>
      moduleId == bankUnallocatedKpiId
          ? l10n.biBankUnallocatedBasis(
              _money(a.unexplainedInMinor, locale, a.currency),
              _money(a.unexplainedOutMinor, locale, a.currency),
            )
          : l10n.biBankUnexplainedPart(
              _money(
                moduleId == bankInflowsKpiId
                    ? a.unexplainedInMinor
                    : a.unexplainedOutMinor,
                locale,
                a.currency,
              ),
            ),
    _ => '',
  },
  notes: (m, l10n, locale) => [
    l10n.biBankDateBasis,
    if (m.reasons.contains('several_accounts')) l10n.biBankSeveralAccounts,
    if (_bank(m) case final k?) ..._accountLines(k, moduleId, l10n, locale),
    if (m.reasons.contains('no_statements')) l10n.biBankNoStatements,
    if (m.reasons.contains('coverage_partial')) l10n.biBankCoveragePartial,
    if (m.reasons.contains('amount_not_exact')) l10n.biFinanceNotExact,
    if (m.reasons.contains('period_not_over')) l10n.biFinancePartial,
    l10n.biBankOwnTransfers,
  ],
  details: (m, l10n, format) => [
    definition(l10n),
    if (_bank(m) case final k?)
      l10n.biFinanceComputed(
        format.dates(DateShape.date).format(WorkspaceTime.wall(k.computedAt)),
      ),
  ],
);

/// The bank cards, by module id.
final bankModuleViews = <String, BiModuleView>{
  bankInflowsKpiId: _bankView(
    bankInflowsKpiId,
    (l10n) => l10n.biBankInflowsTitle,
    (l10n) => l10n.biBankInflowsDefinition,
  ),
  bankOutflowsKpiId: _bankView(
    bankOutflowsKpiId,
    (l10n) => l10n.biBankOutflowsTitle,
    (l10n) => l10n.biBankOutflowsDefinition,
  ),
  bankUnallocatedKpiId: _bankView(
    bankUnallocatedKpiId,
    (l10n) => l10n.biBankUnallocatedTitle,
    (l10n) => l10n.biBankUnallocatedDefinition,
  ),
};
