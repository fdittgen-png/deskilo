// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 -- a person's classes are in their calendar: the kind `session` that calendar_items answers (1085) is read with
// its class, room, time and the way it opens (the timetable for who runs it, the classes for whoever booked it), and the
// Demo's calendar holds the classes its persona booked or waits for, never a cancelled one.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/demo/data/calendar_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a class row is read as the server writes it', () {
    final booked = CalendarItem.fromRow({
      'kind': 'session',
      'id': 'b-1',
      'at': '2030-03-04T08:00:00Z',
      'until': '2030-03-04T09:00:00Z',
      'member_id': 'm-2',
      'title': 'Yoga',
      'body': 'Studio 1',
      'status': 'booked',
      'link': {'type': 'session', 'id': 's-1', 'staff': false},
    });
    expect(booked.kind, CalendarKind.session);
    expect(booked.kind.group, CalendarGroup.bookings);
    expect(booked.kind.isMoney, isFalse);
    expect(booked.title, 'Yoga');
    expect(booked.body, 'Studio 1');
    expect(booked.until, DateTime.utc(2030, 3, 4, 9));
    expect(
      booked.link,
      isA<SessionLink>()
          .having((l) => l.staff, 'staff', isFalse)
          .having((l) => l.id, 'id', 's-1'),
    );

    final scheduled = CalendarItem.fromRow({
      'kind': 'session',
      'id': 's-1',
      'at': '2030-03-04T08:00:00Z',
      'member_id': 'm-1',
      'title': 'Yoga',
      'link': {'type': 'session', 'id': 's-1', 'staff': true},
    });
    expect(
      scheduled.link,
      isA<SessionLink>().having((l) => l.staff, 'staff', isTrue),
      reason: 'who runs the class opens the timetable',
    );
    expect(CalendarKind.fromWire('session'), CalendarKind.session);
  });

  test('the Demo calendar holds the classes its persona booked or waits for, never a cancelled one', () async {
    final fixture = DemoFixture.build();
    final today = fixture.seededAt;
    final page = await fixture.calendar.fetchItems(
      'ws-1',
      CalendarQuery(
        from: DateTime(today.year, today.month, today.day),
        to: DateTime(today.year, today.month, today.day + 15),
        kinds: {CalendarKind.session},
      ),
    );
    final classes = page.items;
    expect(
      classes,
      isNotEmpty,
      reason: 'the persona booked classes in the next two weeks',
    );
    expect(classes.every((i) => i.kind == CalendarKind.session), isTrue);
    expect(classes.map((i) => i.status), isNot(contains('cancelled')));
    expect(classes.map((i) => i.status), containsAll(['booked', 'waiting']));
    expect(
      classes.every((i) => i.title.isNotEmpty && i.link is SessionLink),
      isTrue,
    );
    expect(fixture.calendar, isA<FakeCalendarRepository>());
  });
}
