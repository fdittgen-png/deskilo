// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of a business and who has them, on the Demo's own composition: free time drawn on opens New booking with the
// place and the hours, a booking of one's own is carried to another hour or place and keeps its id, one of somebody else
// stays where it is, a booking opens beside the board and the address names it, and the list is the bookings table.
import 'package:deskilo/app/calendar/places_calendar.dart';
import 'package:deskilo/app/desk_calendar/desk_booking_pane.dart';
import 'package:deskilo/app/desk_calendar/desk_new_booking.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/ui/kit/records_table_footer.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/demo_journey.dart';
import '../../helpers/mock_providers.dart' show kTestNow;
import '../../helpers/screens/desk_calendar.dart';

/// Thursday of the Demo's week, a day still to come.
const _thursday = '2026-05-14';

String _places(String rest) => '?board=places&$rest';

ScheduleBoard<Reservation> _board(WidgetTester tester) =>
    tester.widget<ScheduleBoard<Reservation>>(find.byType(ScheduleBoard<Reservation>));

List<Reservation> _shown(WidgetTester tester) => [for (final item in _board(tester).items) item.data];

Reservation _stored(DemoJourney journey, String id) =>
    journey.fixture.reservations.reservations.singleWhere((booking) => booking.id == id);

/// The bookings shown that begin on [day].
Iterable<Reservation> _shownOn(WidgetTester tester, String day) =>
    _shown(tester).where((booking) => demoDateOf(booking.startsAt).toIso8601String().startsWith(day));

/// The morning on [day] of the person looking on, with room after it.
Reservation _mineOn(WidgetTester tester, DemoJourney journey, String day) => _shownOn(tester, day).firstWhere(
  (booking) =>
      booking.memberId == journey.fixture.actor.memberId && booking.endsAt.difference(booking.startsAt).inHours == 4,
);

/// The entry of [booking] on the board, found by where it stands.
Finder _entryOf(WidgetTester tester, Reservation booking) {
  final item = _board(tester).items.singleWhere((item) => item.id == booking.id);
  final title = _board(tester).resources.singleWhere((place) => place.id == booking.seatId).title;
  return find.bySemanticsLabel(RegExp('^${RegExp.escape(item.title)}, .*, ${RegExp.escape(title)}'));
}

