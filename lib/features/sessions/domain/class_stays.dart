// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a change of the timetable leaves as they are: one that has begun was given as it stands, and one still to
// come does not go to an hour that is over. None is made for such an hour either. The server decides
// (session_generate's "begun"); the planner foretells it from the classes of the day, so that it is said before anything
// is saved.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// Why a class stays as it is although the timetable says something else.
enum StaysReason {
  hasBegun('has_begun'),
  hourOver('hour_over');

  const StaysReason(this._wire);

  final String _wire;

  static StaysReason of(String? wire) => wire == hourOver._wire ? hourOver : hasBegun;
}

/// A class that stays, with the hour it keeps. [sessionId] is null where none is made, [startsAt] then being the hour that
/// is over; [serviceId] is empty where the answer is about one entry and does not name it.
typedef ClassStays = ({String? sessionId, String serviceId, DateTime startsAt, StaysReason reason});

/// The classes an [answer] of the server names as staying; none from a server that does not say it.
List<ClassStays> classesStayingIn(JsonReader answer) => [
  for (final one in answer.list('begun').map((b) => JsonReader.of(b, context: 'begun')))
    (
      sessionId: one.stringOrNull('session_id'),
      serviceId: one.stringOr('service_id'),
      startsAt: one.dateTime('starts_at'),
      reason: StaysReason.of(one.stringOrNull('reason')),
    ),
];
