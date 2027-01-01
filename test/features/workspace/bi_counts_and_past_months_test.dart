// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two things a chart of the business analytics never says. The axis of things that are counted has whole numbers on all of
// its lines, at a phone and at a desk width and on paper, and every estimate of a count is a whole number too; the axis of
// an amount keeps its cents. And a month that is over is never read out as running: a month whose records do not cover all
// of it is said to be incomplete, in every language, and only the month the business is in runs, by the business's own
// clock: at 23:30 on 31 May in Paris May still runs, half an hour later it does not.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/workspace/domain/bi_analysis.dart';
import 'package:deskilo/features/workspace/domain/bi_axis.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_result.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_dashboard.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_dashboard_content.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/providers/bi_evolution.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/pump_app.dart';

const _june = BiPeriod(BiGrain.month, 2026, 6);

BiModule _module(String id) => biModules.firstWhere((m) => m.id == id);

/// What the dashboard of module [id] says of [series] in [language], on 10 June 2026; [value] writes its numbers instead of the
/// module's own way.
BiDashboardContent _content(String id, BiSeries series, {String language = 'en', String Function(num? v)? value}) {
  final own = biModuleViews[id]!;
  return biDashboardContent(
    module: _module(id),
    view: BiModuleView(
      title: own.title,
      value: value == null ? own.value : (v, _, _) => value(v),
      basis: (m, l10n, locale) => '',
      note: (m, l10n, locale) => null,
      counted: (m, l10n, locale) => const [],
      details: own.details,
    ),
    result: BiResult(
      period: series.current.period,
      total: BiRow(key: BiRow.totalKey, label: null, current: BiMeasure(numerator: series.current.value ?? 0, denominator: 1)),
      computedAt: DateTime.utc(2026, 6, 10),
      currency: 'EUR',
    ),
    series: series,
    extras: const BiDashboardExtras(),
    l10n: lookupAppLocalizations(Locale(language)),
    locale: language,
    from: DateTime.utc(2026, 6),
    to: DateTime.utc(2026, 7),
    now: DateTime.utc(2026, 6, 10),
  );
}

/// The seats of a month a quarter of which were reserved; [reasons] say what the figure does not cover.
SeatCapacityKpi _seats({Set<KpiQuality> quality = const {}, List<String> reasons = const []}) => SeatCapacityKpi(
  from: DateTime.utc(2026),
  to: DateTime.utc(2026, 2),
  physicalSeatHours: 200,
  offeredSeatHours: 100,
  reservedSeatHours: 25,
  reservedOutsideOfferedSeatHours: 0,
  overlappingSeatHours: 0,
  seats: 4,
  roomsWithoutSeats: 0,
  offeredRoomHours: 0,
  reservedRoomHours: 0,
  quality: quality,
  reasons: reasons,
  computedAt: DateTime.utc(2026, 6, 10),
);

/// March recorded as a whole, April and May with reservations no seat explains, and June.
final _entries = [
  BiBatchEntry.seat('march', _seats()),
  for (final month in ['april', 'may'])
    BiBatchEntry.seat(month, _seats(quality: const {KpiQuality.partial}, reasons: const ['unattributed_reservations'])),
  BiBatchEntry.seat('june', _seats()),
];

/// How each language reads out a month that runs and one that is over and not covered.
const _words = {
  'en': (running: 'running', incomplete: 'incomplete'),
  'fr': (running: 'en cours', incomplete: 'incomplet'),
  'de': (running: 'laufend', incomplete: 'unvollständig'),
  'es': (running: 'en curso', incomplete: 'incompleto'),
  'it': (running: 'in corso', incomplete: 'incompleto'),
};

