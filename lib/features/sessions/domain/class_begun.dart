// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When a class has begun, and what is told of one that a change of the timetable leaves as it is for that reason. The
// server decides; the calendar, the forms and the Demo ask the same question here.

/// Whether a class that starts at [startsAt] has begun by [now]; the one that starts this minute has.
bool hasBegun(DateTime startsAt, DateTime now) => !startsAt.isAfter(now);

/// Why a change of the timetable leaves a class as it is.
enum BegunReason {
  /// The class has begun: it was given as it stands.
  hasBegun('has_begun'),

  /// The class is still to come, or none was made yet, and the hour the change gives it is over.
  hourOver('hour_over');

  const BegunReason(this.wire);

  /// The word of the server.
  final String wire;

  /// The reason the server names [wire]; one this app does not know is told as a class that has begun.
  static BegunReason of(String wire) => values.firstWhere((reason) => reason.wire == wire, orElse: () => hasBegun);
}

/// A class a publication left as it was, or did not make ([sessionId] null), and why.
typedef BegunClass = ({String? sessionId, String serviceId, DateTime startsAt, BegunReason reason});
