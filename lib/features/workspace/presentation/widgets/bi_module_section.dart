// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1923 B — one module on the Web-BI page: its own loading, refusal and
// failure, the figure, the comparison, the one line that changes its
// meaning, the rows as a table or a chart (the SAME rows, the same
// formatted values) and where it comes from; how it is counted is the
// page's (BiHowCounted). A section that fails fails alone; an undefined figure is a dash and a reason, never a 0.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_class_scope.dart' show BiPageCard;
import '../../domain/bi_modules.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_classes.dart' show fillRateKpiId;
import '../../domain/kpi_contract.dart';
import '../../domain/kpi_not_here.dart';
import '../../providers/bi_providers.dart';
import '../../providers/workspace_providers.dart';
import 'bi_bank_views.dart';
import 'bi_customer_views.dart';
import 'bi_dashboard.dart';
import 'bi_figure_parts.dart';
import 'bi_finance_views.dart';
import 'bi_item_views.dart';
import 'bi_notes.dart';
import 'bi_overview_views.dart';
import 'bi_project_views.dart';
import 'bi_purchase_views.dart';
import 'bi_result_views.dart';
import 'bi_sales_views.dart';
import 'bi_scope_line.dart';
import 'bi_session_rows_open.dart';
import 'bi_session_sales_views.dart';
import 'bi_session_views.dart';
import 'bi_teacher_hours.dart';
import 'bi_tile_face.dart';
import 'bi_toolbar.dart';
import 'bi_vendor_views.dart';
import 'capacity_evidence.dart';
import 'capacity_kpi_card.dart';

/// How a module's figures read. One per registered module.
class BiModuleView {
  const BiModuleView({
    required this.title,
    required this.value,
    required this.basis,
    required this.note,
    required this.counted,
    required this.details,
    this.action,
    this.tile,
    this.rowLabel = _ownLabel,
  });

  final String Function(AppLocalizations l10n) title;

  /// The figure, or a dash when it is undefined.
  final String Function(num? value, String locale, String? currency) value;

  /// The figure's two sides ("25 of 100 seat-hours reserved").
  final String Function(BiMeasure m, AppLocalizations l10n, String locale)
  basis;

  /// The one line that stays under the figure, because the figure would be
  /// read wrongly without it (it ends today, it is partial, something is
  /// left out); null when there is none.
  final String? Function(BiMeasure m, AppLocalizations l10n, String locale)
  note;

  /// How the figure is counted, and what [note] had no room for: the page
  /// says it once under "How this is counted", paper prints it with [note].
  final List<String> Function(
    BiMeasure m,
    AppLocalizations l10n,
    String locale,
  )
  counted;

  /// Its definition and what it is made of, on the page only, after
  /// [counted]. It reads the reader's [AppFormat] (locale and
  /// clock preference), not a bare locale: a time in it follows the
  /// person's clock.
  final List<String> Function(
    BiMeasure m,
    AppLocalizations l10n,
    AppFormat format,
  )
  details;

  /// #2582 — what the card offers beyond reading it (the allocation rules,
  /// #5208 the lines behind the amounts of [BiResult]).
  final Widget Function(BuildContext context, BiResult result)? action;

  /// What its tile on the Overview says of its own; null says the figure.
  final BiTileFaceOf? tile;

  /// #3294 — the name of one of the module's own rows (a cohort, a level,
  /// a customer's rank); null leaves the row's label.
  final String? Function(BiRow row, AppLocalizations l10n, String locale)
  rowLabel;

  static String? _ownLabel(BiRow row, AppLocalizations l10n, String locale) =>
      null;

  /// [rows], each named by [rowLabel] where it names it.
  List<BiRow> labelled(
    List<BiRow> rows,
    AppLocalizations l10n,
    String locale,
  ) => [
    for (final row in rows)
      BiRow(
        key: row.key,
        label: rowLabel(row, l10n, locale) ?? row.label,
        current: row.current,
        compared: row.compared,
      ),
  ];
}

