// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an export asks for the figures of the classes: the exact interval of the period, narrowed to one filter, once for
// all five; and what it leaves out instead of answering with the whole business.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_definition.dart';
import 'package:deskilo/features/workspace/domain/bi_report_snapshot.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:flutter_test/flutter_test.dart';

const _ana = BiReportFilter('practitioner', 'eq', 'ana');

/// A card of each of [ids], the report narrowed to [filters].
BiReportDefinition _report(List<String> ids, [List<BiReportFilter> filters = const []]) => BiReportDefinition(
  period: const BiReportPeriod.relative(BiGrain.month, 0),
  filters: filters,
  pages: [
    BiReportPage(
      id: 'p1',
      title: 'Classes',
      visuals: [
        for (final (i, id) in ids.indexed)
          BiReportVisual.kpi(id: 'v$i', metricId: id, layout: BiVisualLayout(order: i)),
      ],
    ),
  ],
);

/// The plan of [report] for the week [number] of 2026.
BiSnapshotPlan _plan(BiReportDefinition report, [int number = 27]) => biSnapshotPlan(
  report,
  period: BiPeriod(BiGrain.week, 2026, number),
  seriesLength: 12,
  window: biInterval,
  limit: 60,
);

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  test("one teacher's week over a month's end is one question, from Monday to Monday, with the filter", () {
    final plan = _plan(_report(heldKpiIds, const [_ana]));
    expect(plan.items, hasLength(5));
    final asked = plan.requests.single.toJson();
    expect(asked['function'], 'kpi_sessions');
    expect(asked['from'], '2026-06-28T22:00:00.000Z');
    expect(asked['to'], '2026-07-05T22:00:00.000Z');
    expect((asked['filter_by'], asked['filter_value']), ('practitioner', 'ana'));
  });

  test('the week the clocks go forward is asked with its 167 hours', () {
    final asked = _plan(_report([fillRateKpiId]), 13).requests.single;
    expect(asked.to!.difference(asked.from!).inHours, 167);
  });

  test('a report is asked under a figure it holds: the server refuses any other for a saved one', () {
    expect(_plan(_report([noShowsKpiId, waitingLengthKpiId])).requests.single.metricId, noShowsKpiId);
  });

  test('what the export cannot ask is left out by name, and nothing wider is asked', () {
    final week = _plan(_report([fillRateKpiId, 'finance.invoiced']));
    expect(week.leftOut.single.visual.metricId, 'finance.invoiced');
    expect(week.requests, hasLength(1));
    for (final filters in const [
      [_ana, BiReportFilter('service', 'eq', 'yoga')],
      [BiReportFilter('practitioner', 'neq', 'ana')],
      [BiReportFilter('level', 'eq', 'l1')],
    ]) {
      expect(
        () => _plan(_report([fillRateKpiId], filters)),
        throwsA(isA<BiExportRefused>().having((r) => r.failure, 'failure', BiExportFailure.empty)),
      );
    }
  });
}
