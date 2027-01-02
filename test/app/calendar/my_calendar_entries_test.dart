// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated rows of a business on a person's calendar: a booking is one entry that says what happened to it, money stands
// on its day, a message at its moment, and only a booking that was read can be carried away.
import 'package:deskilo/app/calendar/my_calendar_entries.dart';
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/calendar/class_role.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

/// The wall clock of these tests is UTC.
class _Utc implements BoardZone {
  const _Utc();

  @override
  DateTime instantOf(Day day, int minute) => day.utcMidnight.add(Duration(minutes: minute));

  @override
  ({Day day, int minute}) wallOf(DateTime instant) {
    final at = instant.toUtc();
    return (day: Day.of(at.year, at.month, at.day), minute: at.hour * 60 + at.minute);
  }
}

DateTime _at(int hour, [int minute = 0]) => DateTime.utc(2026, 5, 13, hour, minute);

CalendarItem _row(
  CalendarKind kind, {
  String id = 'x',
  int from = 9,
  int? to,
  String title = '',
  String body = '',
  String status = '',
  String member = 'me',
  int? cents,
  CalendarLink? link,
  ClassRole? role,
}) => CalendarItem(
  kind: kind,
  id: id,
  at: _at(from),
  until: to == null ? null : _at(to),
  memberId: member,
  title: title,
  body: body,
  status: status,
  amountCents: cents,
  currency: cents == null ? null : 'EUR',
  link: link,
  role: role,
);

final _booking = Reservation(
  id: 'b1',
  workspaceId: 'ws',
  memberId: 'me',
  seatId: 'seat-1',
  startsAt: _at(9),
  endsAt: _at(12),
  status: ReservationStatus.reserved,
);

const _format = AppFormat(locale: 'en_GB', currencyCode: 'EUR');

/// The entries of [subject]'s calendar, as the person "me" sees them.
List<BoardItem<MyEntry>> _entries(
  List<CalendarItem> rows, {
  bool read = true,
  bool waiting = false,
  String subject = 'me',
}) => MyCalendarEntries(
  l10n: AppLocalizationsEn(),
  format: _format,
  zone: const _Utc(),
  now: _at(10),
  subject: subject,
  isMine: subject == 'me',
  names: const {'you': 'Ana'},
  places: const {'seat-1': 'Desk 4'},
  bookings: {if (read) 'b1': _booking},
  waiting: {if (waiting) 'b1'},
  noteText: (body) => 'shown: $body',
  actsOf: (_) => const {ItemAct.move, ItemAct.resize, ItemAct.reassign},
).of(rows);