// The BI table's column renderers: locale-aware (NumberFormat,
// MoneyFormat), not the plain file formatters of lib/core (#2385).
/// A share as a percentage with one decimal; a dash when it is undefined.
String biPercentCell(num? v, String locale, String? currency) => v == null
    ? '—'
    : NumberFormat.decimalPercentPattern(
        locale: locale,
        decimalDigits: 1,
      ).format(v);

SeatCapacityKpi? _seat(BiMeasure m) => m.detail as SeatCapacityKpi?;

/// An amount in [currency]; a dash when it is unknown or has no
/// currency — never a default euro (#1924).
String biMoneyCell(num? v, String locale, String? currency) =>
    v == null || currency == null || currency.isEmpty
    ? '—'
    : MoneyFormat(currency, locale: locale).formatMinor(v.toInt());

/// What changes the meaning of the seat figure: why there is none, or which
/// time and which places it does not count.
List<String> _seatMeaning(BiMeasure m, AppLocalizations l10n, String locale) => [
  if (_seat(m) case final k?)
    for (final line in capacityKpiNotes(k, l10n, locale))
      if (line != l10n.capacityKpiKnownZero) line,
];

/// The views of the registered modules (conformance-tested).
final biModuleViews = <String, BiModuleView>{
  'capacity.seat_utilisation': BiModuleView(
    title: (l10n) => l10n.capacityKpiTitle,
    value: biPercentCell,
    basis: (m, l10n, locale) => switch (_seat(m)) {
      final k? => capacityKpiRatioLine(k, l10n, locale),
      null => '',
    },
    note: (m, l10n, locale) => _seatMeaning(m, l10n, locale).firstOrNull,
    counted: (m, l10n, locale) => [
      ..._seatMeaning(m, l10n, locale).skip(1),
      if (_seat(m) case final k? when k.hasValue && k.quality.contains(KpiQuality.knownZero))
        l10n.capacityKpiKnownZero,
    ],
    details: (m, l10n, format) => switch (_seat(m)) {
      final k? => capacityKpiDetails(k, l10n, format),
      null => const [],
    },
  ),
  ...financeModuleViews,
  ...purchaseModuleViews,
  ...overviewModuleViews,
  ...customerModuleViews,
  ...vendorModuleViews,
  ...salesModuleViews,
  ...itemModuleViews,
  ...bankModuleViews,
  ...sessionModuleViews,
  ...sessionSalesModuleViews,
  ...projectModuleViews,
};

/// The change, worded: "+3.2 pp" for a ratio; for an amount the
/// difference in its unit ([format]) and the relative change beside it,
/// "+150,00 € (+12.5 %)"; "—" when it is undefined.
String biChangeLabel(
  BiChange c,
  AppLocalizations l10n,
  String locale, {
  String Function(num value)? format,
}) {
  String sign(num v) => v > 0 ? '+' : '';
  final one = NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: 1,
  );
  final percent = NumberFormat.decimalPercentPattern(
    locale: locale,
    decimalDigits: 1,
  );
  if (c.points case final p?) {
    final s = '${sign(p)}${one.format(p)}';
    return l10n.biChangePoints(s);
  }
  final relative = c.relative == null
      ? null
      : '${sign(c.relative!)}${percent.format(c.relative)}';
  if (c.absolute case final a?) {
    final absolute = '${sign(a)}${format == null ? one.format(a) : format(a)}';
    return relative == null ? absolute : '$absolute ($relative)';
  }
  return relative ?? '—';
}

class BiModuleSection extends ConsumerWidget {
  const BiModuleSection({super.key, required this.module, required this.query, this.card});

  final BiModule module;
  final BiQueryContext query;

  /// What the open report narrows this card to; null without a report.
  final BiPageCard? card;

