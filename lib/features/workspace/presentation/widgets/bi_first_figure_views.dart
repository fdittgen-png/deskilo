// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the figures the Overview puts first read: a count or an amount of today, the days it looks ahead, and one amount
// per currency where there are several.
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_overview.dart';
import 'bi_module_section.dart';
import 'bi_overview_views.dart' show overviewCountCell;
import 'bi_tile_face.dart';

/// The words one of these figures takes from the language.
typedef _Words = String Function(AppLocalizations l10n);

/// One line per currency, never added; null while the answer is one amount or none.
String? _perCurrency(BiMeasure m, String locale) => switch (m.detail) {
  OverviewFigure(severalCurrencies: true, :final amounts) => [
    for (final a in amounts) biMoneyCell(a.minor, locale, a.currency),
  ].join('\n'),
  _ => null,
};

/// That a past period is answered with today's value.
String? _todayOnly(BiMeasure m, AppLocalizations l10n, String locale) =>
    m.reasons.contains('current_state') ? l10n.overviewCurrentState : null;

/// The view of an amount of today under [title], explained by [definition].
BiModuleView _amountView(_Words title, _Words definition) => BiModuleView(
  title: title,
  value: biMoneyCell,
  basis: (m, l10n, locale) => _perCurrency(m, locale)?.replaceAll('\n', ' · ') ?? '',
  note: _todayOnly,
  counted: (m, l10n, locale) => const [],
  tile: (m, l10n, locale) => BiTileFace(label: title(l10n), figure: _perCurrency(m, locale)),
  details: (m, l10n, format) => [definition(l10n)],
);

/// The view of a count of today under [title], explained by [definition]; [ahead] names it by the days it looks ahead.
BiModuleView _countView(
  _Words title,
  _Words definition, {
  String Function(AppLocalizations l10n, int days)? ahead,
}) => BiModuleView(
  title: title,
  value: overviewCountCell,
  basis: (m, l10n, locale) => '',
  note: _todayOnly,
  counted: (m, l10n, locale) => const [],
  tile: (m, l10n, locale) => BiTileFace(
    label: switch ((ahead, m.detail)) {
      (final named?, OverviewFigure(:final days?)) => named(l10n, days),
      _ => title(l10n),
    },
  ),
  details: (m, l10n, format) => [definition(l10n)],
);

/// The views of the six figures, by module.
final firstFigureViews = <String, BiModuleView>{
  openReceivablesKpiId: _amountView((l10n) => l10n.overviewOpenReceivables, (l10n) => l10n.overviewOpenReceivablesDefinition),
  counterTodayKpiId: _amountView((l10n) => l10n.overviewCounterToday, (l10n) => l10n.overviewCounterTodayDefinition),
  openPayablesKpiId: _amountView((l10n) => l10n.cashHubToPay, (l10n) => l10n.overviewOpenPayablesDefinition),
  openQuotesKpiId: _countView((l10n) => l10n.overviewOpenQuotes, (l10n) => l10n.overviewOpenQuotesDefinition),
  appointmentsAheadKpiId: _countView(
    (l10n) => l10n.overviewAppointmentsTitle,
    (l10n) => l10n.overviewAppointmentsDefinition,
    ahead: (l10n, days) => l10n.overviewAppointmentsAhead(days),
  ),
  stockBelowMinimumKpiId: _countView(
    (l10n) => l10n.overviewStockBelowMinimum,
    (l10n) => l10n.overviewStockBelowMinimumDefinition,
  ),
};
