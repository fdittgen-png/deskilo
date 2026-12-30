// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A member's own time on the projects whose team names them: what they recorded and how far it is, the events that are
// theirs, and the rules a new time has to keep. No price, no customer and nobody else's work is known here.
import '../../../core/text/text_limits.dart';
import 'project_booking.dart';

/// How far a time a member recorded is.
enum MemberTimeState {
  /// It waits for somebody entitled to decide.
  awaiting,

  /// It counts for nothing yet: it was declined, expired or taken back, and is theirs to correct.
  returned,

  /// It counts for the project.
  posted,

  /// A server of a later version says something this app does not know.
  unknown,
}

/// A project whose team names the member.
class MemberProject {
  const MemberProject({
    required this.id,
    required this.title,
    required this.starts,
    this.ends,
    this.closedOn,
    this.rated = true,
  });

  final String id, title;

  /// The first and the last day, `yyyy-mm-dd`; no last day for an open end.
  final String starts;
  final String? ends;

  /// The day it was closed; null while it takes work.
  final String? closedOn;

  /// Whether the member has a rate there; without one their time is recorded as not billable.
  final bool rated;

  /// Whether it takes time still.
  bool get open => closedOn == null;

  /// Whether [day], `yyyy-mm-dd`, lies in the project.
  bool holds(String day) => day.compareTo(starts) >= 0 && (ends == null || day.compareTo(ends!) <= 0);
}

/// When something is done and how long it takes: its day, `yyyy-mm-dd`, the moment it begins where an hour was chosen, and its
/// minutes.
typedef MemberTimeSpan = ({String day, DateTime? at, int minutes});

/// A time the member recorded.
class MemberTime {
  const MemberTime({
    required this.id,
    required this.project,
    required this.day,
    required this.minutes,
    required this.label,
    required this.state,
    this.atTime,
    this.reason,
  });

  final String id, project, day, label;
  final int minutes;
  final DateTime? atTime;
  final MemberTimeState state;

  /// Why it was declined, in the words of who declined it.
  final String? reason;

  /// When the work was done.
  MemberTimeSpan get span => (day: day, at: atTime, minutes: minutes);
}

/// An event of a project the member is to do.
class MemberTask {
  const MemberTask({
    required this.id,
    required this.project,
    required this.day,
    required this.minutes,
    required this.label,
    this.atTime,
    this.doneOn,
    this.booking,
    this.removable = false,
    this.place,
  });

  final String id, project, day, label;
  final int minutes;
  final DateTime? atTime;

  /// Where it takes place, as it was typed; null where nobody said it.
  final String? place;

  /// The day it was done; null while it is open.
  final String? doneOn;

  /// The booking of a place it was made of; null for an event without one.
  final ProjectBooking? booking;

  /// Whether the member may take it out: they made it of their own booking.
  final bool removable;

  /// When it takes place.
  MemberTimeSpan get span => (day: day, at: atTime, minutes: minutes);
}

/// What a member sees of the projects of a business.
class MemberTimeBook {
  const MemberTimeBook({this.projects = const [], this.times = const [], this.tasks = const []});

  final List<MemberProject> projects;
  final List<MemberTime> times;
  final List<MemberTask> tasks;

  /// The projects that take time.
  List<MemberProject> get open => [
    for (final p in projects)
      if (p.open) p,
  ];

  /// The project [id]; null for one the member is no longer on.
  MemberProject? project(String? id) => projects.where((p) => p.id == id).firstOrNull;

  /// The member's time, the newest day first and on one day the latest hour first.
  List<MemberTime> get newestFirst => [...times]..sort((a, b) => _byTime(b.day, b.atTime, a.day, a.atTime));

  /// The member's events in the order of their days, those that are done last.
  List<MemberTask> get openFirst => [...tasks]
    ..sort(
      (a, b) => switch ((a.doneOn != null, b.doneOn != null)) {
        (false, true) => -1,
        (true, false) => 1,
        _ => _byTime(a.day, a.atTime, b.day, b.atTime),
      },
    );

  /// Compares a day and its hour with another; one without an hour comes first.
  static int _byTime(String day, DateTime? at, String otherDay, DateTime? otherAt) => switch (day.compareTo(otherDay)) {
    0 => (at?.millisecondsSinceEpoch ?? 0).compareTo(otherAt?.millisecondsSinceEpoch ?? 0),
    final days => days,
  };
}

/// A time as the form files it, under [id].
class MemberTimeDraft {
  const MemberTimeDraft({
    required this.id,
    required this.project,
    required this.day,
    required this.minutes,
    required this.label,
    this.atTime,
  });

  final String id, project, day, label;
  final int minutes;
  final DateTime? atTime;
}

/// The minutes of [times] that count: what waits for a decision or came back is in no total.
int memberMinutesPosted(Iterable<MemberTime> times) =>
    times.where((t) => t.state == MemberTimeState.posted).fold(0, (sum, t) => sum + t.minutes);

/// What a member says of their time.
enum MemberTimeField { project, day, atTime, minutes, label }

/// What is wrong with one of the [MemberTimeField]s. The server refuses the same by the name in [wire]; what only the app can
/// see before it asks has none.
enum MemberTimeProblem {
  missing('missing'),

  /// What was typed is no length of time.
  unread('not_positive'),
  tooLarge('too_large'),
  tooLong('too_long'),
  inFuture('in_future'),
  outsideProject('outside_project'),
  closed('closed'),

  /// The hour does not exist on that day: the clocks change over it.
  noSuchHour(null);

  const MemberTimeProblem(this.wire);

  final String? wire;

  /// The problem the server calls [wire]; null for one this app does not know.
  static MemberTimeProblem? of(String wire) => values.where((p) => p.wire == wire).firstOrNull;
}

/// The longest time one entry of a member holds, a whole day: the server's own bound.
const _mostMinutes = 1440;

/// What a form holds, as the rules look at it: [lastDay] is the day the work ended on by the business's clock where an hour
/// was chosen, and [hourExists] says whether that hour is on the clock of the day.
typedef MemberTimeInput = ({
  MemberProject? project,
  String day,
  bool hourExists,
  String? lastDay,
  String minutesText,
  int? minutes,
  String label,
});

/// What is wrong with [input] on the day [today] of the business, by field; empty when it may be sent.
Map<MemberTimeField, MemberTimeProblem> memberTimeProblems(MemberTimeInput input, {required String today}) {
  final project = input.project, minutes = input.minutes, words = input.label.trim();
  final day = switch (project) {
    _ when input.day.compareTo(today) > 0 => MemberTimeProblem.inFuture,
    final p? when !p.holds(input.day) || !p.holds(input.lastDay ?? input.day) => MemberTimeProblem.outsideProject,
    _ => null,
  };
  final length = switch (minutes) {
    _ when input.minutesText.trim().isEmpty => MemberTimeProblem.missing,
    null => MemberTimeProblem.unread,
    > _mostMinutes => MemberTimeProblem.tooLarge,
    _ => null,
  };
  return {
    if (project == null)
      MemberTimeField.project: MemberTimeProblem.missing
    else if (!project.open)
      MemberTimeField.project: MemberTimeProblem.closed,
    MemberTimeField.day: ?day,
    if (!input.hourExists) MemberTimeField.atTime: MemberTimeProblem.noSuchHour,
    MemberTimeField.minutes: ?length,
    if (words.isEmpty)
      MemberTimeField.label: MemberTimeProblem.missing
    else if (words.length > TextLimits.projectTimeWords)
      MemberTimeField.label: MemberTimeProblem.tooLong,
  };
}