  /// Asks for the figure again and, where the card draws one, for its evolution line: each once, for every card that
  /// shares the read.
  void _refresh(WidgetRef ref, String workspaceId, BiQueryContext query, BiResult? shown) {
    ref.invalidate(biModuleResultProvider(workspaceId, module.id, query));
    if (shown == null || query.view != BiView.dashboard) return;
    ref.invalidate(biEvolutionOf(ref, workspaceId, module.id, query, shown));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = this.query.narrowedTo(card?.filter);
    final several = card?.refused ?? false;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final view = biModuleViews[module.id];
    if (workspace == null || view == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final unsupported = module.unsupported(query);
    final provider = biModuleResultProvider(workspace.id, module.id, query);
    // An unsupported context is refused HERE, before any read.
    final result = unsupported.isEmpty && !several ? ref.watch(provider) : null;
    return Card(
      key: ValueKey('bi-module-${module.id}'),
      // The page's grid spaces the analyses.
      margin: EdgeInsets.zero,
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(view.title(l10n), style: theme.textTheme.titleMedium)),
              if (unsupported.isEmpty && !several)
                IconButton(
                  key: const ValueKey('bi-refresh'),
                  tooltip: l10n.biRefresh,
                  onPressed: result is AsyncLoading ? null : () => _refresh(ref, workspace.id, query, result?.value),
                  icon: const Icon(Icons.refresh),
                ),
            ]),
            if (card case final c?)
              BiScopeLine(
                workspaceId: workspace.id,
                id: module.id,
                filter: c.filter,
                unapplied: c.unapplied,
                refused: c.refused,
              ),
            switch (result) {
              null when several => const SizedBox.shrink(),
              null => _refusal(l10n, unsupported, false),
              AsyncData(:final value) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Result(module: module, view: view, query: query, result: value),
                  // every further currency stands apart, as an answer of its own
                  for (final other in value.further) ...[
                    const Divider(),
                    _Result(
                      key: ValueKey('bi-currency-${other.currency}'),
                      module: module,
                      view: view,
                      query: query,
                      result: other,
                    ),
                  ],
                ],
              ),
              // #4414 kept: typed refusals as themselves, the rest is shared
              AsyncError(:final error) => switch (error) {
                BiRefused(:final reasons, :final groupBudgetExceeded) =>
                  _refusal(l10n, reasons, groupBudgetExceeded),
                KpiForbidden() => Text(
                  l10n.biForbidden,
                  key: const ValueKey('bi-forbidden'),
                ),
                // Another version of the figure: asking again changes nothing.
                KpiIncompatible() => Text(
                  l10n.biIncompatible,
                  key: const ValueKey('bi-incompatible'),
                ),
                // Nobody answers it here yet: words, and nothing to ask again.
                KpiNotHere() => Text(
                  l10n.sessionSalesNotHere,
                  key: const ValueKey('bi-not-here'),
                ),
                _ => ReadFailureBanner(
                  key: const ValueKey('bi-unavailable'),
                  error: error,
                  retryKey: const ValueKey('bi-retry'),
                  onRetry: () => ref.invalidate(provider),
                ),
              },
              _ => const LoadingView(),
            },
          ],
        ),
      ),
    );
  }

  Widget _refusal(
    AppLocalizations l10n,
    Set<BiUnsupported> reasons,
    bool budget,
  ) => Text(
    [
      if (reasons.contains(BiUnsupported.grain))
        l10n.biRefusedGrain,
      if (reasons.contains(BiUnsupported.comparison))
        l10n.biRefusedComparison,
      if (reasons.contains(BiUnsupported.grouping))
        l10n.biRefusedGrouping,
      if (budget)
        l10n.biRefusedBudget(biGroupBudget),
    ].join(' '),
    key: const ValueKey('bi-refused'),
  );
}

/// The comparison with the period before, after the sign of the change
/// said in words, not by colour.
class _Result extends ConsumerWidget {
  const _Result({
    super.key,
    required this.module,
    required this.view,
    required this.query,
    required this.result,
  });

  final BiModule module;
  final BiModuleView view;
  final BiQueryContext query;
  final BiResult result;

