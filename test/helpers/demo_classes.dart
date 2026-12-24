// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a walk of the Demo looks for, by service and by position among the coming dates of the Demo's timetable.
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart';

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
