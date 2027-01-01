// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What people booked of the Demo's classes, by service and by position among its coming dates, never by a day number: the
// timetable (demo_session_seed.dart) says when a class is, this file says who is in it. Each person the visitor may look
// as has every state once, from the start; the business called one class off.
import 'package:meta/meta.dart' show visibleForTesting;

import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../demo_space_ids.dart';
import 'demo_course_features.dart';
import 'demo_session_seed.dart';
import 'demo_two_records_seed.dart' show demoTwiceAtDeskId;

/// The classes the reference business offers beside its Yoga, by the ids of its catalogue.
const demoYogaFlowId = 'demo-service-yoga-flow',
    demoPilatesId = 'demo-service-pilates',
    demoBarreId = 'demo-service-barre',
    demoStretchingId = 'demo-service-stretching';

/// Studio Brighton's class joined on request.
const demoInversionsServiceId = 'demo-service-advanced-inversions';

/// For whom a class is meant, by its service.
const demoClassLevels = {
  demoYogaFlowId: 'All levels',
  demoPilatesId: 'Intermediate',
  demoBarreId: 'Beginner',
  demoInversionsServiceId: 'Advanced',
};

/// A coming date of a class: its session, as the walk of the timetable names it, its entry and its times.
typedef DemoClassDate = ({String sessionId, String entryId, DateTime date, DateTime startsAt, DateTime endsAt});

/// How far ahead people have booked, in days.
const _bookedAhead = 14;

