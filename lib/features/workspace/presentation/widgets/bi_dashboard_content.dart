// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one analysis' dashboard says, as plain content: strings and numbers,
// no widgets. The dashboard on screen and the PDF both render THIS, so the
// report is the screen on paper and the two cannot disagree. Every figure
// comes from [bi_analysis.dart] / [bi_composition.dart] over the module's
// own answers.
import 'package:intl/intl.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_analysis.dart';
import '../../domain/bi_composition.dart';
import '../../domain/bi_modules.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_report_content.dart';
import '../../domain/bi_result.dart';
import '../../domain/bi_sales_from.dart';
import '../../domain/kpi_classes.dart' show heldKpiIds;
import '../../domain/kpi_contract.dart';
import '../../domain/kpi_session_sales.dart' show isSessionSalesKpi;
import '../../domain/kpi_unit.dart';
import 'bi_comparison_label.dart';
import 'bi_module_section.dart' show BiModuleView, biChangeLabel;
import 'bi_session_views.dart' show sessionNoneText;
import 'bi_toolbar.dart' show biDimensionName, biPeriodLabel;

export '../../domain/bi_report_content.dart';

/// The short axis label of [p]: the Monday of a week, "Oct", "Q3", "2026".
String _biShortPeriodLabel(BiPeriod p, String locale) => switch (p.grain) {
  BiGrain.week => DateFormat.Md(locale).format(p.firstDay),
  BiGrain.month => DateFormat.MMM(locale).format(DateTime(p.year, p.index)),
  BiGrain.quarter => 'Q${p.index}',
  BiGrain.year => '${p.year}',
};

/// What a dashboard says beyond its module's own answers: the extra reads a composition needs, already awaited, and what
/// the page around the card did to it.
class BiDashboardExtras {
  const BiDashboardExtras({this.groupedByLevel, this.invoiced, this.scope, this.missingGroups, this.beside = const []});

  /// What stands under the figure as lines of its own, for paper only: the page on screen draws them itself.
  final List<String> beside;

  /// What the figures are narrowed to, in words; null for the whole business.
  final String? scope;

  /// The dimension the page is grouped by when its groups are not in this content.
  final String? missingGroups;

  /// The module's result grouped by level (seat time).
  final BiResult? groupedByLevel;

  /// The invoiced figure of the same period (for the collection).
  final BiResult? invoiced;
}

/// Builds the content of [module]'s dashboard.
BiDashboardContent biDashboardContent({
  required BiModule module,
  required BiModuleView view,
  required BiResult result,
  required BiSeries series,
  required BiDashboardExtras extras,
  required AppLocalizations l10n,
  required String locale,
  required DateTime from,
  required DateTime to,
  required DateTime now,
}) => _DashboardBuilder(
  module: module,
  view: view,
  result: result,
  series: series,
  extras: extras,
  l10n: l10n,
  locale: locale,
  from: from,
  to: to,
  now: now,
).build();

/// One dashboard's build: the shared reads (run rate, the basis the
/// present is judged by) once, then one method per block of content.
class _DashboardBuilder {
  _DashboardBuilder({
    required this.module,
    required this.view,
    required this.result,
    required this.series,
    required this.extras,
    required this.l10n,
    required this.locale,
    required this.from,
    required this.to,
    required this.now,
  }) : agg = module.aggregation;

  static const _need = 4;

  /// What the module's figure is dated by.
  KpiDateBasis get _dateBasis => kpiDefinitionOf(module.id)!.dateBasis;

  final BiModule module;
  final BiModuleView view;
  final BiResult result;
  final BiSeries series;
  final BiDashboardExtras extras;
  final AppLocalizations l10n;
  final String locale;
  final DateTime from;
  final DateTime to;
  final DateTime now;
  final KpiAggregation agg;

  /// Where the running period is heading, as an estimate beside the figure. None where most of the period before fell on a
  /// few days: then a share of the days gone by is no share of the amount.
  late final BiRunRate? rate = (series.previous?.sameDays?.onFewDays ?? false) || _dateBasis == KpiDateBasis.occurrenceDue
      ? null
      : runRateOf(series.current, from: from, to: to, now: now, aggregation: agg);

