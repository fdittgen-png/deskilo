// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- the Overview's Today: for a business with places and a reader of
// everyone's reservations, the rest of the day's bookings with their person,
// time and status in words; nothing for a reader without the right or a
// business without places; a failed read says so with Try again, never an
// empty day.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_range_text.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

final _now = DateTime.utc(2026, 5, 13, 10);

Reservation _booking(String id, {required int from, required int to, ReservationStatus status = ReservationStatus.reserved}) =>
    Reservation(
      id: id,
      workspaceId: 'ws-1',
      memberId: 'member-2',
      startsAt: DateTime.utc(2026, 5, 13, from),
      endsAt: DateTime.utc(2026, 5, 13, to),
      status: status,
    );

Future<void> _overview(
  WidgetTester tester, {
  Set<WorkspacePermission>? rights,
  Set<WorkspaceFeature>? features,
  Future<List<Reservation>> Function()? bookings,
  DateTime? now,
  double width = 1440,
}) async {
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), clock: FixedClock(now ?? _now)),
        enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
        attentionProvider.overrideWith((ref) async => const []),
        levelsProvider.overrideWith((ref) async => const <Level>[]),
        memberNamesProvider.overrideWith((ref) async => {'member-2': 'Ana'}),
        reservationsForDayProvider.overrideWith(
          (ref, day) =>
              bookings?.call() ??
              Future.value([
                _booking('done', from: 7, to: 9, status: ReservationStatus.completed),
                _booking('next', from: 11, to: 12),
              ]),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  container.read(routerProvider).go('/workspace-overview');
  await tester.pumpAndSettle();
}

/// The line under the name of the booking [id].
String _line(WidgetTester tester, String id) {
  final row = tester.widget<ListTile>(find.byKey(ValueKey('overview-today-booking-$id')));
  return (row.subtitle! as Text).data!;
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  group('a booking over several days', () {
    setUp(() => WorkspaceTime.install('Europe/Paris'));
    tearDown(WorkspaceTime.reset);

    Reservation between(String id, DateTime start, DateTime end) =>
        _booking(id, from: 0, to: 1).copyWith(startsAt: start, endsAt: end);

    for (final width in const [360.0, 1440.0]) {
      testWidgets('shows both its dates with their years, and that it is running, at ${width.toInt()}', (tester) async {
        final start = DateTime.utc(2026, 12, 22, 11, 33);
        final end = DateTime.utc(2027, 1, 22, 11, 33);
        await _overview(tester,
            width: width, now: DateTime.utc(2026, 12, 26, 10), bookings: () async => [between('long', start, end)]);
        final line = _line(tester, 'long');
        final context = tester.element(find.byKey(const ValueKey('overview-today-bookings')));
        // The words of the detail sheet for the same booking.
        expect(line, contains(bookingRangeText(context, businessClockFormatOf(context), en, start, end)));
        for (final part in ['22', 'Dec', '2026', 'Jan', '2027', '12:33', en.overviewTodayOngoing]) {
          expect(line, contains(part));
        }
        final text = find.descendant(
            of: find.byKey(const ValueKey('overview-today-booking-long')), matching: find.text(line));
        expect(tester.renderObject<RenderParagraph>(find.descendant(of: text, matching: find.byType(RichText))).didExceedMaxLines,
            isFalse);
        expect(find.bySemanticsLabel(RegExp('2027')), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('over midnight and over the change of the clocks the dates are those of the business', (tester) async {
      await _overview(tester, now: DateTime.utc(2026, 10, 24, 18), bookings: () async => [
        // 22:00 on the 24th in summer time to 09:00 on the 25th in winter time.
        between('clocks', DateTime.utc(2026, 10, 24, 20), DateTime.utc(2026, 10, 25, 8)),
        // 21:00 to 23:30 in Paris: one day there.
        between('evening', DateTime.utc(2026, 10, 24, 19), DateTime.utc(2026, 10, 24, 21, 30)),
      ]);
      final clocks = _line(tester, 'clocks');
      for (final part in ['24', '25', '22:00', '09:00']) {
        expect(clocks, contains(part));
      }
      final evening = _line(tester, 'evening');
      expect(evening, contains('21:00 – 23:30'));
      expect(evening, isNot(contains('2026')));
      expect(evening, isNot(contains(en.overviewTodayOngoing)), reason: 'it has not begun');
    });
  });

  testWidgets('a reader of everyone\'s reservations sees the rest of today, each with its person, time and status', (
    tester,
  ) async {
    await _overview(tester);
    final card = find.byKey(const ValueKey('overview-today-bookings'));
    await tester.ensureVisible(card);
    expect(find.byKey(const ValueKey('overview-today')), findsOneWidget);
    final next = find.byKey(const ValueKey('overview-today-booking-next'));
    expect(next, findsOneWidget);
    expect(find.descendant(of: next, matching: find.text('Ana')), findsOneWidget);
    expect(
      find.descendant(of: next, matching: find.textContaining(en.myReservationsStatusReserved)),
      findsOneWidget,
    );
    // A booking already over is not "the rest of today".
    expect(find.byKey(const ValueKey('overview-today-booking-done')), findsNothing);
  });

  testWidgets('Places in use now stands beside the bookings, and says when the plan has none', (tester) async {
    await _overview(tester);
    final places = find.byKey(const ValueKey('overview-today-places'));
    await tester.ensureVisible(places);
    expect(places, findsOneWidget);
    // The test business's plan here has no levels: nothing to count, said in words.
    expect(find.byKey(const ValueKey('overview-today-places-none')), findsOneWidget);
    expect(find.byKey(const ValueKey('overview-today-places-plan')), findsOneWidget);
  });

  testWidgets('without the right to everyone\'s reservations there is no Today', (tester) async {
    await _overview(
      tester,
      rights: WorkspacePermission.values.toSet()..remove(WorkspacePermission.manageReservations),
    );
    expect(find.byKey(const ValueKey('overview-today')), findsNothing);
    expect(find.byKey(const ValueKey('overview-today-bookings')), findsNothing);
  });

  testWidgets('a business without places shows no Today', (tester) async {
    await _overview(
      tester,
      features: WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.placeBooking),
    );
    expect(find.byKey(const ValueKey('overview-today')), findsNothing);
  });

  testWidgets('a failed read of the day says so with Try again, never an empty day', (tester) async {
    await _overview(tester, bookings: () => Future.error(StateError('the day could not be read')));
    final card = find.byKey(const ValueKey('overview-today-bookings'));
    await tester.ensureVisible(card);
    expect(find.descendant(of: card, matching: find.text(en.commonRetry)), findsOneWidget);
    expect(find.byKey(const ValueKey('overview-today-bookings-none')), findsNothing);
  });
}
