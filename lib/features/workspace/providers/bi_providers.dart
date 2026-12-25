// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1923 B — one query per module and context. The key is the workspace,
// the module and the whole immutable context, so a changed toolbar or a
// workspace switch reads a NEW provider: a late answer to the old
// question lands in a provider nobody watches any more and is never
// shown under the new one. Groups are bounded; past the budget the
// grouping is refused with its reason rather than fanned out.
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/retry.dart' show retryTransient;
import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/settings/settings.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/workspace_time.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../data/supabase_bi_view_repository.dart';
import '../data/supabase_kpi_repository.dart';
import '../domain/bi_analysis.dart';
import '../domain/bi_batch.dart';
import '../domain/bi_modules.dart';
import '../domain/bi_query.dart';
import '../domain/bi_report_snapshot.dart' show biPeriodMonths;
import '../domain/bi_result.dart';
import '../domain/bi_saved_view.dart';
import '../domain/bi_windowed_figure.dart';
import '../domain/kpi_classes.dart';
import '../domain/kpi_contract.dart';
import 'bi_bank_reader.dart';
import 'bi_cost_allocation_reader.dart';
import 'bi_customer_reader.dart';
import 'bi_fresh_read.dart';
import 'bi_item_reader.dart';
import 'bi_overview_reader.dart';
import 'bi_purchase_reader.dart';
import 'bi_sales_reader.dart';
import 'bi_session_reader.dart';
import 'bi_vendor_reader.dart';
import 'bi_view_actions.dart';
import 'bi_windowed_reader.dart';
import 'kpi_providers.dart';
import 'operation_context_providers.dart';

part 'bi_providers.g.dart';

/// The most groups one module asks the server for at once.
const biGroupBudget = 12;

/// A module's result and its series are not retried as a whole: the reads under them are ([kpiRetry], [retryTransient]),
/// and a retry here would ask each of those all over again.
Duration? biRetry(int retryCount, Object error) => null;

/// Module [moduleId], read under the reader's current rights.
BiModule _readable(Ref ref, String moduleId) {
  watchReaderRights(ref);
  return biModules.firstWhere((m) => m.id == moduleId);
}

/// The workspace date the relative periods resolve against.
DateTime _biToday(Ref ref) =>
    WorkspaceTime.dateOf(ref.read(clockProvider).now());

/// `[from, to)` of [p] on the workspace clock: local midnight of its
/// first day to local midnight after its last, whatever DST does.
({DateTime from, DateTime to}) biInterval(BiPeriod p) {
  DateTime begin(DateTime day) => WorkspaceTime.at(day.year, day.month, day.day);
  return (from: begin(p.firstDay), to: begin(p.shift(1).firstDay));
}