  String format(num v) => view.value(v, locale, result.currency);
  String periodLabel(BiPeriod p) => biPeriodLabel(p, l10n, locale);
  String changeText(BiChange c) =>
      biChangeLabel(c, l10n, locale, format: format);
  String kindLabel(BiBarKind k) => switch (k) {
    BiBarKind.current => l10n.biKindCurrent,
    BiBarKind.previous => l10n.biKindPrevious,
    BiBarKind.yearAgo => l10n.biKindYearAgo,
  };

  /// The change without the period it is against, which stands beside it: of the same days it says so.
  String judgedText(BiCompared c) =>
      c.against == BiAgainst.sameDays ? l10n.biChangeSameDays(changeText(c.change)) : changeText(c.change);

  /// The present against [past]; null when there is nothing to compare with.
  BiCompared? against(BiSeriesPoint? past) =>
      biCompared(series.current, past, aggregation: agg, dateBasis: _dateBasis);

  /// The two earlier periods the present is held against, where they are there.
  late final List<({BiBarKind kind, BiSeriesPoint past, BiCompared compared})> _comparisons = [
    for (final (kind, past) in [
      (BiBarKind.previous, series.previous),
      (BiBarKind.yearAgo, series.yearAgo),
    ])
      if (against(past) case final compared?) (kind: kind, past: past!, compared: compared),
  ];

  late final percent = NumberFormat.decimalPercentPattern(
    locale: locale,
    decimalDigits: 1,
  );
  String share(double s) => percent.format(s);
  String hours(num v) =>
      '${NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 1).format(v)} h';

  List<BiChipContent> chips() => [
    for (final (:kind, :past, :compared) in _comparisons)
      BiChipContent(
        kind: kind,
        direction: directionOf(compared.change),
        label: biComparisonLabel(
          changeText(compared.change),
          l10n,
          against: compared.against,
          past: format(past.value!),
          grain: result.period.grain,
          yearAgo: kind == BiBarKind.yearAgo,
        ),
      ),
  ];

  String? narrative() {
    final lead = _comparisons.where((c) => !c.compared.change.undefined).firstOrNull;
    if (lead == null) return null;
    final label = kindLabel(lead.kind).toLowerCase();
    final words = judgedText(lead.compared);
    return switch (directionOf(lead.compared.change)) {
      BiDirection.up => l10n.biNarrativeUp(label, words),
      BiDirection.down => l10n.biNarrativeDown(label, words),
      _ => l10n.biNarrativeFlat(label),
    };
  }

  List<BiBarContent> bars() => [
    for (final bar in comparisonBars(series))
      if (_comparisons.where((c) => c.kind == bar.kind && !c.compared.change.undefined).firstOrNull?.compared case final compared?)
        BiBarContent(bar: bar, change: judgedText(compared), direction: directionOf(compared.change))
      else
        BiBarContent(bar: bar, change: null, direction: BiDirection.unknown),
  ];

  List<BiCompositionContent> compositions() {
    final detail = result.total.current.detail;
    if (detail is SeatCapacityKpi) return _seatCompositions(detail);
    if (module.id == biCollectedModuleId) {
      final inv = extras.invoiced?.total.current.detail;
      if (inv is FinanceSummaryKpi && detail is FinanceSummaryKpi) {
        return [_collectionComposition(inv, detail)];
      }
    }
    return const [];
  }

  List<BiCompositionContent> _seatCompositions(SeatCapacityKpi detail) {
    final out = <BiCompositionContent>[];
    final labels = SeatTimeLabels(
      reserved: l10n.biSeatReserved,
      free: l10n.biSeatFree,
      closed: l10n.biSeatClosed,
    );
    final parts = seatTimeComposition(detail, labels);
    if (parts != null) {
      final reserved =
          parts.where((p) => p.key == BiPart.reserved.name).firstOrNull;
      out.add(
        BiCompositionContent(
          title: l10n.biCompositionTitle,
          shares: parts,
          formatValue: hours,
          formatShare: share,
          centreValue: share(reserved?.share ?? 0),
          centreLabel: '${labels.reserved} · ${l10n.biSeatCentre}',
        ),
      );
    }
    final rows = extras.groupedByLevel?.groups;
    final byLevel = rows == null
        ? null
        : sharesOf(
            rows,
            labelOf: (r) => r.label ?? r.key,
            otherLabel: l10n.biRemainder,
          );
    if (byLevel != null) {
      out.add(
        BiCompositionContent(
          title: l10n.biShareByLevel,
          shares: byLevel,
          formatValue: hours,
          formatShare: share,
          centreValue: hours(byLevel.fold<num>(0, (a, s) => a + s.value)),
          centreLabel: l10n.biSeatReserved,
        ),
      );
    }
    return out;
  }