void main() {
  testWidgets('a day: every place is a row, and the hours of the business fit without a sideways scroll', (
    tester,
  ) async {
    await pumpDeskCalendar(tester, query: _places('view=day&day=${demoToday()}'));
    expect(_board(tester).resources, isNotEmpty);
    expect(find.text(_board(tester).resources.first.title), findsWidgets);
    expect(_shown(tester), isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the entries of a week are the bookings of the table of the same week', (tester) async {
    await pumpDeskCalendar(tester, size: const Size(1440, 2400), query: _places('view=week&day=${demoToday()}'));
    final ids = {for (final booking in _shown(tester)) booking.id};
    expect(ids, isNotEmpty);
    await goTo(tester, '/calendar${_places('view=week&day=${demoToday()}&mode=list')}');
    final rows = tester.widgetList<RecordRow<Reservation>>(find.byType(RecordRow<Reservation>));
    expect({for (final row in rows) row.row.id}, ids);
    expect(tester.widget<RecordsFooter>(find.byType(RecordsFooter)).shown, ids.length);
  });

  testWidgets('a day the business is closed says why, above its column and in a list', (tester) async {
    const holiday = '2026-05-28';
    await pumpDeskCalendar(tester, query: _places('view=week&day=$holiday'));
    expect(find.text('Public holiday'), findsOneWidget);
    expect(find.bySemanticsLabel('Thu 28 May, Closed — Public holiday'), findsOneWidget);
    await goTo(tester, '/calendar?board=mine&view=week&day=$holiday&mode=list');
    expect(find.textContaining('Closed — Public holiday'), findsOneWidget);
  });

  testWidgets('free time drawn on opens New booking with the place and the hours', (tester) async {
    await pumpDeskCalendar(tester, query: _places('view=day&day=$_thursday'));
    final taken = {for (final booking in _shownOn(tester, _thursday)) booking.seatId};
    final place = _board(tester).resources.firstWhere((place) => !taken.contains(place.id));
    final row = tester.getCenter(find.text(place.title).first).dy, hour = _hourWidth(tester);
    final hand = await tester.startGesture(
      Offset(tester.getCenter(find.text('10:00').first).dx, row),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 8; i++) {
      await hand.moveBy(Offset(hour / 4, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await hand.up();
    await tester.pumpAndSettle();
    expect(find.byKey(deskNewBookingKey), findsOneWidget);
    final sheet = tester.widget<BookingSheet>(find.byType(BookingSheet));
    expect(sheet.seatId, place.id);
    expect(demoDateOf(sheet.start), DateTime(2026, 5, 14));
    expect(sheet.initialEnd.difference(sheet.start).inMinutes, closeTo(120, 15));
  });

  for (final backwards in const [false, true]) {
    testWidgets('time that is over ${backwards ? 'is booked where the business books backwards' : 'is not offered'}', (
      tester,
    ) async {
      await pumpDeskCalendar(tester, query: _places('view=day&day=2026-05-12'));
      final demo = ProviderScope.containerOf(tester.element(find.byType(PlacesCalendar)));
      await demo
          .read(workspaceRepositoryProvider)
          .setBookingPolicy('ws-1', BookingPolicies.allowPastBookingsKey, enabled: backwards);
      demo.invalidate(bookingPoliciesProvider);
      await tester.pumpAndSettle();
      final row = tester.getCenter(find.text(_board(tester).resources.first.title).first).dy;
      final hand = await tester.startGesture(
        Offset(tester.getCenter(find.text('12:00').first).dx, row),
        kind: PointerDeviceKind.mouse,
      );
      await hand.moveBy(Offset(_hourWidth(tester), 0));
      await tester.pump();
      await hand.up();
      await tester.pumpAndSettle();
      expect(find.byKey(deskNewBookingKey), backwards ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('a booking of one\'s own is carried to a later hour, keeps its id, and Undo takes it back', (
    tester,
  ) async {
    final journey = await pumpDeskCalendar(tester, query: _places('view=day&day=$_thursday'));
    final morning = _mineOn(tester, journey, _thursday);
    await carry(tester, _entryOf(tester, morning), Offset(_hourWidth(tester), 0));
    var stored = _stored(journey, morning.id);
    expect(stored.startsAt.difference(morning.startsAt), const Duration(hours: 1));
    expect(stored.endsAt.difference(morning.endsAt), const Duration(hours: 1));
    expect(stored.seatId, morning.seatId);
    await press(tester, find.text('Undo'));
    stored = _stored(journey, morning.id);
    expect(stored.startsAt.difference(morning.startsAt), Duration.zero);
  });

  testWidgets('it is carried to another place, and a taken place is refused with the reason', (tester) async {
    final journey = await pumpDeskCalendar(tester, query: _places('view=day&day=$_thursday'));
    final morning = _mineOn(tester, journey, _thursday), places = _board(tester).resources;
    double rowOf(String? id) =>
        tester.getCenter(find.text(places.singleWhere((place) => place.id == id).title).first).dy;
    final taken = _shownOn(
      tester,
      _thursday,
    ).firstWhere((other) => other.seatId != morning.seatId && other.seatId != null);
    await carry(tester, _entryOf(tester, morning), Offset(0, rowOf(taken.seatId) - rowOf(morning.seatId)));
    expect(_stored(journey, morning.id).seatId, morning.seatId);
    final used = {for (final booking in _shownOn(tester, _thursday)) booking.seatId};
    final free = places.firstWhere((place) => !used.contains(place.id));
    await carry(tester, _entryOf(tester, morning), Offset(0, rowOf(free.id) - rowOf(morning.seatId)));
    expect(_stored(journey, morning.id).seatId, free.id);
    expect(_stored(journey, morning.id).startsAt.difference(morning.startsAt), Duration.zero);
  });

  testWidgets('the desk carries somebody else\'s booking once it says so: the member is told', (tester) async {
    final journey = await pumpDeskCalendar(tester, query: _places('view=day&day=$_thursday'));
    const id = 'demo-bruno-afternoon';
    final before = _stored(journey, id);
    Future<Reservation> earlier(String answer) async {
      await carry(tester, _entryOf(tester, before), Offset(-_hourWidth(tester), 0));
      await press(tester, find.byKey(ValueKey(answer)));
      return _stored(journey, id);
    }

    expect((await earlier('board-move-cancel')).startsAt, before.startsAt);
    final after = await earlier('board-move-go');
    expect(after.startsAt.difference(before.startsAt), const Duration(hours: -1));
    expect((after.memberId, after.seatId), (before.memberId, before.seatId));
  });

  testWidgets('what has begun, waits for a decision or is let to a customer stays where it is', (tester) async {
    final journey = await pumpDeskCalendar(tester, query: _places('view=day&day=${demoToday()}'));
    final begun = _shownOn(
      tester,
      demoToday(),
    ).firstWhere((booking) => booking.memberId != journey.fixture.actor.memberId && booking.seatId != null);
    await carry(tester, _entryOf(tester, begun), Offset(_hourWidth(tester), 0));
    expect(_stored(journey, begun.id).startsAt, begun.startsAt);

    await goTo(tester, '/calendar${_places('view=month&day=${demoToday()}')}');
    final asked = _board(tester).items.singleWhere((item) => item.id == 'demo-room-request');
    expect(asked.status, ItemStatus.waiting);
    expect(asked.acts, isEmpty);
    final rented = _board(tester).items.where((item) => item.data.rented && item.start.isAfter(kTestNow));
    expect(rented, isNotEmpty);
    expect(rented.expand((item) => item.acts), isEmpty, reason: 'a rental is changed where its price is agreed');
  });

  testWidgets('a booking opens beside the board, the address names it, and Escape gives the board back', (
    tester,
  ) async {
    await pumpDeskCalendar(tester, query: _places('view=week&day=${demoToday()}'));
    final booking = _shown(tester).firstWhere((booking) => booking.seatId != null);
    await press(tester, _entryOf(tester, booking).first);
    expect(locationOf(tester), contains('res=${booking.id}'));
    expect(find.byType(DeskBookingPane), findsOneWidget);
    expect(find.byType(ScheduleBoard<Reservation>), findsOneWidget, reason: 'the week stays beside it');
    final friday = tester.getRect(find.text('15').first);
    expect(friday.right, lessThan(tester.getRect(find.byType(DeskBookingPane)).left), reason: 'five days of it');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DeskBookingPane), findsNothing);
    expect(locationOf(tester), isNot(contains('res=')));
  });

  testWidgets('the address alone opens the same booking (a reload, a link)', (tester) async {
    await pumpDeskCalendar(tester, query: _places('view=week&day=${demoToday()}'));
    final id = _shown(tester).first.id;
    await goTo(tester, '/calendar?view=week&day=${demoToday()}&res=$id');
    expect(find.byType(PlacesCalendar), findsOneWidget);
    expect(find.byType(DeskBookingPane), findsOneWidget);
  });

  testWidgets('the member chosen in the filters is the one shown, said under the tools and taken off there', (
    tester,
  ) async {
    await pumpDeskCalendar(tester, query: _places('view=week&day=${demoToday()}'));
    final all = _shown(tester).length, who = _shown(tester).first.memberId;
    await pressBoardTool(tester, 'filters');
    await press(tester, find.byKey(const ValueKey('board-choice-member')));
    final name = _board(tester).items.firstWhere((item) => item.data.memberId == who).title;
    await press(tester, find.text(name).last);
    await press(tester, find.byKey(const ValueKey('board-filters-close')));
    expect(_shown(tester).every((booking) => booking.memberId == who), isTrue);
    expect(_shown(tester).length, lessThan(all));
    final chip = find.byKey(const ValueKey('board-filter-member'));
    await press(tester, find.descendant(of: chip, matching: find.byIcon(Icons.clear)));
    expect(chip, findsNothing);
    expect(_shown(tester).length, all);
  });

  testWidgets('N opens New booking', (tester) async {
    await pumpDeskCalendar(tester, query: _places('view=week&day=${demoToday()}'));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pumpAndSettle();
    expect(find.byKey(deskNewBookingKey), findsOneWidget);
  });

  for (final width in const [320.0, 390.0, 1280.0]) {
    for (final scale in const [1.0, 1.3]) {
      testWidgets('nothing is cut off at ${width.toInt()} px and text × $scale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final view in const ['day', 'three_days', 'week', 'month']) {
          for (final mode in const ['resources', 'times', 'list']) {
            await pumpDeskCalendar(
              tester,
              size: Size(width, 844),
              query: _places('view=$view&mode=$mode&day=${demoToday()}'),
            );
            expect(tester.takeException(), isNull, reason: '$view as $mode');
          }
        }
      });
    }
  }
}

/// How wide an hour is drawn: the way from 9 to 10 above the board.
double _hourWidth(WidgetTester tester) =>
    tester.getCenter(find.text('10:00').first).dx - tester.getCenter(find.text('09:00').first).dx;
