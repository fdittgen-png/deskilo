// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A booking made before the business switched its places off: what takes more of a place (another one, a later end, a
// longer time) names the function it needs, and what gives some back still works.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/plan/domain/half_day_windows.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reference_open.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _sentence = 'Needs Places to book, which is switched off.';

Finder _key(String key) => find.byKey(ValueKey(key));

/// The day of the bookings still to come: tomorrow.
DateTime get _day => DateTime(kTestNow.year, kTestNow.month, kTestNow.day + 1);

/// A booking of tomorrow's morning.
Reservation _morning() => Reservation(
  id: 'res-own',
  workspaceId: 'ws-1',
  seatId: 'seat-4',
  memberId: 'member-1',
  startsAt: HalfDayWindows.morning(_day).start,
  endsAt: HalfDayWindows.morning(_day).end,
  status: ReservationStatus.reserved,
);

/// A booking that began an hour ago and runs for three hours more.
Reservation _running() => _morning().copyWith(
  startsAt: kTestNow.subtract(const Duration(hours: 1)),
  endsAt: kTestNow.add(const Duration(hours: 3)),
  status: ReservationStatus.checkedIn,
);

/// The server that refuses more of a place with the words of update_reservation, as it does while places are off.
class _Refusing extends FakeReservationRepository {
  @override
  Future<void> updateTimes(String reservationId, {required DateTime startsAt, required DateTime endsAt}) async =>
      throw const PostgrestException(message: 'place booking is off in this workspace', code: PgCode.objectNotInPrerequisiteState);
}

/// A business of half days that books places or not.
FakeWorkspaceRepository _business({bool places = false}) =>
    FakeWorkspaceRepository.withWorkspace(featureFlags: {'placeBooking': places, 'seriesBooking': false})
      ..bookingGranularities['ws-1'] = BookingGranularity.halfDay;

/// Opens the detail of the booking [r] of [business] at [width].
Future<FakeReservationRepository> _open(
  WidgetTester tester,
  Reservation r,
  FakeWorkspaceRepository business, {
  double width = 390,
  FakeReservationRepository? repo,
  Locale? locale,
  double? textScale,
  Clock? clock,
}) async {
  final bookings = (repo ?? FakeReservationRepository())..reservations.add(r);
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          ref
            ..watch(bookingGranularityProvider)
            ..watch(workspaceContextProvider);
          return TextButton(onPressed: () => openReservationById(context, ref, 'res-own'), child: const Text('open'));
        },
      ),
    ),
    size: Size(width, 900),
    locale: locale,
    textScale: textScale,
    overrides: standardTestOverrides(workspace: business, reservations: bookings, clock: clock),
  );
  await _press(tester, find.text('open'));
  return bookings;
}