  BiCompositionContent _collectionComposition(
    FinanceSummaryKpi inv,
    FinanceSummaryKpi detail,
  ) {
    final parts = collectionComposition(
      invoiced: inv.invoicedLessCreditsMinor,
      collected: detail.collectedMinor,
      collectedLabel: l10n.biCollectionCollected,
      outstandingLabel: l10n.biCollectionOutstanding,
    );
    if (parts == null) {
      return BiCompositionContent(
        title: l10n.biCompositionTitle,
        none: l10n.biCollectionNoComposition,
      );
    }
    final collected =
        parts.where((p) => p.key == BiPart.collected.name).firstOrNull;
    return BiCompositionContent(
      title: l10n.biCompositionTitle,
      shares: parts,
      formatValue: format,
      formatShare: share,
      centreValue: share(collected?.share ?? 0),
      centreLabel:
          '${l10n.biCollectionCollected} · ${l10n.biCollectionCentre}',
    );
  }

  /// Why a figure of the classes has no number, which the page says beside its card.
  String? get _whyNone => (heldKpiIds.contains(module.id) || isSessionSalesKpi(module.id)) && result.total.current.value(agg) == null
      ? sessionNoneText(l10n, module.id, result.total.current)
      : null;

  /// [estimate] with the sales it is drawn from behind it; a figure that holds none keeps its sentence.
  String _drawnFrom(String estimate) => switch (biSalesFrom(module.id, result.total.current)) {
    BiSalesFrom.invoices => l10n.biEstimateInvoicesOnly(estimate),
    BiSalesFrom.invoicesAndTill => l10n.biEstimateWithTill(estimate),
    null => estimate,
  };

  BiDashboardContent build() {
    final chipList = chips();
    final forecast = forecastOf(series, aggregation: agg);
    final next = forecast?.points.first;
    final rate = this.rate;
    return BiDashboardContent(
      title: view.title(l10n),
      scope: extras.scope,
      period: periodLabel(result.period),
      figure: view.value(
        result.total.current.value(agg),
        locale,
        result.currency,
      ),
      basis: view.basis(result.total.current, l10n, locale),
      series: series,
      forecast: forecast,
      chips: chipList,
      bars: bars(),
      compositions: compositions(),
      // paper has nothing to open: it prints both sorts of note
      notes: [
        ?_whyNone,
        // a further currency is named by its own amount, never added
        for (final other in result.further) view.value(other.total.current.value(agg), locale, other.currency),
        ...extras.beside,
        if (extras.missingGroups case final by?) l10n.biExportNotGrouped(biDimensionName(l10n, by)),
        // why there is no number is said once; two accounts may well say the same line
        for (final line in [
          ?view.note(result.total.current, l10n, locale),
          ...view.counted(result.total.current, l10n, locale),
        ])
          if (line != _whyNone) line,
      ],
      narrative: narrative(),
      provisionalNote: _comparisons.any((c) => c.compared.provisional)
          ? l10n.biProvisionalNote
          : null,
      runRate: rate == null ? null : _drawnFrom(l10n.biRunRate(format(rate.projected))),
      projectionBasis: forecast != null
          ? _drawnFrom(l10n.biProjectionBasis(forecast.basis))
          : (l10n.biProjectionNotEnough(series.history.length, _need)),
      projectionNext: next == null
          ? null
          : l10n.biProjectionNext(
              periodLabel(next.period),
              format(next.value),
              format(next.low),
              format(next.high),
              l10n.biProjectionLabel,
            ),
      format: format,
      counts: KpiUnit.fromWire(module.metric.unit) == KpiUnit.count,
      periodLabel: periodLabel,
      shortLabel: (p) => _biShortPeriodLabel(p, locale),
      kindLabel: kindLabel,
      projectedLabel: l10n.biProjectionLabel,
      noDataLabel: l10n.biNoDataLabel,
      standingLabel: (standing) => switch (standing) {
        BiStanding.whole => null,
        BiStanding.running => l10n.biRunningLabel,
        BiStanding.incomplete => l10n.biIncompleteLabel,
      },
      noComparisonLabel: l10n.biDeltaNone,
      evolutionTitle: l10n.biEvolutionTitle,
      compareTitle: l10n.biCompareTitle,
    );
  }
}
