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
import 'bi_notes.dart';
import 'bi_tile_face.dart';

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
  bool leftOut(BankAccountMovements a) => k.sums.any((s) => s.currency == a.currency && s.ownTransfersLeftOut);
  return [
    for (final a in k.accounts) ...[
      if (several)
        l10n.biBankAccountFigure(
          a.account,
          biMoneyCell(a.figure(moduleId, added: leftOut(a)), locale, a.currency),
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
      if (moduleId == bankInflowsKpiId &&
          a.setAsideInMinor != (leftOut(a) ? a.ownTransferInMinor : 0))
        l10n.biBankSetAsideApart(
          biMoneyCell(a.setAsideInMinor - (leftOut(a) ? a.ownTransferInMinor : 0), locale, a.currency),
        ),
      if (leftOut(a) && _ownTransfer(a, moduleId) != 0)
        l10n.biBankOwnTransferApart(biMoneyCell(_ownTransfer(a, moduleId), locale, a.currency)),
      ?_ownMoneyApart(a, moduleId, l10n, locale),
      if (moduleId == bankOutflowsKpiId &&
          a.setAsideOutMinor != (leftOut(a) ? a.ownTransferOutMinor : 0))
        l10n.biBankSetAsideApart(
          biMoneyCell(a.setAsideOutMinor - (leftOut(a) ? a.ownTransferOutMinor : 0), locale, a.currency),
        ),
    ],
  ];
}

/// What of the figure [moduleId] of [a] only moved between own accounts.
int _ownTransfer(BankAccountMovements a, String moduleId) => switch (moduleId) {
  bankInflowsKpiId => a.ownTransferInMinor,
  bankOutflowsKpiId => a.ownTransferOutMinor,
  _ => 0,
};

/// The owner's own money put in or taken out of [a], which the figure [moduleId] leaves out; null when there is none.
String? _ownMoneyApart(BankAccountMovements a, String moduleId, AppLocalizations l10n, String locale) {
  final minor = switch (moduleId) {
    bankInflowsKpiId => a.ownMoneyInMinor,
    bankOutflowsKpiId => a.ownMoneyOutMinor,
    _ => 0,
  };
  return minor == 0 ? null : l10n.biBankOwnMoneyApart(biMoneyCell(minor, locale, a.currency));
}

/// What changes the meaning of a bank figure: the amounts of two currencies, which make no one figure; the days without a
/// statement; and that several accounts are added without the transfers between them.
List<String> _bankMeaning(BiMeasure m, String moduleId, AppLocalizations l10n, String locale) {
  final sums = _bank(m)?.sums ?? const <BankCurrencySum>[];
  String amount(BankCurrencySum s) => biMoneyCell(s.figure(moduleId), locale, s.currency);
  return biMeaning(
    m,
    l10n,
    currencies: false,
    dash: [
      if (m.reasons.contains('no_statements')) l10n.biBankNoStatements,
      if (m.reasons.contains('several_accounts')) l10n.biBankSeveralAccounts,
      if (sums.length > 1)
        [
          for (final s in sums)
            if (s.accounts > 1) l10n.biBankAccountsAddedIn(amount(s), s.accounts) else amount(s),
        ].join(' · '),
    ],
    partly: [if (m.reasons.contains('coverage_partial')) l10n.biBankCoveragePartial],
    leftOut: [
      if (sums case [final one] when one.accounts > 1) l10n.biBankAccountsAdded(one.accounts),
    ],
  );
}

/// The tile of a bank figure: the accounts it adds, one line per currency when there are several (never one amount), and
/// that days are missing when the statements do not cover the month.
BiTileFace _bankTile(BiMeasure m, String moduleId, AppLocalizations l10n, String locale) {
  final k = _bank(m);
  if (k == null) return const BiTileFace();
  final several = k.sums.length > 1;
  return BiTileFace(
    figure: several
        ? [for (final s in k.sums) biMoneyCell(s.figure(moduleId), locale, s.currency)].join('\n')
        : null,
    lines: [
      for (final s in k.sums)
        if (s.accounts > 1)
          if (several) l10n.biBankAccountsAddedIn(s.currency, s.accounts) else l10n.biBankAccountsAdded(s.accounts),
      if (k.sums.any((s) => !s.coversPeriod)) l10n.biBankPartialSum,
    ],
  );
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
  note: (m, l10n, locale) => _bankMeaning(m, moduleId, l10n, locale).firstOrNull,
  counted: (m, l10n, locale) => [
    ..._bankMeaning(m, moduleId, l10n, locale).skip(1),
    l10n.biBankDateBasis,
    if (_bank(m) case final k?) ..._accountLines(k, moduleId, l10n, locale),
    if (!(_bank(m)?.sums.any((s) => s.ownTransfersLeftOut) ?? false)) l10n.biBankOwnTransfers,
  ],
  tile: (m, l10n, locale) => _bankTile(m, moduleId, l10n, locale),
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
