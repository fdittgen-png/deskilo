// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's sessions (demo_session_seed.dart) say about the rest of the Demo, in no type of the sessions' own:
// #3636 the dates of its timetable somebody booked, #3641 what a business has set up of its sessions, and #4352 whom
// Studio Brighton's engagements name -- Dalia the member she is (an employee), Emil the supplier his own studio is (an
// independent contractor). And the seed's times and counts: when its roster's classes began and how many next free
// times a refusal names; where the reference business's classes are held and its booking deadlines.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:meta/meta.dart' show visibleForTesting;

import '../../time/calendar_days.dart';
import '../demo_clock.dart' show demoDateOf;
import 'demo_practice_sessions_seed.dart' show DemoAppointmentBooked;
import 'demo_session_seed.dart'
    show demoSessionPractitioners, demoSessionProducts, demoSessionRooms, demoSessionRosters, demoSessionTimetable;
import 'demo_studio_course.dart' show demoStudioCourseDates, demoStudioCourseEntryId;

/// #3636 -- the dates of the Demo's timetable somebody booked: next week's Thursday class. A published change to that
/// class keeps that date as it was, and the planner names it after Publish (1131).
Map<String, Set<DateTime>> demoSessionBooked(DateTime today) => {
  'demo-timetable-yoga-thursday': {
    DateTime(today.year, today.month, today.day - today.weekday + DateTime.thursday + DateTime.daysPerWeek),
  },
  // two people are in Studio Brighton's course, on each of its evenings
  demoStudioCourseEntryId: demoStudioCourseDates(today),
};

/// #3641 -- what the Demo business [workspaceId] has set up of its sessions, as `workspace_setup_status` reads it:
/// who gives them with their hours, a room, the weekly timetable and the passes it sells.
Map<String, bool> demoSessionSetupEvidence(String workspaceId, DateTime today) => {
  'session_practitioners': (demoSessionPractitioners[workspaceId] ?? const []).any(
    (p) => !p.retired && p.hours.isNotEmpty,
  ),
  'session_rooms': (demoSessionRooms[workspaceId] ?? const []).any((r) => !r.retired),
  // #4690 a class room that is a place of the floor plan: Studio Lumière is the Studio office
  'shared_room': (demoSessionRooms[workspaceId] ?? const []).any((r) => !r.retired && r.place != null),
  'session_timetable': (demoSessionTimetable(today)[workspaceId] ?? const []).any((e) => !e.retired),
  'session_passes': (demoSessionProducts[workspaceId] ?? const []).any((p) => p.active),
};

/// #4352 -- the member Dalia is in Studio Brighton, whom her engagement as an employee names.
const demoStudioDaliaMemberId = 'brighton-teacher-dalia';

/// The member Emil is in Studio Brighton: who reserves the Treatment room for his own clients.
const demoStudioEmilMemberId = 'brighton-teacher-emil';

/// The clock Studio Brighton keeps.
const demoStudioZone = 'Europe/London';

/// The clock the reference business keeps.
const demoReferenceZone = 'Europe/Paris';

/// The day of [instant] on that clock.
DateTime demoReferenceDateOf(DateTime instant) => demoDateOf(instant);

/// The timetable's entry for the one date the class of the roster [rosterId] is held on.
String demoTodayEntryId(String rosterId) => rosterId.replaceFirst('demo-roster-session-', 'demo-timetable-today-');

/// Studio Brighton's two rooms: where its classes are given, and where Emil gives his massages.
const demoStudioARoomId = 'demo-studio-room-a';
const demoTreatmentRoomId = 'demo-studio-room-treatment';

/// #4352 -- the supplier Emil's own studio is, whom his engagement as an independent contractor names.
const demoStudioEmilSupplier = Supplier(
  id: 'demo-studio-supplier-emil',
  number: '1',
  name: 'Emil Brandt Pilates',
  contact: 'Emil Brandt',
  city: 'Hove',
);

/// The supplier Dalia's own coaching business is, whom her engagement as an independent contractor for the private
/// lessons names: she is employed for the classes and contracted for the lessons.
const demoStudioDaliaSupplier = Supplier(
  id: 'demo-studio-supplier-dalia',
  number: '2',
  name: 'Dalia Okafor Coaching',
  contact: 'Dalia Okafor',
  city: 'Brighton',
);

