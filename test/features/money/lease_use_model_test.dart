// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The use of a lease read from the server's answers, as the database tests of the function show them.
import 'package:deskilo/features/money/domain/lease_use.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:flutter_test/flutter_test.dart';

const _class = {
  'title': 'Yoga', 'room': 'Yoga hall', 'kind': 'office', 'place': 'Studio',
  'starts_at': '2031-03-27T09:00:00+00:00', 'ends_at': '2031-03-27T10:00:00+00:00',
};
const _booking = {
  'kind': 'office', 'place': 'Shared room',
  'starts_at': '2031-03-25T08:00:00+00:00', 'ends_at': '2031-03-25T10:00:00+00:00',
};
const _weekly = {
  'title': 'Yoga', 'room': 'Yoga hall', 'kind': 'office', 'place': 'Studio', 'weekday': 1, 'time': '18:00', 'from': '2031-07-07',
};
const _none = <Object?>[];
const _nothing = {'classes': _none, 'bookings': _none, 'weekly': _none, 'classes_total': 0, 'bookings_total': 0, 'weekly_total': 0};
const _lease = {
  'id': 'l', 'revision': 2, 'supplier_id': 's', 'supplier_name': 'S', 'premises': 'Hall',
  'starts_on': '2031-01-01', 'status': 'active', 'terms': _none, 'settlements': _none,
};

Map<String, Object?> _place(Map<String, Object?> more) => {
  'kind': 'office', 'id': 'o-1', 'name': 'Studio', 'path': ['Main house', 'Ground floor', 'Studio'], 'from': '2031-01-01', 'to': null,
  'bookable': true, 'rooms': ['Yoga hall'], 'classes': [_class], 'bookings': [], 'classes_total': 72, 'bookings_total': 0,
  'unused': false, ...more,
};

void main() {
  test('a week gives each place with its rooms, what stands on it and the total of what it does not list', () {
    final use = LeaseUse.fromJson({
      'lease_id': 'l', 'from': '2031-03-24', 'to': '2031-03-30', 'after': _nothing,
      'places': [
        _place(const {}),
        _place(const {'id': 'o-2', 'classes': [], 'classes_total': 0, 'bookings': [_booking], 'bookings_total': 1}),
        _place(const {'id': 'o-3', 'classes': [], 'classes_total': 0, 'rooms': [], 'bookable': false, 'to': '2031-03-26'}),
      ],
    });
    expect((use.from, use.to), (DateTime(2031, 3, 24), DateTime(2031, 3, 30)));
    final [studio, shared, store] = use.places;
    expect((studio.ref, studio.path.last, studio.rooms, studio.bookable), ((kind: 'office', id: 'o-1'), 'Studio', studio.rooms, true));
    expect(studio.rooms, ['Yoga hall']);
    expect((studio.classes.single.title, studio.classes.single.room), ('Yoga', 'Yoga hall'));
    expect(studio.classes.single.startsAt, DateTime.utc(2031, 3, 27, 9));
    expect((studio.classesTotal, studio.unused), (72, false));
    expect((shared.bookings.single.place, shared.bookings.single.title), ('Shared room', ''));
    expect((store.unused, store.bookable, store.to), (true, false, DateTime(2031, 3, 26)));
    expect(use.after.isEmpty, isTrue);
  });

  test('what ends with a lease gives the weekly class with its hour, its first day and the totals', () {
    final after = PremisesLease.fromJson({
      ..._lease,
      'after': {
        'classes': [_class], 'bookings': [_booking], 'weekly': [_weekly],
        'classes_total': 1, 'bookings_total': 90, 'weekly_total': 1,
      },
    }).after!;
    final weekly = after.weekly.single;
    expect((weekly.title, weekly.place, weekly.from), ('Yoga', 'Studio', DateTime(2031, 7, 7)));
    expect((weekly.start.hour, weekly.start.minute), (18, 0));
    expect((after.classesTotal, after.bookingsTotal, after.weeklyTotal, after.isEmpty), (1, 90, 1, false));
  });

  test('an answer without after says nothing of it, and one with empty lists says that nothing ends', () {
    expect(PremisesLease.fromJson(_lease).after, isNull);
    expect(LeaseAfter.inAnswer(const {'pending': true, 'event_id': 'e'}), isNull);
    expect(PremisesLease.fromJson(const {..._lease, 'after': _nothing}).after!.isEmpty, isTrue);
  });
}