  /// #3617 — the module's rows, from the result on screen, [as] a table or
  /// a chart: under the figure, and what a figure opens beside it.
  Widget _rows(BuildContext context, BiView as, {VoidCallback? Function(BiRow row)? openOf}) {
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    final agg = module.aggregation;
    final comparedPeriod = result.comparedPeriod;
    String amount(num v) => view.value(v, locale, result.currency);
    return BiRows(
      rows: [...view.labelled(result.groups, l10n, locale), result.total],
      view: as,
      aggregation: agg,
      format: (v) => view.value(v, locale, result.currency),
      change: (row) =>
          biChangeLabel(changeOf(row, agg), l10n, locale, format: amount),
      comparedLabel: comparedPeriod == null
          ? null
          : biPeriodLabel(comparedPeriod, l10n, locale),
      groupHeader: query.groupBy == null
          ? null
          : biDimensionName(l10n, query.groupBy!),
      openOf: openOf,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    final theme = Theme.of(context);
    final agg = module.aggregation;
    final total = result.total;
    final comparedPeriod = result.comparedPeriod;
    final compared = total.compared;
    final small = theme.textTheme.bodySmall;
    String amount(num v) => view.value(v, locale, result.currency);
    final comparedLabel = comparedPeriod == null
        ? ''
        : biPeriodLabel(comparedPeriod, l10n, locale);

    final note = biNotesOf(view, result, l10n, appFormatOf(context)).under;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    VoidCallback? opens(BiRow row) =>
        projectRowOpener(context, module.id, result.period, row) ??
        sessionRowsOpener(context, workspaceId, module.id, query, result, row);
    final openFigure = opens(total);
    final drill = module.drill;
    final mayDrill =
        drill != null &&
        ref.watch(myPermissionsProvider).contains(drill.permission);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (query.view == BiView.dashboard)
          // #3617 — a click on the figure opens its rows beside it.
          BiFigureOpen(
            key: ValueKey('bi-figure-open-${module.id}'),
            period: biPeriodLabel(result.period, l10n, locale),
            rows: _rows(context, BiView.table),
            onOpen: openFigure,
            child: BiDashboard(
              module: module,
              view: view,
              query: query,
              result: result,
            ),
          )
        else ...[
        Text(
          biPeriodLabel(result.period, l10n, locale),
          key: const ValueKey('bi-result-period'),
          style: small,
        ),
        Text(
          view.value(total.current.value(agg), locale, result.currency),
          key: const ValueKey('bi-value'),
          style: theme.textTheme.headlineMedium,
        ),
        if (total.current.detail case final SeatCapacityKpi k)
          CapacityEvidence(kpi: k),
        Text(view.basis(total.current, l10n, locale)),
        if (comparedPeriod != null && compared != null)
          BiComparedLine(
            change: changeOf(total, agg),
            text: l10n.biComparedLine(
              comparedLabel,
              view.value(compared.value(agg), locale, result.currency),
              biChangeLabel(changeOf(total, agg), l10n, locale, format: amount),
            ),
          ),
        ],
        if (query.comparison == BiComparison.previousYear && comparedPeriod == null)
          Text(l10n.biNoSameWeek, key: const ValueKey('bi-no-same-week'), style: small),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(note, key: const ValueKey('bi-note'), style: small),
          ),
        const SizedBox(height: AppSpacing.sm),
        if (query.view != BiView.dashboard)
          _rows(context, query.view, openOf: opens)
        // the dashboard draws the levels itself; every other cut stands under it as its table
        else if (result.groups.isNotEmpty && query.groupBy != BiDrill.levelParameter)
          _rows(context, BiView.table, openOf: opens),
        if (openFigure != null)
          BiSessionRowsButton(
            key: const ValueKey('bi-session-rows'),
            moduleId: module.id,
            onPressed: openFigure,
            oneFilter: result.groups.any((g) => !g.current.unknown && opens(g) == null),
          ),
        // of the whole business: a page narrowed to something would show hours that are not these
        if (workspaceId != null && module.id == fillRateKpiId && query.filter == null)
          BiTeacherHoursButton(workspaceId: workspaceId, period: result.period),
        if (drill != null)
          if (mayDrill) TextButton.icon(
                  key: const ValueKey('bi-drill'),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(l10n.biOpenSource),
                  // push: Back returns to this page and its address.
                  onPressed: () => context.push(drill.target(result.period)),
                ) else Text(
                  l10n.biSourceRestricted,
                  key: const ValueKey('bi-drill-restricted'),
                  style: small,
                ),
        if (view.action case final action?) action(context, result),
      ],
    );
  }
}