/// The dates of [serviceId] in the business [workspaceId] after [today], for the two weeks people booked, in order; a date
/// moved or called off since keeps its position. A class held on one date only is not counted.
@visibleForTesting
List<DemoClassDate> demoComingClasses(DateTime today, String serviceId, {String workspaceId = demoFirstSpaceId}) {
  final zone = workspaceLocationOf(workspaceId == demoStudioSpaceId ? demoStudioZone : demoReferenceZone);
  return [
    for (final e in demoSessionTimetable(today)[workspaceId] ?? const <TimetableEntry>[])
      if (e.serviceId == serviceId && e.validUntil == null)
        for (final o in occurrencesOf(
          e.draft,
          location: zone,
          from: DateTime(today.year, today.month, today.day + 1),
          until: DateTime(today.year, today.month, today.day + _bookedAhead),
        ))
          (
            sessionId: demoSessionIdOf(e.id, o.recurrenceDate),
            entryId: e.id,
            date: o.recurrenceDate,
            startsAt: o.startsAt.toUtc(),
            endsAt: o.startsAt.add(Duration(minutes: e.durationMinutes)).toUtc(),
          ),
  ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
}

/// The id the walk of the timetable gives the date [date] of the entry [entryId].
String demoSessionIdOf(String entryId, DateTime date) => '$entryId@${date.toIso8601String().substring(0, 10)}';

/// The coming date of a class of the reference business in each state of the person's bookings.
DemoClassDate demoClassCancelledLate(DateTime today) => demoComingClasses(today, demoYogaFlowId)[0];
DemoClassDate demoClassBooked(DateTime today) => demoComingClasses(today, demoYogaFlowId)[1];
DemoClassDate demoClassToReplace(DateTime today) => demoComingClasses(today, demoYogaFlowId)[2];
@visibleForTesting
DemoClassDate demoClassWaitedFor(DateTime today) => demoComingClasses(today, demoPilatesId)[2];
DemoClassDate demoClassGiven(DateTime today) => demoComingClasses(today, demoPilatesId)[4];
DemoClassDate demoClassCalledOff(DateTime today) => demoComingClasses(today, demoBarreId)[1];

/// A booking somebody has when the Demo starts.
typedef DemoHeldClass = ({String sessionId, SessionBookingState state, int? position, bool late});

/// The people of the cast whom the visitor may look as, by member id: each has their own classes from the start.
const demoPeopleWithClasses = ['member-1', 'member-2', 'member-3'];

/// Each state once, for one of [demoPeopleWithClasses] in the business [workspaceId], who waits at [waitsAt] in the list
/// of the class that is full: only the reference business knows them.
List<DemoHeldClass> demoHeldClasses(String workspaceId, DateTime today, {required int waitsAt}) =>
    workspaceId != demoFirstSpaceId
    ? const []
    : [
        (sessionId: demoClassBooked(today).sessionId, state: SessionBookingState.booked, position: null, late: false),
        (
          sessionId: demoClassWaitedFor(today).sessionId,
          state: SessionBookingState.waiting, position: waitsAt, late: false,
        ),
        // given to them from the waiting list when someone cancelled
        (sessionId: demoClassGiven(today).sessionId, state: SessionBookingState.booked, position: null, late: false),
        // cancelled when the business called the class off
        (
          sessionId: demoClassCalledOff(today).sessionId,
          state: SessionBookingState.cancelled, position: null, late: false,
        ),
        (
          sessionId: demoClassCancelledLate(today).sessionId,
          state: SessionBookingState.cancelled, position: null, late: true,
        ),
      ];

/// Who else has booked a class of the business [workspaceId] under their own name when the Demo starts, by member id: the
/// person who stands twice there has one with the record of the desk. The place is one of those [demoClassPlaces] counts.
Map<String, DemoClassDate> demoBookedByName(String workspaceId, DateTime today) =>
    workspaceId != demoFirstSpaceId ? const {} : {demoTwiceAtDeskId: demoComingClasses(today, demoYogaFlowId)[4]};

/// The places taken and the people waiting when the Demo starts, by session, in the business [workspaceId] at [now].
Map<String, ({int taken, int waiting})> demoClassPlaces(String workspaceId, DateTime today, DateTime now) {
  if (workspaceId == demoStudioSpaceId) {
    final next = demoInversionsNext(today);
    return {next.sessionId: (taken: 1, waiting: 0)};
  }
  if (workspaceId != demoFirstSpaceId) return const {};
  final waited = demoClassWaitedFor(today).sessionId;
  return {
    for (final (n, c) in demoComingClasses(today, demoYogaFlowId).indexed)
      c.sessionId: (taken: 4 + (n + 1) % 5, waiting: 0),
    for (final (n, c) in demoComingClasses(today, demoPilatesId).indexed)
      // full, and the people of the Demo wait for one of them
      c.sessionId: (taken: 6, waiting: c.sessionId == waited ? demoPeopleWithClasses.length : (n + 1) % 3),
    for (final c in demoComingClasses(today, demoBarreId)) c.sessionId: (taken: 2, waiting: 0),
    for (final MapEntry(key: entry, value: dates) in demoSessionBooked(today).entries)
      for (final d in dates) demoSessionIdOf(entry, d): (taken: 1, waiting: 0),
    for (final MapEntry(:key, :value) in demoTodayPlaces(now).entries)
      key: (taken: value.length, waiting: 0),
  };
}

/// The next class on request a request sent now may still ask for: requests close a day before it.
@visibleForTesting
DemoClassDate demoInversionsNext(DateTime today) =>
    demoComingClasses(today, demoInversionsServiceId, workspaceId: demoStudioSpaceId)
        .firstWhere((c) => !c.date.isBefore(DateTime(today.year, today.month, today.day + 2)));

/// Who takes the places the Demo counts, for the rosters of the classes to come: their names, by member id.
const demoClassRegulars = {
  'demo-regular-alice': 'Alice Morin',
  'demo-regular-bastien': 'Bastien Leroy',
  'demo-regular-chloe': 'Chloé Faure',
  'demo-regular-david': 'David Noël',
  'demo-regular-elsa': 'Elsa Blanc',
  'demo-regular-fabien': 'Fabien Roche',
  'demo-regular-gaelle': 'Gaëlle Petit',
  'demo-regular-hana': 'Hana Sato',
};

/// The people of today's classes, by session, from the rosters of the day of [now].
Map<String, List<RosterPlace>> demoTodayPlaces(DateTime now, {String currency = 'EUR'}) => {
  for (final s in demoSessionRosters(now, currency: currency).sessions)
    if (demoTodayClassId(s.sessionId, s.startsAt) case final id) id: s.places,
};

/// The session of today's classes each use of a pass paid for, by the use's id.
Map<String, String> demoTodayUses(DateTime now) {
  final starts = {for (final s in demoSessionRosters(now).sessions) s.sessionId: s.startsAt};
  return {
    for (final MapEntry(key: use, value: roster) in demoRosterUses.entries)
      if (starts[roster] case final at?) use: demoTodayClassId(roster, at),
  };
}

/// The session of the timetable the roster [rosterId], which starts at [startsAt], is of.
String demoTodayClassId(String rosterId, DateTime startsAt) =>
    demoSessionIdOf(demoTodayEntryId(rosterId), demoReferenceDateOf(startsAt));
