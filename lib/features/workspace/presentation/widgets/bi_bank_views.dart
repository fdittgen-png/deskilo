// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5206 — the bank cards of the analytics page: what entered and left each
// account and what is still unexplained, the bank's booking day as their
// date, the days the statements cover, and what is reported apart.
import '../../../../core/i18n/app_format.dart' show AppFormat, DateShape;
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_bank.dart';
import 'bi_module_section.dart';

BankMovementsKpi? _bank(BiMeasure m) => m.detail as BankMovementsKpi?;

/// What each account says beside the figure: its own figure when several
/// are shown apart, the days its statements cover, and what is reported
/// apart of it.
List<String> _accountLines(
  BankMovementsKpi k,
  String moduleId,
  AppLocalizations l10n,
  String locale,
) {
  // A statement's day is a calendar day: no clock or zone to follow.
  final date = AppFormat(
    locale: locale,
    currencyCode: '',
  ).dates(DateShape.date);
  final several = k.accounts.length > 1;
  return [
    for (final a in k.accounts) ...[
      if (several)
        l10n.biBankAccountFigure(
          a.account,
          biMoneyCell(a.figure(moduleId), locale, a.currency),
        ),
      l10n.biBankCoverage(
        a.account,
        date.format(a.firstDay),
        date.format(a.lastDay),
      ),
      if (moduleId == bankInflowsKpiId && a.recordedInMinor != 0)
        l10n.biBankRecordedApart(
          biMoneyCell(a.recordedInMinor, locale, a.currency),
        ),
      if (moduleId == bankInflowsKpiId && a.setAsideInMinor != 0)
        l10n.biBankSetAsideApart(
          biMoneyCell(a.setAsideInMinor, locale, a.currency),
        ),
      if (moduleId == bankOutflowsKpiId && a.setAsideOutMinor != 0)
        l10n.biBankSetAsideApart(
          biMoneyCell(a.setAsideOutMinor, locale, a.currency),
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
              biMoneyCell(a.unexplainedInMinor, locale, a.currency),
              biMoneyCell(a.unexplainedOutMinor, locale, a.currency),
            )
          : l10n.biBankUnexplainedPart(
              biMoneyCell(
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
  details: (m, l10n, format) => [definition(l10n)],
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