/// The supplier Tom's own studio is, whom his engagement in the reference business names.
const demoReferenceTomSupplier = Supplier(
  id: 'demo-supplier-tom',
  number: '90',
  name: 'Tom Vidal Pilates',
  contact: 'Tom Vidal',
  city: 'Pézenas',
);

/// #5348 -- the customer Studio Brighton's appointments are booked for: its regular, Ellie Hughes.
@visibleForTesting
const demoBrightonCustomerId = 'brighton-customer-hughes';

/// #5348 -- Studio Brighton's appointments of next Wednesday, one after the other, as (request id, service,
/// practitioner, hour): Dalia's two lessons with Emil's lesson between them, then Emil's massage.
const demoBrightonAppointmentsBooked = [
  ('brighton-dalia-lesson-early', 'demo-studio-private-lesson', 'demo-studio-dalia', 9),
  ('brighton-emil-lesson', 'demo-studio-private-lesson', 'demo-studio-emil', 10),
  ('brighton-dalia-lesson-late', 'demo-studio-private-lesson', 'demo-studio-dalia', 11),
  ('brighton-emil-massage', 'demo-studio-deep-tissue', 'demo-studio-emil', 12),
];

/// The same with their day, seen at [now], all for Ellie Hughes: the desk is refused handing Emil's massage to Dalia (she
/// does not give it), and hands her his lesson at 10:00, between her two.
List<DemoAppointmentBooked> demoBrightonStartsWith(DateTime now) {
  final today = demoDateOf(now);
  final day = addCalendarDays(today, 1 + (DateTime.wednesday - today.weekday - 1) % DateTime.daysPerWeek);
  return [
    for (final (id, serviceId, practitionerId, hour) in demoBrightonAppointmentsBooked)
      (
        id: id,
        serviceId: serviceId,
        practitionerId: practitionerId,
        day: day,
        minute: hour * 60,
        memberId: demoBrightonCustomerId,
      ),
  ];
}

/// The Demo roster's class started this long ago; its first person arrived this much before it.
const demoRosterUnderWay = Duration(minutes: 30);
const demoRosterArrivedEarly = Duration(minutes: 5);
/// The closed class started this long before now: it ended, and its attendance closed, before the class under way
const demoRosterClosedAgo = Duration(hours: 3);

/// The Friday of the week after [today]'s, whose Yoga Flow class Studio Brighton moves to the Saturday morning.
DateTime demoStudioMovedFriday(DateTime today) =>
    DateTime(today.year, today.month, today.day - today.weekday + DateTime.friday + DateTime.daysPerWeek);

/// The Saturday after it, whose morning takes that class.
DateTime demoStudioMovedSaturday(DateTime today) =>
    DateTime(today.year, today.month, today.day - today.weekday + DateTime.saturday + DateTime.daysPerWeek);

/// How many next free times a refusal names (as 1176's session_next_free_times is asked for).
const demoNextFreeCount = 5;

/// Hours before a class its booking is cancelled in time (the default of `sessions.cancel_deadline_hours`).
const demoSessionCancelHours = 12;

/// #3634 -- minutes before a class a person may check in from the app (the default of
/// `sessions.self_check_in_minutes`, 1097).
const demoSelfCheckInMinutes = 15;

/// The badge the Demo's door treats as unknown, and the one it treats as revoked: both are refused as the server
/// refuses them, so a visitor can see the door's refusal.
@visibleForTesting
const demoDoorUnknownBadge = 'bad-badge';
@visibleForTesting
const demoDoorRevokedBadge = 'revoked-badge';

/// Who holds [badgeToken] at the Demo's door: nobody for the two refusal badges, and Jade, booked into the class under
/// way, for any other code, so the first code a visitor types checks somebody in (as any code at the place kiosk is the
/// Demo's member).
String? demoDoorHolder(String badgeToken) => switch (badgeToken) {
  demoDoorUnknownBadge || demoDoorRevokedBadge => null,
  _ => 'demo-roster-member-jade',
};

/// The names of the people on the Demo's rosters, by their roster member id. The Demo's member names carry them, so the
/// wall tablet's door greets the person it checks in by name, as the roster names them.
Map<String, String> get demoRosterMemberNames => {
  // who is on a roster does not depend on the day, only when its classes are: any day reads the same people
  for (final s in demoSessionRosters(DateTime(2000)).sessions)
    for (final p in s.places) p.memberId: p.person,
};