@Riverpod(retry: biRetry)
Future<BiResult> biModuleResult(
  Ref ref,
  String workspaceId,
  String moduleId,
  BiQueryContext context,
) async {
  final module = _readable(ref, moduleId);
  final unsupported = module.unsupported(context);
  if (unsupported.isNotEmpty) throw BiRefused(unsupported);
  final today = _biToday(ref);
  final period = context.current(today);
  final compared = context.compared(today);
  return switch (moduleId) {
    'capacity.seat_utilisation' => _capacity(
      ref,
      workspaceId,
      context,
      period,
      compared,
    ),
    'finance.invoiced' || 'finance.collected' => _finance(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    'purchases.ap_outstanding' ||
    'purchases.member_reimbursements_due' ||
    'purchases.pending_reviews' ||
    'cash.recorded_outflows' => biPurchaseResult(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    'purchases.operating_costs' ||
    'assets.acquisitions' ||
    'finance.recorded_contribution' ||
    'assets.book_depreciation' ||
    'finance.contribution_after_depreciation' ||
    'purchases.unbilled_commitments' ||
    'purchases.forecast_outflows' => biCostResult(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    'people.active_memberships_current' ||
    'sales.overdue_receivables' ||
    'operations.pending_actions_current' ||
    'sessions.places_booked_ahead' ||
    'sessions.passes_ending' ||
    'sales.open_receivables' ||
    'sales.counter_today' ||
    'sales.open_quotes' ||
    'purchases.open_payables' ||
    'sessions.appointments_ahead' ||
    'stock.below_minimum' => biOverviewResult(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    'customers.payment_behaviour' ||
    'customers.dunning_load' ||
    'customers.credit_and_writeoff' ||
    'customers.concentration' => biCustomerResult(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    'items.unit_prices' ||
    'items.product_margin' ||
    'items.vendor_margin' => biItemResult(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    'sales.revenue_by_kind' ||
    'sales.revenue_by_service' ||
    'sales.room_margin' => biSalesResult(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    'vendors.spend' ||
    'vendors.category_spend' ||
    'vendors.payment_punctuality' ||
    'vendors.billing_lag' ||
    'vendors.delivery' => biVendorResult(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    'cash.bank_inflows' ||
    'cash.bank_outflows' ||
    'cash.bank_unallocated' => biBankResult(
      ref,
      workspaceId,
      moduleId,
      period,
      compared,
    ),
    _ when heldKpiIds.contains(moduleId) => biSessionResult(ref, workspaceId, moduleId, context, period, compared),
    'finance.cost_allocation' => biCostAllocationResult(
      ref,
      workspaceId,
      period,
      compared,
    ),
    _ => throw KpiUnavailable('no reader for $moduleId'),
  };
}

/// How many periods the evolution looks back over, by grain: the
/// workspace's `bi.series_*` settings (#2578), the registry defaults while
/// [settings] load or on a server without the keys. Weeks have no setting:
/// [biSeriesWeeks] is theirs.
int biSeriesLength(BiGrain grain, SettingsSet? settings) {
  final (key, fallback) = switch (grain) {
    BiGrain.week => (null, biSeriesWeeks),
    BiGrain.month => ('bi.series_months', SettingDefaults.biSeriesMonths),
    BiGrain.quarter => ('bi.series_quarters', SettingDefaults.biSeriesQuarters),
    BiGrain.year => ('bi.series_years', SettingDefaults.biSeriesYears),
  };
  return key != null && settings != null && settings.definitions.containsKey(key)
      ? settings.read<int>(key)
      : fallback;
}

/// The module's own figure for each of the [count] periods ending at
/// [end], oldest first, in one read however many periods there are. A period
/// the data does not know (before the history, one the server could not
/// answer or did not reach in time) is a gap in the series, never a zero, and
/// never fails the others. [filter] narrows a figure of the classes, as its own
/// card is narrowed.
@Riverpod(retry: biRetry)
Future<BiSeries> biModuleSeries(
  Ref ref,
  String workspaceId,
  String moduleId,
  BiPeriod end,
  int count, [
  BiFigureFilter? filter,
]) async {
  final module = _readable(ref, moduleId);
  final now = ref.read(clockProvider).now();
  final figure = BiWindowedFigure.ofModule(moduleId);
  final held = heldKpiIds.contains(moduleId);
  final entries = await (figure == null && !held
      ? biReadSeries(
          ref,
          workspaceId,
          end,
          count,
          (key, p) => BiBatchRequest.capacity(key: key, from: biInterval(p).from, to: biInterval(p).to),
        )
      : (held
                ? ref.watch(biSessionsSeriesProvider(workspaceId, end, count, filter).future)
                : ref.watch(biWindowedSeriesProvider(workspaceId, figure!, end, count).future))
            // A read that failed as a whole is a gap in every period: the
            // page keeps the figure it already shows, with its details.
            .then(
              (answered) => answered,
              onError: (Object _) => [for (var i = 0; i < count; i++) BiBatchEntry.failed('$i')],
            ));
  // The newest answer's currency is the series': a month booked in another
  // one is a gap, not a converted amount.
  final currency = entries
      .map((e) => _financeOf(e)?.currency ?? '')
      .lastWhere((c) => c.isNotEmpty, orElse: () => '');
  BiSeriesPoint point(int i, BiBatchEntry e) {
    final p = end.shift(i - count + 1);
    final measure = switch (e.seatCapacity) {
      final seats? => _seatMeasure(seats),
      null => windowedMeasure(_financeOf(e) ?? e.figure, moduleId, currency: currency),
    };
    if (measure == null) return BiSeriesPoint(period: p);
    return BiSeriesPoint(
      period: p,
      value: measure.value(module.aggregation),
      partial:
          biInterval(p).to.isAfter(now) ||
          measure.quality.contains(KpiQuality.partial) ||
          measure.quality.contains(KpiQuality.stale),
    );
  }

  return BiSeries([for (final (i, e) in entries.indexed) point(i, e)]);
}

/// The whole answers of [figure]'s function for the [count] periods ending at
/// [end], oldest first: one read, shared by every module drawn from them.
@Riverpod(retry: biRetry)
Future<List<BiBatchEntry>> biWindowedSeries(
  Ref ref,
  String workspaceId,
  BiWindowedFigure figure,
  BiPeriod end,
  int count,
) {
  watchReaderRights(ref);
  return biReadSeries(
    ref,
    workspaceId,
    end,
    count,
    (key, p) =>
        BiBatchRequest.windowed(key: key, figure: figure, fromMonth: biMonths(p).from, toMonth: biMonths(p).to),
  );
}

/// One batch asking [request] for each of the [count] periods ending at
/// [end]. The newest is asked first, because the server answers in order until
/// its time is spent: what it does not reach is the oldest. Each is keyed by
/// its place in the series, and answered oldest first, as a series is drawn.
Future<List<BiBatchEntry>> biReadSeries(
  Ref ref,
  String workspaceId,
  BiPeriod end,
  int count,
  BiBatchRequest Function(String key, BiPeriod period) request,
) async {
  final batch = ref.watch(biBatchReaderProvider);
  final asked = [for (var i = 0; i < count; i++) request('${count - 1 - i}', end.shift(-i))];
  final entries = await retryTransient('bi_query_batch_v1', () => batch.read(workspaceId, asked));
  return entries.reversed.toList();
}

/// The finance summary [e] answers, asked alone or as the function's whole
/// answer.
FinanceSummaryKpi? _financeOf(BiBatchEntry e) => switch (e.figure) {
  final FinanceSummaryKpi k => k,
  _ => e.financeSummary,
};

/// The whole months of [p], `YYYY-MM` first and last (#1924).
({String from, String to}) biMonths(BiPeriod p) => biPeriodMonths(p);

/// One finance figure of [k] (see [biFinanceMeasure]).
@visibleForTesting
BiMeasure financeMeasure(
  FinanceSummaryKpi k,
  String moduleId, {
  bool currencyCompatible = true,
}) => biFinanceMeasure(k, moduleId, currencyCompatible: currencyCompatible);

Future<BiResult> _finance(
  Ref ref,
  String workspaceId,
  String moduleId,
  BiPeriod period,
  BiPeriod? compared,
) async {
  Future<FinanceSummaryKpi> watch(BiPeriod p) {
    final m = biMonths(p);
    final read = financeSummaryProvider(workspaceId, m.from, m.to);
    return biFreshRead(ref, read, read.future);
  }

  // Both watched before the first await (provider_watch_before_await).
  final now = watch(period);
  final then = compared == null ? null : watch(compared);
  final current = await now;
  final before = then == null ? null : await then;
  final currencies = {current.currency, ?before?.currency};
  final currencyCompatible =
      currencies.length == 1 && current.currency.isNotEmpty;
  return BiResult(
    period: period,
    comparedPeriod: compared,
    total: BiRow(
      key: BiRow.totalKey,
      label: null,
      current: financeMeasure(current, moduleId,
          currencyCompatible: currencyCompatible),
      compared: before == null ? null : financeMeasure(before, moduleId,
          currencyCompatible: currencyCompatible),
    ),
    computedAt: current.computedAt,
    // Two periods in two currencies do not compare: no currency, no
    // amount.
    currency: currencyCompatible ? current.currency : null,
  );
}

BiMeasure _seatMeasure(SeatCapacityKpi k) => biSeatMeasure(k);

/// The seat figure of [entry], or the failure the single read would have
/// thrown: a figure never turns into a zero.
BiMeasure _seatOf(BiBatchEntry entry) {
  final k = entry.seatCapacity;
  if (k == null) throw entry.toError();
  return _seatMeasure(k);
}

Future<BiResult> _capacity(
  Ref ref,
  String workspaceId,
  BiQueryContext context,
  BiPeriod period,
  BiPeriod? compared,
) async {
  final batch = ref.watch(biBatchReaderProvider);
  final levelsFuture = context.groupBy == 'level'
      ? ref.watch(levelsProvider.future)
      : null;
  final levels = levelsFuture == null ? null : await levelsFuture;
  if (levels != null && levels.length > biGroupBudget) {
    throw const BiRefused({}, groupBudgetExceeded: true);
  }
  final periods = [period, ?compared];
  final keys = <String?>[null, ...?levels?.map((l) => l.id)];
  // One read for the total, every group and the compared period: they come
  // from one snapshot, so the groups cannot contradict their total.
  final asked = [
    for (final (pi, p) in periods.indexed)
      for (final (ki, k) in keys.indexed)
        BiBatchRequest.capacity(
          key: '$pi:$ki',
          from: biInterval(p).from,
          to: biInterval(p).to,
          levelId: k,
        ),
  ];
  // asked here without a provider of its own, so its retries are here too
  final entries = await retryTransient('bi_query_batch_v1', () => batch.read(workspaceId, asked));
  final measures = [for (final e in entries) _seatOf(e)];
  BiMeasure at(int p, int k) => measures[p * keys.length + k];
  BiRow row(int k, String key, String? label) => BiRow(
    key: key,
    label: label,
    current: at(0, k),
    compared: compared == null ? null : at(1, k),
  );

  final total = row(0, BiRow.totalKey, null);
  final groups = <BiRow>[
    if (levels != null)
      for (final (i, l) in levels.indexed) row(i + 1, l.id, l.name),
  ];
  final remainder = groups.isEmpty
      ? null
      : remainderOf(total.current, groups.map((g) => g.current));
  final comparedRemainder = groups.isEmpty || total.compared == null
      ? null
      : remainderOf(total.compared!, groups.map((g) => g.compared!));
  return BiResult(
    period: period,
    comparedPeriod: compared,
    total: total,
    groups: [
      ...sortRows(groups, context.sort, KpiAggregation.ratioOfSums),
      if (remainder != null || comparedRemainder != null)
        BiRow(
          key: BiRow.remainderKey,
          label: null,
          current: remainder ?? const BiMeasure(numerator: 0, denominator: 0),
          compared: compared == null
              ? null
              : comparedRemainder ??
                    const BiMeasure(numerator: 0, denominator: 0),
        ),
    ],
    computedAt: (total.current.detail! as SeatCapacityKpi).computedAt,
  );
}

/// #1923 C — the saved views, through their definer RPCs.
@Riverpod(keepAlive: true)
BiViewRepository biViewRepository(Ref ref) =>
    SupabaseBiViewRepository(ref.watch(selectedWorkspaceClientProvider));

/// The reader's private views and the workspace's team views.
/// The saved views as the server shows them to this reader now: read again
/// when a right changes, so a figure withheld since is withheld here too.
@riverpod
Future<List<BiSavedView>> biViews(Ref ref, String workspaceId) {
  watchReaderRights(ref);
  return ref.watch(biViewRepositoryProvider).list(workspaceId);
}

@Riverpod(keepAlive: true)
BiViewActions biViewActions(Ref ref) => BiViewActions(ref);

/// The names of the levels by id, as far as the app has read them. A build watches them ([watched]) and so has them read;
/// outside of one they are taken as they are, and nothing is asked.
Map<String, String> biLevelNames(WidgetRef ref, {bool watched = false}) => {
  if (watched || ref.exists(levelsProvider))
    for (final level in [...?(watched ? ref.watch(levelsProvider) : ref.read(levelsProvider)).settled]) level.id: level.name,
};

/// #2582 — the levels, each followed by its offices, that a shared cost can
/// be spread over, as (kind, id, name); what has not loaded yet is absent.
List<(String, String, String)> allocationResourcesOf(WidgetRef ref) => [
  for (final level in [...?ref.watch(levelsProvider).value])
    for (final r in [
      (_allocationKindLevel, level.id, level.name),
      for (final office in [
        ...?ref.watch(floorPlanProvider(level.id)).value?.offices,
      ])
        (allocationKindOffice, office.id, office.name),
    ])
      r,
];

/// #4418 -- the kinds of resource a shared cost is spread over.
const _allocationKindLevel = 'level';
const allocationKindOffice = 'office';
