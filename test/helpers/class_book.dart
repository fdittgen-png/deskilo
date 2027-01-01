// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A fixed set of classes for the tests of the pages that book them: two weeks of Yoga flow, Pilates and Barre by the
// number of the day, and one class joined on request, whatever the Demo's timetable says.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';

/// The class joined on request of the fixed set, and the one of the Saturday before.
const classOnRequestId = 'demo-session-inversions', classOnRequestLastWeekId = 'demo-session-inversions-w1';
const classOnRequestName = 'Advanced inversions', classOnRequestPlaces = 6;

/// Days from [today] to the Saturday of the class on request: the next one at least two days ahead.
int classOnRequestDay(DateTime today) {
  final ahead = (DateTime.saturday - today.weekday) % 7;
  return ahead < 2 ? ahead + 7 : ahead;
}

/// The class called off for its people.
const classCalledOffId = 'demo-session-barre-4';

/// A book on the clock [now] with those classes put in, and each state of a booking once for whoever reads theirs.
DemoSessionBooking classBook(DateTime Function() now, {int Function(String serviceId)? priceOf}) =>
    ClassBook(now, priceOf: priceOf);

/// That book, for a test that answers one of its acts another way.
class ClassBook extends DemoSessionBooking {
  ClassBook(super.now, {int Function(String serviceId)? priceOf}) : super(priceOf: priceOf) {
    _putClasses(this, priceOf);
  }

  /// Who has their classes already.
  final _have = <String>{};

  /// Gives [memberId] each state once, the first time they are asked about.
  void _gives(String memberId) {
    if (!_have.add(memberId)) return;
    for (final h in _held) {
      had(memberId, h);
    }
  }

  @override
  List<CalendarItem> calendarOf(String memberId) {
    _gives(memberId);
    return super.calendarOf(memberId);
  }

  @override
  List<MySessionItem> mineOf(String memberId, {required String workspaceId, required String workspaceName}) {
    _gives(memberId);
    return super.mineOf(memberId, workspaceId: workspaceId, workspaceName: workspaceName);
  }

  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) {
    _gives(memberId);
    return super.bookingsOf(workspaceId, memberId);
  }

  @override
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) {
    _gives(memberId);
    return super.book(workspaceId, requestId: requestId, sessionId: sessionId, memberId: memberId);
  }
}

DemoHeldClass _has(String id, SessionBookingState state, {int? position, bool late = false}) =>
    (sessionId: 'demo-session-$id', state: state, position: position, late: late);

final _held = [
  _has('yoga-2', SessionBookingState.booked),
  _has('pilates-3', SessionBookingState.waiting, position: 1),
  _has('pilates-5', SessionBookingState.booked),
  _has('barre-4', SessionBookingState.cancelled),
  _has('yoga-1', SessionBookingState.cancelled, late: true),
];

/// Puts the fixed classes into [book], each priced by [priceOf].
void _putClasses(DemoSessionBooking book, int Function(String serviceId)? priceOf) {
  final day = demoDateOf(book.now());
  DateTime at(int d, int hour, [int minute = 0]) => demoAt(day.year, day.month, day.day + d, hour, minute);
  const lumiere = (room: 'Studio Lumière', practitionerId: 'demo-practitioner-ines');
  const cabine = (room: 'Cabine 2', practitionerId: 'demo-practitioner-tom');
  void put(String id, String name, DateTime start, ({String room, String practitionerId}) where, int capacity, int taken,
      {int waiting = 0, String level = ''}) {
    final service = 'demo-service-${name.toLowerCase().replaceAll(' ', '-')}';
    book.put(BookableSession(
      id: 'demo-session-$id', serviceName: name, serviceId: service, startsAt: start,
      endsAt: start.add(const Duration(hours: 1)), capacity: capacity, taken: taken, waiting: waiting,
      roomName: where.room, practitionerId: where.practitionerId, level: level, priced: (priceOf?.call(service) ?? 0) > 0,
      join: name == classOnRequestName ? SessionJoinMode.request : null,
    ));
  }

  for (var d = 1; d <= 14; d++) {
    put('yoga-$d', 'Yoga flow', at(d, 9), lumiere, 12, 4 + d % 5, level: 'All levels');
    put('pilates-$d', 'Pilates', at(d, 18), cabine, 6, 6, waiting: d % 3, level: 'Intermediate');
    if (d.isEven) put('barre-$d', 'Barre', at(d, 12, 30), lumiere, 8, 2, level: 'Beginner');
  }
  const studioA = (room: 'Studio A', practitionerId: 'demo-studio-dalia');
  final back = (day.weekday - DateTime.saturday) % 7;
  put('inversions', classOnRequestName, at(classOnRequestDay(day), 11, 30), studioA, classOnRequestPlaces, 1, level: 'Advanced');
  put('inversions-w1', classOnRequestName, at(-(back == 0 ? 7 : back), 11, 30), studioA, classOnRequestPlaces, 0,
      level: 'Advanced');
  book.calledOff.add(classCalledOffId);
}
