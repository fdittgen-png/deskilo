// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One key indicator of the Overview: the module's own current-month figure in its own words, with the lines that belong
// to it. A figure nobody can know says so, a read that failed says that and offers the retry; neither is ever 0.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../domain/bi_analysis.dart';
import '../../domain/bi_modules.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_result.dart';
import '../../domain/bi_sales_from.dart';
import '../../domain/kpi_contract.dart';
import '../../providers/bi_providers.dart';
import 'bi_comparison_label.dart';
import 'bi_module_section.dart';

/// The compact tile of [module] in the business [workspaceId].
class OverviewIndicatorTile extends ConsumerWidget {
  const OverviewIndicatorTile({
    super.key,
    required this.workspaceId,
    required this.module,
  });

  final String workspaceId;
  final BiModule module;

  /// The list the figure is counted from, where the tile opens it itself; else the analysis of this one indicator, asked
  /// as the tile asked it (this month).
  String get _target => switch (module.drill) {
    BiDrill(fromTile: true, :final address) => address,
    _ => Uri(
      path: Routes.bi,
      queryParameters: const BiQueryContext().copyWith(cards: [module.id]).toQuery(),
    ).toString(),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final view = biModuleViews[module.id]!;
    final read = biModuleResultProvider(workspaceId, module.id, const BiQueryContext());
    final result = ref.watch(read);
    // A server without the figure, or one that refuses it, answers the same however often it is asked: no retry.
    // #4414 kept: a tile is too small for the pages' failure view; it says the failure as its figure, with a retry
    final error = result.hasError ? result.error : null;
    final failed = error != null && error is! KpiUnavailable && error is! KpiForbidden;
    final current = error != null ? null : result.value?.total.current;
    final face = current == null ? null : view.tile?.call(current, l10n, locale);
    final known = current != null && !current.quality.contains(KpiQuality.unavailable);
    final figure = switch (result) {
      _ when failed => l10n.overviewReadFailed,
      _ when face?.figure != null => face!.figure!,
      _ when known => view.value(current.value(module.aggregation), locale, result.value?.currency),
      _ when error != null || current != null => l10n.overviewUnavailable,
      _ => '…',
    };
    final trend = _trend(context, ref, result.value, view);
    KpiTile tile({VoidCallback? onRetry}) => KpiTile(
      key: ValueKey('overview-tile-${module.id}'),
      tapKey: ValueKey('overview-open-${module.id}'),
      figureKey: ValueKey('overview-value-${module.id}'),
      label: face?.label ?? view.title(l10n),
      figure: figure,
      lines: face?.lines ?? const [],
      note: face?.label == null ? l10n.overviewThisMonth : null,
      onRetry: onRetry,
      trend: trend?.direction,
      trendChange: trend?.words,
      trendPoints: trend?.points ?? const [],
      onTap: () => context.push(_target),
    );
    return failed ? tile(onRetry: () => ref.invalidate(read)) : tile();
  }
}

/// How this month compares with the one before, read from the module's own series (the analytics page's, so
/// one read serves both) and judged as its page judges it (biBasis): the arrow and the words, an estimate while the
/// month runs; none for a month without a figure or a previous month unfinished or missing (a gap is never a zero). The
/// finished periods draw the tile's line; a module that compares nothing has neither.
extension on OverviewIndicatorTile {
  ({KpiTrendDirection? direction, String? words, List<num?> points})? _trend(
      BuildContext context, WidgetRef ref, BiResult? result, BiModuleView view) {
    if (result == null || !module.comparisons.contains(BiComparison.previousPeriod)) return null;
    final grain = result.period.grain;
    final length = biSeriesLength(grain, ref.watch(activeSettingsProvider));
    final series = ref.watch(biModuleSeriesProvider(workspaceId, module.id, result.period, length)).value;
    if (series == null) return null;
    final points = [for (final p in series.points) if (p.complete) p.value else null];
    final interval = biInterval(result.period);
    final compared = biChangeVsPrevious(
      series,
      from: interval.from,
      to: interval.to,
      now: ref.read(clockProvider).now(),
      aggregation: module.aggregation,
      dateBasis: kpiDefinitionOf(module.id)!.dateBasis,
    );
    if (compared == null) return (direction: null, words: null, points: points);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final words = biChangeLabel(
      compared.change,
      l10n,
      locale,
      format: (v) => view.value(v, locale, result.currency),
    );
    final direction = switch (directionOf(compared.change)) {
      BiDirection.up => KpiTrendDirection.up,
      BiDirection.down => KpiTrendDirection.down,
      BiDirection.flat || BiDirection.unknown => KpiTrendDirection.flat,
    };
    final said = biComparisonLabel(words, l10n, provisional: compared.provisional);
    // while the month runs its pace is an estimate: it says which sales it is drawn from
    final from = compared.provisional ? biSalesFrom(module.id, result.total.current) : null;
    final drawn = switch (from) {
      BiSalesFrom.invoices => l10n.biPaceInvoicesOnly(said),
      BiSalesFrom.invoicesAndTill => l10n.biPaceWithTill(said),
      null => said,
    };
    return (direction: direction, words: drawn, points: points);
  }
}
