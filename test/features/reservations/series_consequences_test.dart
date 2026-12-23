// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5232 — a weekly repeat shows what it commits to BEFORE the Reserve
// button: the dates that book, month by month, the ones that would not, the
// allowance of every affected month and how it is counted; an unread
// preview says so instead of guessing; the mode switch names what it drops.
import 'package:deskilo/features/reservations/domain/booking_use.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet/booking_series_consequences.dart';
import 'package:deskilo/features/reservations/providers/booking_use_provider.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _first = DateTime(2026, 5, 13, 10);
final _end = DateTime(2026, 5, 13, 14);

/// Five Wednesdays, 13 May – 10 June: three in May, two in June.
final _wednesdays = [
  for (final d in [13, 20, 27, 34, 41]) DateTime(2026, 5, d, 10),
];

Future<SeriesResult> _fiveWednesdays(SeriesDraft draft) async => SeriesResult(
  seriesId: '',
  booked: _wednesdays.where((d) => d.day != 3).toList(),
  skipped: [_wednesdays[3]],
);

Future<List<SeriesDraft>> _pumpSheet(
  WidgetTester tester, {
  required Size size,
  SeriesPreviewOf? preview,
}) async {
  final asked = <SeriesDraft>[];
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: BookingSheet(
          seatName: 'S1',
          resourceContext: const ['Atelier du Marché', 'First floor'],
          timezone: 'Europe/Paris',
          start: _first,
          initialEnd: _end,
          cap: null,
          capped: false,
          walkUp: false,
          now: DateTime(2026, 5, 13, 9),
          granularity: BookingGranularity.hours,
          walkUpOption: (
            start: DateTime(2026, 5, 13, 9),
            end: DateTime(2026, 5, 13, 12),
            cap: null,
            capped: false,
          ),
          myMemberId: 'flo',
          previewSeries: (draft) {
            asked.add(draft);
            return (preview ?? _fiveWednesdays)(draft);
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return asked;
}

Future<void> _chooseWeekly(WidgetTester tester) async {
  final more = find.byKey(const ValueKey('booking-more-options'));
  await tester.ensureVisible(more);
  await tester.tap(more);
  await tester.pumpAndSettle();
  final repeat = find.byKey(const ValueKey('booking-repeat'));
  await tester.ensureVisible(repeat);
  await tester.tap(repeat);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Weekly').last);
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  for (final size in const [
    Size(360, 800),
    Size(390, 844),
    Size(1366, 768),
    Size(1636, 900),
  ]) {
    testWidgets('weekly repeat previews count, months and failing dates at '
        '${size.width.toInt()}', (tester) async {
      final asked = await _pumpSheet(tester, size: size);
      expect(find.byKey(const ValueKey('booking-series-consequences')),
          findsNothing, reason: 'no repeat, nothing to preview');
      await _chooseWeekly(tester);
      expect(asked.single.pattern, SeriesPattern.weekly);
      expect(asked.single.start, _first);
      expect(_text(tester, 'booking-series-count'), '4 dates will be booked');
      final may = _text(tester, 'booking-series-month-2026-05');
      expect(may, startsWith('May 2026: '));
      expect(may, contains('13'));
      expect(may, contains('27'));
      expect(_text(tester, 'booking-series-month-2026-06'),
          startsWith('June 2026: '));
      expect(find.byKey(const ValueKey('booking-series-failing')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('booking-series-basis')),
          findsOneWidget);
      // The preview sits above the confirm button, which stays reachable.
      final confirm = find.byKey(const ValueKey('booking-confirm'));
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(size.height));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('enlarged text keeps the preview readable at 360', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BookingSeriesConsequences(
              draft: (
                start: _first,
                end: _end,
                pattern: SeriesPattern.weekly,
                until: DateTime(2026, 6, 10),
              ),
              preview: _fiveWednesdays,
              dateOf: DateUtils.dateOnly,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('booking-series-count')), findsOneWidget);
    expect(find.byKey(const ValueKey('booking-series-month-2026-06')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unread preview says so and does not block', (tester) async {
    await _pumpSheet(
      tester,
      size: const Size(390, 844),
      preview: (_) => Future.error(StateError('offline')),
    );
    await _chooseWeekly(tester);
    expect(find.byKey(const ValueKey('booking-series-unavailable')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('booking-series-count')), findsNothing);
    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('booking-confirm')),
    );
    expect(confirm.onPressed, isNotNull);
  });

  testWidgets('a previewer that cannot be reached reads as unread', (
    tester,
  ) async {
    await _pumpSheet(
      tester,
      size: const Size(390, 844),
      preview: (_) => throw StateError('no backend'),
    );
    await _chooseWeekly(tester);
    expect(find.byKey(const ValueKey('booking-series-unavailable')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mode switch names the repeat it drops', (tester) async {
    await _pumpSheet(tester, size: const Size(390, 844));
    expect(find.byKey(const ValueKey('booking-mode-drops-repeat')),
        findsNothing);
    await _chooseWeekly(tester);
    expect(find.byKey(const ValueKey('booking-mode-drops-repeat')),
        findsOneWidget);
  });

  testWidgets('each affected month says what its dates use', (tester) async {
    BookingUseAsk? asked;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookingUseProvider.overrideWith((ref, ask) {
            asked = ask;
            return const [
              BookingUse(period: '2026-05', withinPlan: (used: 14, included: 20)),
              BookingUse(period: '2026-06', withinPlan: (used: 20, included: 20), carnet: (count: 1, left: 10)),
            ];
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: BookingSeriesConsequences(
              draft: (
                start: _first,
                end: _end,
                pattern: SeriesPattern.weekly,
                until: DateTime(2026, 6, 10),
              ),
              preview: _fiveWednesdays,
              dateOf: DateUtils.dateOnly,
              memberId: 'flo',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(asked?.windows.length, 4, reason: 'the dates that would book, and no other');
    expect(_text(tester, 'booking-series-use-2026-05'), 'May 2026 — Within the plan: 14 of 20 half-days used');
    expect(_text(tester, 'booking-series-use-2026-06'),
        'June 2026 — Within the plan: 20 of 20 half-days used · Uses 1 of 10 carnet half-days');
    expect(find.byKey(const ValueKey('booking-charge-context')), findsNothing);
  });
}