/// Presses [target] and lets the page answer.
Future<void> _press(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

bool _active(WidgetTester tester, String key) => tester.widget<ButtonStyleButton>(_key(key)).enabled;

void main() {
  setUp(() => WorkspaceTime.install('Europe/Berlin'));
  tearDown(WorkspaceTime.reset);

  for (final width in [390.0, 768.0, 1440.0]) {
    final at = 'at ${width.round()}';

    testWidgets('"Change place" stays in its place, inactive, and works once places are switched on, $at', (tester) async {
      final business = _business();
      await _open(tester, _morning(), business, width: width);
      expect(_active(tester, 'reservation-change-place'), isFalse);
      expect(_active(tester, 'reservation-cancel'), isTrue);
      expect(find.text(_sentence), findsOneWidget);
      await _press(tester, _key('feature-needed-switch-on-placeBooking'));
      expect(business.flagWrites.single['placeBooking'], isTrue);
      expect(find.text(_sentence), findsNothing);
      expect(_active(tester, 'reservation-change-place'), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"Stay longer" says what it needs, and ending early is not touched, $at', (tester) async {
      final bookings = await _open(
        tester,
        _running(),
        _business()..bookingGranularities['ws-1'] = BookingGranularity.hours,
        width: width,
      );
      expect(_active(tester, 'reservation-extend'), isFalse);
      expect(find.text(_sentence), findsOneWidget);
      expect(_active(tester, 'reservation-end-early'), isTrue);
      expect(bookings.reservations.single.status, ReservationStatus.checkedIn);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a longer time is not sent: the question names the function, and saves once it is on, $at', (tester) async {
      final business = _business();
      final bookings = await _open(tester, _morning(), business, width: width);
      await _press(tester, _key('reservation-edit'));
      await _press(tester, _key('edit-window-day'));
      final question = _key('reservation-longer-time');
      expect(find.descendant(of: question, matching: find.text(_sentence)), findsOneWidget);
      expect(_active(tester, 'reservation-longer-time-save'), isFalse);
      expect(bookings.reservations.single.endsAt, _morning().endsAt);

      await _press(
        tester,
        find.descendant(of: question, matching: _key('feature-needed-switch-on-placeBooking')),
      );
      await _press(tester, _key('reservation-longer-time-save'));
      expect(bookings.reservations.single.endsAt, HalfDayWindows.fullDay(_day).end);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a shorter time is saved without a question', (tester) async {
    final bookings = await _open(
      tester,
      _morning().copyWith(endsAt: HalfDayWindows.fullDay(_day).end),
      _business(),
    );
    await _press(tester, _key('reservation-edit'));
    await _press(tester, _key('edit-window-am'));
    expect(_key('reservation-longer-time'), findsNothing);
    expect(bookings.reservations.single.endsAt, HalfDayWindows.morning(_day).end);
  });

  testWidgets('left without switching, the longer time changes nothing', (tester) async {
    final bookings = await _open(tester, _morning(), _business());
    await _press(tester, _key('reservation-edit'));
    await _press(tester, _key('edit-window-day'));
    Navigator.of(tester.element(_key('reservation-longer-time'))).pop();
    await tester.pumpAndSettle();
    expect(bookings.reservations.single.endsAt, _morning().endsAt);
    expect(_key('reservation-edit'), findsOneWidget);
  });

  testWidgets('places switched off meanwhile: the question comes instead of an error', (tester) async {
    final business = _business(places: true);
    await _open(tester, _morning(), business, repo: _Refusing());
    expect(find.text(_sentence), findsNothing);
    await business.setFeatureFlags('ws-1', {'placeBooking': false});
    await _press(tester, _key('reservation-edit'));
    await _press(tester, _key('edit-window-day'));
    expect(_key('reservation-longer-time'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('"Stay longer" refused because places were switched off meanwhile: the sentence comes instead of an error', (
    tester,
  ) async {
    final business = _business(places: true);
    // the whole morning, seen at ten: the one later end of half days is the end of the day
    final ten = WorkspaceTime.at(_day.year, _day.month, _day.day, 10);
    final morning = _morning().copyWith(status: ReservationStatus.checkedIn);
    await _open(tester, morning, business, repo: _Refusing(), clock: FixedClock(ten));
    expect(_active(tester, 'reservation-extend'), isTrue);
    await business.setFeatureFlags('ws-1', {'placeBooking': false});
    await _press(tester, _key('reservation-extend'));
    expect(find.text(_sentence), findsOneWidget);
    expect(_active(tester, 'reservation-extend'), isFalse);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('whoever may not switch functions reads who can, without a button for it', (tester) async {
    final business = _business()..myMember = FakeWorkspaceRepository.withWorkspace().myMember.copyWith(isAdmin: false, isOwner: false);
    await _open(tester, _morning(), business);
    expect(find.text(_sentence), findsOneWidget);
    expect(find.textContaining('The owner of the business can switch it on'), findsOneWidget);
    expect(_key('feature-needed-switch-on-placeBooking'), findsNothing);
  });

  testWidgets('with places booked nothing is said and a longer time is saved at once', (tester) async {
    final bookings = await _open(tester, _morning(), _business(places: true));
    expect(find.text(_sentence), findsNothing);
    expect(_active(tester, 'reservation-change-place'), isTrue);
    await _press(tester, _key('reservation-edit'));
    await _press(tester, _key('edit-window-day'));
    expect(bookings.reservations.single.endsAt, HalfDayWindows.fullDay(_day).end);
  });

  testWidgets('in German with text times 1.3 the sentences stand whole at 390', (tester) async {
    await _open(tester, _morning(), _business(), locale: const Locale('de'), textScale: 1.3);
    expect(find.textContaining('Buchbare Plätze'), findsOneWidget);
    await _press(tester, _key('reservation-edit'));
    await _press(tester, _key('edit-window-day'));
    expect(find.descendant(of: _key('reservation-longer-time'), matching: find.textContaining('Buchbare Plätze')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
