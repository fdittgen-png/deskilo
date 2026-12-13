// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4993 -- class_feed_v1's page is read once into a typed ClassFeed: every field of a class and of a teacher's opt-in
// arrives typed, an audience or a booking state this app does not know reads as unknown, and a row missing a required
// field is refused with the RPC's name instead of a class drawn from nothing.
import 'package:deskilo/features/sessions/domain/class_feed.dart';
import 'package:deskilo/features/sessions/domain/class_feed_from_json.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _class({Object? audience = 'members', Object? state = 'booked'}) => {
  'id': 'c1', 'workspace': 'ws-1', 'service': 'Yoga', 'name': 'Studio', 'teacher': 'Ana',
  'start': '2026-12-14T09:00:00Z', 'end': '2026-12-14T10:00:00Z', 'capacity': 12, 'left': 0,
  'price': 1500, 'currency': 'EUR', 'public': true, 'audience': audience, 'state': state,
  'booking': 'b1', 'deadline': '2026-12-13T09:00:00Z',
};

void main() {
  test('a page reads typed: its switches, its teachers and its classes', () {
    final feed = classFeedFromJson({
      'enabled': true, 'configure': false,
      'teachers': [{'id': 't1', 'workspace': 'ws-1', 'name': 'Ana', 'enabled': true}],
      'items': [_class()],
    });

    expect((feed.enabled, feed.configure), (true, false));
    expect(feed.teachers.single.name, 'Ana');
    final c = feed.items.single;
    expect((c.id, c.workspace, c.service, c.teacher, c.capacity, c.left, c.price), ('c1', 'ws-1', 'Yoga', 'Ana', 12, 0, 1500));
    expect(c.start, DateTime.utc(2026, 12, 14, 9));
    expect((c.audience, c.state, c.booking), (ClassAudience.members, SessionBookingState.booked, 'b1'));
    expect(c.deadline, DateTime.utc(2026, 12, 13, 9));
  });

  test('an audience or a state from a newer server reads as unknown; a class may not show all accounts before both consents', () {
    final c = classFeedFromJson({'items': [_class(audience: 'friends', state: 'paused')]}).items.single;
    expect((c.audience, c.state), (ClassAudience.unknown, SessionBookingState.unknown));

    final at = DateTime.utc(2026, 12, 14);
    final closed = ClassListing(id: 'c', workspace: 'w', service: 's', start: at, end: at, capacity: 1, left: 0,
        audience: ClassAudience.registered);
    expect(closed.shownAudience, ClassAudience.members);
    expect(closed.bookable, isFalse);
  });

  // #3634 -- the service, its level, the practitioner (where named) and the business's zone; a server before them names none
  test('the filter keys and the zone read typed, and an older page leaves them null', () {
    final c = classFeedFromJson({'items': [{..._class(), 'service_id': 's1', 'level': 'Beginner', 'practitioner': 'p1',
        'time_zone': 'Europe/Paris'}]}).items.single;
    expect((c.serviceId, c.level, c.practitioner, c.timeZone), ('s1', 'Beginner', 'p1', 'Europe/Paris'));

    final old = classFeedFromJson({'items': [_class()]}).items.single;
    expect((old.serviceId, old.level, old.practitioner, old.timeZone), (null, null, null, null));
  });

  test('a class without its required fields is refused, naming the RPC', () {
    expect(
      () => classFeedFromJson({'items': [{'id': 'c1'}]}),
      throwsA(isA<JsonShapeException>().having((e) => e.context, 'context', 'class_feed_v1')),
    );
  });
}