void main() {
  setUpAll(initializeDateFormatting);

  const booked = ReservationLink('b1');

  test('a reminder is planned until its time has come, and sent from then on', () {
    String said(int hour) => _entries([
      _row(CalendarKind.reservation, id: 'b1', to: 12, status: 'reserved', link: booked),
      _row(CalendarKind.reminder, id: 'r1', from: hour, link: booked),
    ]).single.detail;
    expect(said(11), contains('Reminder planned for ${_format.time(_at(11))}'));
    expect(said(11), isNot(contains('sent')));
    expect(said(9), contains('Reminder sent at ${_format.time(_at(9))}'));
  });

  test('a booking is one entry: its check-in is said on it, not beside it', () {
    final entry = _entries([
      _row(CalendarKind.reservation, id: 'b1', to: 12, status: 'checked_in', link: booked),
      _row(CalendarKind.checkIn, id: 'c1', link: booked),
    ]).single;
    expect((entry.title, entry.detail), ('Desk 4', 'Checked in at ${_format.time(_at(9))}'));
    expect((entry.start, entry.end), (_at(9), _at(12)));
    expect(entry.data.booking, _booking);
    expect(entry.acts, {ItemAct.move, ItemAct.resize}, reason: 'this calendar has no places to carry it to');
  });

  test('a check-in without its booking in sight stands for itself, at its moment', () {
    final entry = _entries([_row(CalendarKind.checkIn, id: 'c1', link: booked)]).single;
    expect(entry.title, 'Check-ins, Desk 4');
    expect(entry.placement.isMoment, isTrue);
    expect(entry.acts, isEmpty);
  });

  test('a booking that was not read still says when and where, and stays where it is', () {
    final entry = _entries([
      _row(CalendarKind.reservation, id: 'b1', to: 12, title: 'Desk 9', status: 'reserved', link: booked),
    ], read: false).single;
    expect((entry.title, entry.detail, entry.data.booking), ('Desk 9', '', null));
    expect(entry.acts, isEmpty);
    final bare = _entries([_row(CalendarKind.reservation, id: 'b1', to: 12, link: booked)], read: false).single;
    expect(bare.title, 'Resource unavailable');
  });

  test('a booking a decision is pending on waits for it, and a cancelled one no longer does', () {
    List<BoardItem<MyEntry>> booking(String status) =>
        _entries([_row(CalendarKind.reservation, id: 'b1', to: 12, status: status, link: booked)], waiting: true);
    expect((booking('reserved').single.status, booking('reserved').single.detail), (ItemStatus.waiting, ''));
    expect(booking('cancelled').single.status, ItemStatus.cancelled);
  });

  test('a message is written as it may be shown, not as it is stored', () {
    expect(_entries([_row(CalendarKind.message, body: 'stored')]).single.title, 'shown: stored');
  });

  test('what was called off is left to the board to say, a place given back is not', () {
    BoardItem<MyEntry> booking(String status) =>
        _entries([_row(CalendarKind.reservation, id: 'b1', to: 12, status: status, link: booked)]).single;
    expect((booking('cancelled').status, booking('cancelled').detail), (ItemStatus.cancelled, ''));
    expect(booking('released').status, ItemStatus.cancelled);
    expect((booking('released').statusWords, booking('released').detail), ('Released', ''));
  });

  test('money and deadlines belong to their day, a message to its moment', () {
    final [payment, lease, message] = _entries([
      _row(CalendarKind.payment, id: 'p', title: 'Rent', cents: 4000, link: const LedgerLink('2026-05')),
      _row(CalendarKind.lease, id: 'l', title: 'Ground floor'),
      _row(CalendarKind.message, id: 'm', title: 'Hello', link: const ConversationLink('c')),
    ]);
    expect(payment.placement, Placement(start: _at(0), end: _at(24), allDay: true));
    expect(payment.detail, '€40.00');
    expect(lease.placement.allDay, isTrue);
    expect((message.placement.isMoment, message.placement.allDay), (true, false));
  });

  test('a class waits while its place is not confirmed, and wears its own hue', () {
    final [held, sure] = _entries([
      _row(CalendarKind.session, id: 's1', to: 10, title: 'Yoga', status: 'pending', link: const SessionLink('s1')),
      _row(CalendarKind.session, id: 's2', to: 10, title: 'Yoga', status: 'booked', link: const SessionLink('s2')),
    ]);
    expect((held.status, sure.status), (ItemStatus.waiting, ItemStatus.confirmed));
    expect((held.tone, sure.tone), ('Yoga', 'Yoga'));
    expect(_entries([_row(CalendarKind.event, title: 'expense.submitted')]).single.tone, CalendarGroup.activity);
  });

  test('what waits says for what: a decision, an answer, a place on the list', () {
    final [asked, listed, alert] = _entries([
      _row(CalendarKind.reservation, id: 'b1', to: 12, status: 'reserved', link: booked),
      _row(CalendarKind.session, id: 's1', to: 10, title: 'Yoga', status: 'waiting', link: const SessionLink('s1')),
      _row(CalendarKind.event, id: 'e1', title: 'expense.submitted', status: 'pending'),
    ], waiting: true);
    expect({asked.status, listed.status, alert.status}, {ItemStatus.waiting});
    expect(asked.statusWords, 'Waiting for a decision');
    expect(listed.statusWords, 'On the waiting list');
    expect(alert.statusWords, 'awaiting confirmation');
    expect((asked.detail, listed.detail, alert.detail), ('', '', ''));
  });

  test('a class says how the person leads it, and in somebody else\'s calendar who does', () {
    List<String> said(String subject) => [
      for (final role in [...ClassRole.values, null])
        _entries([
          _row(CalendarKind.session, to: 10, title: 'Yoga', member: subject, role: role),
        ], subject: subject).single.detail,
    ];
    expect(said('me'), ['You teach it', 'You organise it', '']);
    expect(said('you'), ['Ana, teacher', 'Ana, organiser', '']);
  });

  test('an entry about somebody else says about whom', () {
    expect(_entries([_row(CalendarKind.message, title: 'Hello', member: 'you')]).single.detail, 'Ana');
    expect(_entries([_row(CalendarKind.message, title: 'Hello')]).single.detail, '');
  });
}
