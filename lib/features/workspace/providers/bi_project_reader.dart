// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures over the projects as the analysis page draws them: the figure of all of them, and a row for each project. The
// hours of the people and the sales and costs stay in the answer, where the page's own lines find them.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/bi_query.dart';
import '../domain/bi_result.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_projects.dart';
import 'bi_fresh_read.dart';
import 'bi_providers.dart';
import 'project_kpi_providers.dart';

/// The key of the row of the project [id].
String projectRowKey(String id) => 'project-$id';

/// The id of the project the row [key] stands for; null for the whole and for a row of another kind.
String? projectOfRow(String key) {
  final start = projectRowKey('');
  return key.startsWith(start) ? key.substring(start.length) : null;
}

/// All hours of [k], as a number of minutes.
BiMeasure projectHoursMeasure(ProjectHoursKpi k) => BiMeasure(
  numerator: k.minutes,
  quality: {
    ...k.quality,
    if (k.minutes == 0 && !k.quality.contains(KpiQuality.unavailable)) KpiQuality.knownZero,
  },
  reasons: k.reasons,
  detail: k,
);

/// The margin of all projects of [k]; unknown where the server names none, and beside an amount in another currency
/// ([currencyCompatible] is false).
BiMeasure projectMarginMeasure(ProjectMarginKpi k, {bool currencyCompatible = true}) {
  final margin = k.marginMinor;
  final quality = {...k.quality, if (margin == null || !currencyCompatible) KpiQuality.unavailable};
  return BiMeasure(
    numerator: margin ?? 0,
    quality: {...quality, if (margin == 0 && !quality.contains(KpiQuality.unavailable)) KpiQuality.knownZero},
    reasons: [...k.reasons, if (!currencyCompatible) 'currency_mix'],
    detail: k,
  );
}

/// The hours of the projects over [period], against [compared].
Future<BiResult> biProjectHoursResult(Ref ref, String workspaceId, BiPeriod period, BiPeriod? compared) async {
  Future<ProjectHoursKpi> watch(BiPeriod p) {
    final m = biMonths(p);
    final read = projectHoursFigureProvider(workspaceId, m.from, m.to);
    return biFreshRead(ref, read, read.future);
  }

  // both watched before the first await (provider_watch_before_await)
  final now = watch(period);
  final then = compared == null ? null : watch(compared);
  final current = await now;
  final before = then == null ? null : await then;
  return BiResult(
    period: period,
    comparedPeriod: compared,
    total: BiRow(
      key: BiRow.totalKey,
      label: null,
      current: projectHoursMeasure(current),
      compared: before == null ? null : projectHoursMeasure(before),
    ),
    groups: [
      for (final p in current.projects)
        BiRow(key: projectRowKey(p.projectId), label: p.title, current: BiMeasure(numerator: p.minutes)),
    ],
    computedAt: current.computedAt,
  );
}

/// The margin of the projects over [period], against [compared]. Two periods in two currencies do not compare: then there
/// is no currency and no amount.
Future<BiResult> biProjectMarginResult(Ref ref, String workspaceId, BiPeriod period, BiPeriod? compared) async {
  Future<ProjectMarginKpi> watch(BiPeriod p) {
    final m = biMonths(p);
    final read = projectMarginFigureProvider(workspaceId, m.from, m.to);
    return biFreshRead(ref, read, read.future);
  }

  // both watched before the first await (provider_watch_before_await)
  final now = watch(period);
  final then = compared == null ? null : watch(compared);
  final current = await now;
  final before = then == null ? null : await then;
  final compatible = current.currency.isNotEmpty && (before == null || before.currency == current.currency);
  return BiResult(
    period: period,
    comparedPeriod: compared,
    total: BiRow(
      key: BiRow.totalKey,
      label: null,
      current: projectMarginMeasure(current, currencyCompatible: compatible),
      compared: before == null ? null : projectMarginMeasure(before, currencyCompatible: compatible),
    ),
    groups: [
      for (final p in current.projects)
        BiRow(
          key: projectRowKey(p.projectId),
          label: p.title,
          current: BiMeasure(
            numerator: p.marginMinor ?? 0,
            quality: {if (p.marginMinor == null) KpiQuality.unavailable},
          ),
        ),
    ],
    computedAt: current.computedAt,
    currency: compatible ? current.currency : null,
  );
}
