// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a walk of the Demo looks for, by service and by position among the coming dates of the Demo's timetable.
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart' show demoStudioZone;
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show demoClassPrices, demoRosterPasses;
import 'package:deskilo/core/demo/seed/demo_studio_leaders.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:timezone/timezone.dart' as tz;

/// The session of the reference business's class [serviceId] at [position] among its coming dates.
String demoClassId(String serviceId, int position) =>
    demoComingClasses(demoDateOf(demoSeedNow), serviceId)[position].sessionId;

/// The class the person of the Demo has booked, waits for first, was given from the list, had called off, and cancelled
/// late.
final demoBookedClass = demoClassBooked(demoDateOf(demoSeedNow)).sessionId;
final demoWaitedClass = demoClassWaitedFor(demoDateOf(demoSeedNow)).sessionId;
final demoGivenClass = demoClassGiven(demoDateOf(demoSeedNow)).sessionId;
final demoCalledOffClass = demoClassCalledOff(demoDateOf(demoSeedNow)).sessionId;
final demoLateClass = demoClassCancelledLate(demoDateOf(demoSeedNow)).sessionId;

/// A full class, and one with places nobody of the Demo's walks has yet.
final demoFullClass = demoClassId(demoPilatesId, 0);
final demoFreeClass = demoClassId(demoBarreId, 0);

/// The start of its next date seen on [today]: the first Thursday after it, on the studio's clock.
DateTime demoStudioLedClassStart(DateTime today) {
  final ahead = (DateTime.thursday - today.weekday - 1) % DateTime.daysPerWeek + 1;
  return tz.TZDateTime(
    workspaceLocationOf(demoStudioZone),
    today.year,
    today.month,
    today.day + ahead,
    demoStudioThursdayMat.startMinute ~/ Duration.minutesPerHour,
    demoStudioThursdayMat.startMinute % Duration.minutesPerHour,
  ).toUtc();
}

/// The session of the timetable that date is, seen on [today].
String demoStudioLedClassId(DateTime today) {
  final at = tz.TZDateTime.from(demoStudioLedClassStart(today), workspaceLocationOf(demoStudioZone));
  final day = DateTime.utc(at.year, at.month, at.day).toIso8601String().substring(0, 10);
  return 'demo-studio-$demoStudioPilatesMatId-${DateTime.thursday}@$day';
}

/// A new book for the business whose money is [owner], with the courses it starts with, on the clock [now] when it is given.
DemoSessionBooking demoBookOf(DemoMoney owner, [DateTime Function()? now]) =>
    DemoClassWeek(owner, demoClassesOf(owner).workspaceId, clock: now).book;

/// The prices and the passes behind the places of the Demo's rosters of today, for whoever is settled there.
InMemoryPlacePayments demoRosterPayments() => InMemoryPlacePayments(
  currency: 'EUR',
  prices: {
    'demo-roster-session-yoga': demoClassPrices[demoYogaFlowId]!,
    'demo-roster-session-pilates': demoClassPrices[demoPilatesId]!,
    'demo-roster-session-barre': demoClassPrices[demoBarreId]!,
    'demo-roster-session-stretch': 1500,
  },
  passes: demoRosterPasses,
);