void main() {
  setUpAll(initializeDateFormatting);
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  for (final width in [390.0, 1280.0]) {
    testWidgets('the axis of a chart of a count says whole numbers at ${width.toInt()} px', (tester) async {
      final painted = <num?>[];
      final series = BiSeries([
        for (final (i, bookings) in [41, 68, 52].indexed) BiSeriesPoint(period: _june.shift(i - 2), value: bookings),
      ]);
      final content = _content(noShowsKpiId, series, value: (v) {
        painted.add(v);
        return '$v';
      });
      await pumpApp(tester, Scaffold(body: SingleChildScrollView(child: BiDashboardView(content: content))), size: Size(width, 1200));
      await tester.pumpAndSettle();
      expect(painted, containsAll([41, 68, 52]));
      expect(painted.whereType<num>().where((v) => v != v.roundToDouble()), isEmpty, reason: 'the chart asked for a part of a booking');
      expect(painted.whereType<num>().reduce((a, b) => a > b ? a : b), greaterThan(68), reason: 'the highest point is below the top line');
      expect(tester.takeException(), isNull);
    });
  }

  test('the lines of an axis of a count are whole and easy to read, and no point lies above the last', () {
    BiAxis axis(List<num?> values, {bool whole = true, double headroom = 0.08}) => BiAxis.of(
      BiSeries([for (final (i, v) in values.indexed) BiSeriesPoint(period: _june.shift(i), value: v)]),
      null,
      whole: whole,
      headroom: headroom,
    )!;
    expect(axis([68]).ticks, [0, 40, 80]);
    expect(axis([1, null, 0]).ticks, [0, 1, 2]);
    expect(axis([0]).ticks, [0, 1, 2]);
    expect(axis([7]).ticks, [0, 4, 8]);
    expect(axis([68], headroom: 0).ticks, [0, 40, 80]);
    for (var most = 0; most < 3000; most += 7) {
      final ticks = axis([most]).ticks;
      expect(ticks.every((t) => t == t.roundToDouble()), isTrue, reason: '$most: $ticks');
      expect(ticks.last, greaterThanOrEqualTo(most));
    }
    expect(axis([1000], whole: false).ticks, [0, 540, 1080], reason: 'an amount keeps its own scale');
    expect(BiAxis.of(const BiSeries([BiSeriesPoint(period: _june)]), null, whole: true), isNull);
  });

  test('a count that is estimated is written as a whole number', () {
    final series = BiSeries([
      for (final (i, v) in [41, 68, 52, 47, 60].indexed) BiSeriesPoint(period: _june.shift(i - 5), value: v),
      const BiSeriesPoint(period: _june, value: 10, standing: BiStanding.running),
    ]);
    final content = _content(noShowsKpiId, series);
    expect(content.projectionNext, isNotNull);
    expect(content.runRate, isNotNull);
    for (final text in [content.projectionNext!, content.runRate!]) {
      expect(text, isNot(matches(RegExp(r'\d[.,]\d'))), reason: text);
    }
  });

  for (final MapEntry(key: language, value: words) in _words.entries) {
    for (final width in [390.0, 1280.0]) {
      testWidgets('$language, ${width.toInt()} px: only the month the business is in is read out as running', (tester) async {
        final semantics = tester.ensureSemantics();
        final series = biSeriesOf(_entries, _module('capacity.seat_utilisation'), _june, DateTime.utc(2026, 6, 10));
        await pumpApp(
          tester,
          Scaffold(body: SingleChildScrollView(child: BiDashboardView(content: _content('capacity.seat_utilisation', series, language: language)))),
          size: Size(width, 1200),
          locale: Locale(language),
        );
        await tester.pumpAndSettle();
        final months = tester
            .getSemantics(find.byKey(const ValueKey('bi-evolution')).first)
            .label
            .split('; ');
        expect(months, hasLength(4));
        expect(months[0], allOf(isNot(contains(words.running)), isNot(contains(words.incomplete))));
        expect(months.sublist(1, 3), everyElement(allOf(endsWith(' · ${words.incomplete}'), isNot(contains(words.running)))));
        expect(months[3], endsWith(' · ${words.running}'));
        final previous = tester.widget<Text>(find.byKey(const ValueKey('bi-compare-previous'))).data!;
        expect(previous, endsWith(' · ${words.incomplete}'));
        semantics.dispose();
      });
    }
  }

  test('the month ends at the midnight of the business', () {
    BiStanding may(DateTime now) =>
        biSeriesOf([BiBatchEntry.seat('may', _seats())], _module('capacity.seat_utilisation'), _june.shift(-1), now).current.standing;
    expect(may(DateTime.utc(2026, 5, 31, 21, 30)), BiStanding.running, reason: '23:30 in Paris');
    expect(may(DateTime.utc(2026, 5, 31, 22, 30)), BiStanding.whole, reason: '00:30 on 1 June in Paris');
  });

  test('a month that is over and not covered is compared with nothing, and is not said to be provisional', () {
    final series = biSeriesOf(_entries.sublist(0, 2), _module('capacity.seat_utilisation'), _june.shift(-2), DateTime.utc(2026, 6, 10));
    expect(series.current.standing, BiStanding.incomplete);
    final content = _content('capacity.seat_utilisation', series);
    expect(content.provisionalNote, isNull, reason: 'its note says that the period is not over');
    expect(content.narrative, isNull);
  });
}
