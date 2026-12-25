// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A week as a period of the analysis: it begins on Monday on the clock of the business, is named by its ISO year and
// number, and is never taken for a month by anything that asks in whole months.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/workspace/domain/bi_analysis.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_definition.dart';
import 'package:deskilo/features/workspace/domain/bi_report_snapshot.dart';
import 'package:deskilo/features/workspace/domain/bi_saved_view.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:flutter_test/flutter_test.dart';

BiPeriod week(int year, int number) => BiPeriod(BiGrain.week, year, number);

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  group('which week a day is in', () {
    BiPeriod of(int y, int m, int d) => BiPeriod.containing(BiGrain.week, DateTime(y, m, d));

    test('Monday begins it and Sunday still belongs to it', () {
      expect(of(2026, 6, 29), week(2026, 27));
      expect(of(2026, 7, 5), week(2026, 27));
      expect(of(2026, 7, 6), week(2026, 28));
    });

    test("across a year's end the ISO year decides, not the calendar year", () {
      expect(of(2025, 12, 29), week(2026, 1));
      expect(of(2026, 12, 31), week(2026, 53));
      expect(of(2027, 1, 3), week(2026, 53));
      expect(of(2027, 1, 4), week(2027, 1));
    });
  });

  group('the address', () {
    test('a week is written with its ISO year and two digits, and read back', () {
      expect(week(2026, 7).wire, '2026-W07');
      expect(BiPeriod.parse(BiGrain.week, '2026-W27'), week(2026, 27));
    });

    test('week 53 exists only in the years that have it', () {
      expect(BiPeriod.parse(BiGrain.week, '2026-W53'), week(2026, 53));
      expect(BiPeriod.parse(BiGrain.week, '2027-W53'), isNull);
      for (final no in ['2026-W00', '2026-W54', '2026-W7', '2026-07', '2026']) {
        expect(BiPeriod.parse(BiGrain.week, no), isNull, reason: no);
      }
      expect(
        () => BiQueryContext.parse(const {'grain': 'week', 'at': '2027-W53'}),
        throwsA(isA<BiContextRefused>().having((r) => r.issues, 'issues', {BiContextIssue.malformedPeriod})),
      );
    });

    test('a question about a week goes out and comes back the same', () {
      const asked = {'grain': 'week', 'at': '2026-W27', 'cmp': 'year'};
      expect(BiQueryContext.parse(asked).toQuery(), asked);
    });
  });

  group('counting in weeks', () {
    test('a step is seven days, over a year with 53 weeks too', () {
      expect(week(2026, 52).shift(1), week(2026, 53));
      expect(week(2026, 52).shift(2), week(2027, 1));
      expect(week(2027, 1).shift(-1), week(2026, 53));
      expect(week(2026, 52).distanceTo(week(2027, 2)), 3);
      expect(week(2027, 2).distanceTo(week(2026, 52)), -3);
    });

    test('one year earlier is the same week; week 53 has none there', () {
      expect(week(2026, 27).yearEarlier, week(2025, 27));
      expect(week(2026, 53).yearEarlier, isNull);
      BiPeriod? against(String at) =>
          BiQueryContext.parse({'grain': 'week', 'at': at, 'cmp': 'year'}).compared(DateTime(2026, 7));
      expect(against('2026-W27'), week(2025, 27));
      expect(against('2026-W53'), isNull);
      final series = BiSeries([for (var i = 60; i >= 0; i--) BiSeriesPoint(period: week(2026, 53).shift(-i), value: i)]);
      expect(series.yearAgo, isNull);
      expect(series.previous!.period, week(2026, 52));
    });

    test('months, quarters and years keep their year earlier', () {
      expect(const BiPeriod(BiGrain.month, 2026, 2).yearEarlier, const BiPeriod(BiGrain.month, 2025, 2));
      expect(const BiPeriod(BiGrain.quarter, 2026, 4).yearEarlier, const BiPeriod(BiGrain.quarter, 2025, 4));
      expect(const BiPeriod(BiGrain.year, 2026, 1).yearEarlier, const BiPeriod(BiGrain.year, 2025, 1));
    });

    test('the evolution looks back over the weeks named in one place', () {
      expect(biSeriesLength(BiGrain.week, null), biSeriesWeeks);
      expect(biSeriesWeeks, 12);
    });
  });

  group('the exact interval', () {
    test('a week over the end of a month runs from Monday to Monday', () {
      final w = biInterval(week(2026, 27));
      expect(w.from.toUtc(), DateTime.utc(2026, 6, 28, 22));
      expect(w.to.toUtc(), DateTime.utc(2026, 7, 5, 22));
    });

    test('the week the clocks go forward has 167 hours, the week they go back 169', () {
      final spring = biInterval(week(2026, 13)), autumn = biInterval(week(2026, 43));
      expect(spring.from.toUtc(), DateTime.utc(2026, 3, 22, 23));
      expect(spring.to.toUtc(), DateTime.utc(2026, 3, 29, 22));
      expect(spring.to.difference(spring.from).inHours, 167);
      expect(autumn.to.difference(autumn.from).inHours, 169);
    });

    test('one week ends where the next begins', () {
      for (var i = 0; i < 60; i++) {
        final w = week(2026, 1).shift(i);
        expect(biInterval(w).to, biInterval(w.shift(1)).from, reason: w.wire);
      }
    });
  });

  group('nobody who needs whole months is handed a week', () {
    test('the months of a week are refused, not guessed', () {
      expect(() => week(2026, 27).startMonth, throwsUnsupportedError);
      expect(() => biPeriodMonths(week(2026, 27)), throwsUnsupportedError);
    });

    test('a module says a week is not offered unless it names it', () {
      const asked = BiQueryContext(grain: BiGrain.week);
      final seats = biModules.firstWhere((m) => m.id == 'capacity.seat_utilisation');
      expect(seats.unsupported(asked), {BiUnsupported.grain});
      for (final m in biModules.where((m) => m.grains.contains(BiGrain.week))) {
        expect(m.drill?.carriesPeriod ?? false, isFalse, reason: '${m.id} would open its source on months');
      }
    });

    test('an export of a week is refused by name', () {
      final report = BiReportDefinition(
        period: const BiReportPeriod.relative(BiGrain.month, 0),
        pages: [
          BiReportPage(
            id: 'p1',
            title: 'Page',
            visuals: [BiReportVisual.kpi(id: 'v1', metricId: 'finance.invoiced', layout: const BiVisualLayout(order: 0))],
          ),
        ],
      );
      expect(
        () => biSnapshotPlan(report, period: week(2026, 27), seriesLength: 12, window: biInterval, limit: 100),
        throwsA(isA<BiExportRefused>().having((r) => r.failure, 'failure', BiExportFailure.week)),
      );
    });

    test('a view keeps a week, a report does not', () {
      final kept = BiViewDefinition.fromJson(
        BiViewDefinition.of(const BiQueryContext(grain: BiGrain.week)).toJson(),
      );
      expect(BiQueryContext.parse(kept!.query).grain, BiGrain.week);
      expect(BiReportPeriod.fromJson(const {'mode': 'relative', 'grain': 'week', 'offset': 0}), isNull);
      expect(BiReportPeriod.fromJson(const {'mode': 'fixed', 'grain': 'week', 'at': '2026-W27'}), isNull);
    });
  });
}
