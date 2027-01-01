// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2578 — the capacity figure drills into the bookings that make it: the
// months it was read over, day by day, the place and the member named.
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/screens/period_reservations_screen.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

Reservation _booking(
  String id,
  DateTime start, {
  String? seatId = 'seat-a1',
  String? levelId,
}) => Reservation(
  id: id,
  workspaceId: 'ws-1',
  seatId: seatId,
  levelId: levelId,
  memberId: 'member-1',
  startsAt: start,
  endsAt: start.add(const Duration(hours: 4)),
  status: ReservationStatus.completed,
);

void main() {
  // the table measures its values: in the app's font, as on a screen
  setUpAll(loadRealFonts);

  test('the capacity figure opens its own months', () {
    final drill = biModules
        .firstWhere((m) => m.id == 'capacity.seat_utilisation')
        .drill!;
    expect(
      drill.target(const BiPeriod(BiGrain.quarter, 2026, 1)),
      '/reservations/period?from=2026-01&to=2026-03',
    );
  });

  testWidgets('the bookings of the months, in the order they start, the place and '
      'the member named', (tester) async {
    await pumpApp(
      tester,
      const PeriodReservationsScreen(fromMonth: '2026-03', toMonth: '2026-03'),
      overrides: [
        periodReservationsProvider('2026-03', '2026-03').overrideWith(
          (ref) async => [
            _booking('r-1', DateTime(2026, 3, 2, 9)),
            _booking('r-2', DateTime(2026, 3, 2, 14)),
            _booking('r-3', DateTime(2026, 3, 9, 9)),
          ],
        ),
        memberNamesProvider.overrideWith((ref) async => {'member-1': 'Ada'}),
        periodPlaceSeatsProvider.overrideWith((ref) async => const {}),
        bookingTargetNamesProvider.overrideWith(
          (ref) async => {'seat-a1': 'A1'},
        ),
      ],
    );
    await tester.pumpAndSettle();
    for (final id in ['r-1', 'r-2', 'r-3']) {
      expect(find.byKey(ValueKey('period-reservation-$id')), findsOneWidget);
    }
    expect(find.textContaining('Ada'), findsNWidgets(3));
    expect(find.text('A1'), findsNWidgets(3));
  });

  test('a figure narrowed to one level opens that level only', () {
    final drill = biModules
        .firstWhere((m) => m.id == 'capacity.seat_utilisation')
        .drill!;
    expect(
      drill.target(
        const BiPeriod(BiGrain.month, 2026, 3),
        levelId: 'level-a',
      ),
      '/reservations/period?from=2026-03&to=2026-03&level=level-a',
    );
    final finance = biModules
        .firstWhere((m) => m.id == 'finance.invoiced')
        .drill!;
    expect(
      finance.target(
        const BiPeriod(BiGrain.month, 2026, 3),
        levelId: 'level-a',
      ),
      isNot(contains('level')),
      reason: 'a source that cannot narrow to a level is not told one',
    );
  });

  testWidgets('narrowed to a level: its own bookings and those of its '
      'places, the level named; a place off the plan is left out', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const PeriodReservationsScreen(
        fromMonth: '2026-03',
        toMonth: '2026-03',
        levelId: 'level-a',
      ),
      overrides: [
        periodReservationsProvider('2026-03', '2026-03').overrideWith(
          (ref) async => [
            _booking('on-a', DateTime(2026, 3, 2, 9)),
            _booking('on-b', DateTime(2026, 3, 2, 14), seatId: 'seat-b1'),
            _booking(
              'whole-a',
              DateTime(2026, 3, 3, 9),
              seatId: null,
              levelId: 'level-a',
            ),
            _booking('gone', DateTime(2026, 3, 4, 9), seatId: 'seat-gone'),
          ],
        ),
        bookingTargetLevelsProvider.overrideWith(
          (ref) async => {'seat-a1': 'level-a', 'seat-b1': 'level-b'},
        ),
        bookingLevelNameProvider('level-a').overrideWith(
          (ref) async => 'Ground',
        ),
        memberNamesProvider.overrideWith((ref) async => {'member-1': 'Ada'}),
        periodPlaceSeatsProvider.overrideWith((ref) async => const {}),
        bookingTargetNamesProvider.overrideWith(
          (ref) async => {'seat-a1': 'A1'},
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('period-reservation-on-a')), findsOne);
    expect(find.byKey(const ValueKey('period-reservation-whole-a')), findsOne);
    expect(find.byKey(const ValueKey('period-reservation-on-b')), findsNothing);
    expect(find.byKey(const ValueKey('period-reservation-gone')), findsNothing);
    expect(find.text('On Ground only'), findsOneWidget);
  });

  testWidgets('a level this space does not hold lists nothing and says so, '
      'never the whole space', (tester) async {
    await pumpApp(
      tester,
      const PeriodReservationsScreen(
        fromMonth: '2026-03',
        toMonth: '2026-03',
        levelId: 'level-elsewhere',
      ),
      overrides: [
        periodReservationsProvider('2026-03', '2026-03').overrideWith(
          (ref) async => [_booking('on-a', DateTime(2026, 3, 2, 9))],
        ),
        bookingTargetLevelsProvider.overrideWith(
          (ref) async => {'seat-a1': 'level-a'},
        ),
        bookingLevelNameProvider('level-elsewhere').overrideWith(
          (ref) async => null,
        ),
        memberNamesProvider.overrideWith((ref) async => const {}),
        periodPlaceSeatsProvider.overrideWith((ref) async => const {}),
        bookingTargetNamesProvider.overrideWith((ref) async => const {}),
      ],
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('period-reservations-unknown-level')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('period-reservation-on-a')), findsNothing);
  });

  testWidgets('#4821 opened by its address with no months: the page is '
      'named, never "Bookings of" with nothing after it', (tester) async {
    await pumpApp(
      tester,
      const PeriodReservationsScreen(fromMonth: '', toMonth: ''),
      overrides: [
        periodReservationsProvider('', '').overrideWith(
          (ref) async => const [],
        ),
        memberNamesProvider.overrideWith((ref) async => const {}),
        periodPlaceSeatsProvider.overrideWith((ref) async => const {}),
        bookingTargetNamesProvider.overrideWith((ref) async => const {}),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('Bookings'), findsWidgets);
    expect(find.textContaining('Bookings of'), findsNothing);
  });

  testWidgets('no booking in the months says so', (tester) async {
    await pumpApp(
      tester,
      const PeriodReservationsScreen(fromMonth: '2026-04', toMonth: '2026-04'),
      overrides: [
        periodReservationsProvider(
          '2026-04',
          '2026-04',
        ).overrideWith((ref) async => const []),
        memberNamesProvider.overrideWith((ref) async => const {}),
        periodPlaceSeatsProvider.overrideWith((ref) async => const {}),
        bookingTargetNamesProvider.overrideWith((ref) async => const {}),
      ],
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('period-reservations-empty')),
      findsOneWidget,
    );
  });

  testWidgets('#4795: the place column names the kind, a bay its electric or accessible kind in words, and the '
      'table filters by kind', (tester) async {
    Seat seat(String id, ResourceKind kind, [ParkingKind? parking]) => Seat(
      id: id,
      workspaceId: 'ws-1',
      deskId: 'desk-1',
      name: id,
      x: 0,
      y: 0,
      orientation: SeatOrientation.n,
      chair: '',
      amenities: const [],
      resourceKind: kind,
      parkingKind: parking,
    );
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const PeriodReservationsScreen(fromMonth: '2026-03', toMonth: '2026-03'),
      size: const Size(1440, 900),
      overrides: [
        periodReservationsProvider('2026-03', '2026-03').overrideWith(
          (ref) async => [
            _booking('desk', DateTime(2026, 3, 2, 9)),
            _booking('ev', DateTime(2026, 3, 2, 10), seatId: 'bay-ev'),
            _booking('acc', DateTime(2026, 3, 2, 11), seatId: 'bay-acc'),
            _booking('room', DateTime(2026, 3, 2, 12), seatId: 'room-1'),
          ],
        ),
        memberNamesProvider.overrideWith((ref) async => {'member-1': 'Ada'}),
        bookingTargetNamesProvider.overrideWith(
          (ref) async => {'seat-a1': 'A1', 'bay-ev': 'P1', 'bay-acc': 'P2', 'room-1': 'Blue'},
        ),
        periodPlaceSeatsProvider.overrideWith(
          (ref) async => {
            'seat-a1': seat('seat-a1', ResourceKind.seat),
            'bay-ev': seat('bay-ev', ResourceKind.parking, ParkingKind.ev),
            'bay-acc': seat('bay-acc', ResourceKind.parking, ParkingKind.accessible),
            'room-1': seat('room-1', ResourceKind.room),
          },
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('Meeting room'), findsOneWidget);
    expect(find.text('Electric (EV)'), findsOneWidget);
    expect(find.byIcon(Icons.ev_station_outlined), findsOneWidget);
    expect(find.byIcon(Icons.accessible), findsOneWidget);
    // A screen reader reads a bay's kind with the slot.
    // (A row reads as one: its kind sits in the row's label.)
    expect(find.bySemanticsLabel(RegExp(r'Parking slot, Electric \(EV\)')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Parking slot, Accessible')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('records-chip-kind-parking')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('period-reservation-ev')), findsOneWidget);
    expect(find.byKey(const ValueKey('period-reservation-acc')), findsOneWidget);
    expect(find.byKey(const ValueKey('period-reservation-desk')), findsNothing);
    expect(find.byKey(const ValueKey('period-reservation-room')), findsNothing);
    handle.dispose();
  });
}
