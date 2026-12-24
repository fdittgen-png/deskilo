// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The surfaces a member opens in the business they belong to: the day at a glance, a booking, their classes and their bill.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';

import '../helpers/demo_classes.dart';
import 'role_walk_kit.dart';

const Walker _walker = (persona: DemoPersona.member, space: 'pezenas', signedIn: true);

/// Every booking, with its place and its hours.
Future<List<String>> _bookings(RoleApp app) async => [
  for (final r in await app.app.read(reservationRepositoryProvider).fetchAllForExport(app.workspace.id))
    '${r.id} ${r.seatId} ${r.startsAt} ${r.endsAt} ${r.status}',
];

/// The place of every seat booked today.
Future<List<String>> _heldToday(RoleApp app) async {
  final today = app.fixture.seededAt;
  final seats = {
    for (final r in await app.app.read(reservationRepositoryProvider).fetchAllForExport(app.workspace.id))
      if (r.held && r.startsAt.day == today.day && r.startsAt.month == today.month && r.startsAt.year == today.year) r.seatId,
  };
  return [for (final s in app.fixture.floorPlan.seats) if (seats.contains(s.id)) 'line:${s.name}'];
}

/// The member's bookings of classes.
Future<List<String>> _classes(RoleApp app) async => [
  for (final b in await app.app.read(sessionBookingPortProvider).bookingsOf(app.workspace.id, app.fixture.activeMemberId))
    '${b.id} ${b.sessionId} ${b.state}',
];

/// What the role walks.
final memberWalks = [
  const SurfaceWalk(
    'the day of every place',
    row: 'lib/app/resource_agenda/resource_agenda.dart::ResourceAgenda.build::showAppSheet>ResourceAgendaPanel',
    page: '/reserve',
    taps: ['resource-agenda-open-wide'],
    facts: _heldToday,
    last: 'resource-agenda-go',
    leave: 'back',
  ),
  SurfaceWalk(
    'the day to reserve',
    row: 'lib/features/reservations/presentation/screens/reserve_screen.dart::_ReserveScreenState._pickDate::showAppDatePicker>-',
    page: '/reserve',
    taps: const ['reserve-date-button'],
    facts: (app) async => ['${app.fixture.seededAt.day} May'],
    last: 'text:OK',
    leave: 'text:Cancel',
  ),
  SurfaceWalk(
    'a new booking',
    row: 'lib/app/desk_calendar/desk_new_booking.dart::showDeskNewBooking::showTask>_DeskNewBookingPanel',
    page: '/calendar',
    taps: const ['board-tool-new'],
    facts: (app) async => [app.workspace.timezone, 'half-days used'],
    last: 'booking-confirm',
    leave: 'booking-sheet-close',
    store: _bookings,
    sizes: deskSizes,
    sizesReason: 'the button is part of the desk calendar; a phone books from the plan',
  ),
  SurfaceWalk(
    'a class called off',
    row: 'lib/features/sessions/presentation/business_class_desk.dart::BusinessClassActs._cancel::showAppDialog>-',
    page: '/sessions/book?day=${demoBookedClass.split('@').last}',
    taps: ['session-cancel-$demoBookedClass'],
    facts: (app) async => ['Yoga'],
    last: 'session-cancel-confirm',
    leave: 'session-cancel-keep',
    store: _classes,
  ),
];

/// Declares the tests of the role. They run from the test file of the same name, because the coverage test reads the table
/// above and a test file must not import another one.
void walkMember() => walkRole(
  'member',
  _walker,
  memberWalks,
  writes: const [
    SurfaceWrite(
      'a place booked is the same in the day of every place',
      page: '/calendar',
      open: ['board-tool-new'],
      save: 'booking-confirm',
      store: _bookings,
      listed: ['10:00'],
      secondPage: '/reserve',
      reopen: ['resource-agenda-open-wide', 'resource-agenda-booking-{id}'],
      detail: ['10:00 – 14:00'],
      sizes: laptopOnly,
    ),
  ],
);
