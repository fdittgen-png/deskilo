// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The date and time of a test business: real time, or a moment its owner chose. The server decides; this is what it answers.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/time/zone_database.dart';

/// Why no date can be chosen for a business.
enum ClockRefusal {
  real, wasReal, switchedOff, liveTse;

  /// The reason in the words of the server; one it does not know yet reads as a real business.
  static ClockRefusal? of(String? word) => switch (word) {
    null => null,
    'was_real' => wasReal,
    'switched_off' => switchedOff,
    'live_tse' => liveTse,
    _ => real,
  };
}

/// What became of a job of a day.
enum ClockOutcome {
  done, failed, takenBack;

  /// The result in the words of the server; one it does not know yet counts as failed, so that somebody looks.
  static ClockOutcome of(String word) => switch (word) { 'done' => done, 'taken_back' => takenBack, _ => failed };
}

/// Why a day of a chosen date could not be finished.
typedef StoppedDay = ({String day, String job, String? code});

/// The clock of one business as the server told it.
class WorkspaceClock {
  const WorkspaceClock({
    required this.workspaceId,
    required this.revision,
    required this.timezone,
    required this.now,
    required this.realNow,
    this.chosenAt,
    this.runs = false,
    this.daysLeft = 0,
    this.stopped,
    this.staysTest = false,
    this.mayChange = false,
    this.refusal,
  });

  /// Reads the answer of workspace_clock_v1.
  factory WorkspaceClock.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'workspace_clock_v1');
    final stopped = r.objectOrNull('stopped');
    return WorkspaceClock(
      workspaceId: r.string('workspace_id'),
      revision: r.integer('revision'),
      timezone: r.string('time_zone'),
      now: DateTime.parse(r.string('now')),
      realNow: DateTime.parse(r.string('real_now')),
      chosenAt: switch (r.stringOrNull('chosen_at')) { null => null, final at => DateTime.parse(at) },
      runs: r.isTrue('runs'),
      daysLeft: r.integer('days_left'),
      stopped: stopped == null ? null : (day: stopped.string('day'), job: stopped.string('job'), code: stopped.stringOrNull('code')),
      staysTest: r.isTrue('stays_test'),
      mayChange: r.isTrue('may_change'),
      refusal: ClockRefusal.of(r.stringOrNull('refusal')),
    );
  }

  final String workspaceId;

  /// Counts the changes; 0 before the first. A change and a form say which one they were made with.
  final int revision;
  final String timezone;

  /// The moment the business stands on, and the real one at the same instant.
  final DateTime now, realNow;

  /// The moment somebody chose; null: real time.
  final DateTime? chosenAt;

  /// The date runs on at normal speed once it is reached.
  final bool runs;

  /// Days whose jobs wait to be run before the chosen date is reached.
  final int daysLeft;
  final StoppedDay? stopped;

  /// The business had a chosen date once, so it can never become a real one.
  final bool staysTest;

  /// Whether the person who asks may choose the date.
  final bool mayChange;

  /// Why no date can be chosen here; null when one can.
  final ClockRefusal? refusal;

  /// Whether a chosen date is in force.
  bool get dated => chosenAt != null;

  /// The local date and time an [instant] has in this business.
  DateTime wall(DateTime instant) {
    loadTimeZones();
    return tz.TZDateTime.from(instant, tz.getLocation(timezone));
  }
}

/// One job of one day a chosen date went through.
class ClockDayJob {
  const ClockDayJob({required this.day, required this.job, required this.startedAt, required this.outcome, this.made, this.code, this.counts = true});

  final String day, job;

  /// When it ran in real time.
  final DateTime startedAt;

  final ClockOutcome outcome;

  /// How many documents or lines it made.
  final int? made;
  final String? code;

  /// False: the day was run again later, or the date went back before it.
  final bool counts;
}

/// One change of the date, in real time.
typedef ClockChange = ({DateTime changedAt, DateTime? before, DateTime? after});

/// What happened to the date of a business: the days with their jobs, and who changed it when, newest first.
class ClockHistory {
  const ClockHistory({this.days = const [], this.changes = const []});

  /// Reads the answer of workspace_clock_days_v1.
  factory ClockHistory.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'workspace_clock_days_v1');
    DateTime? at(String? text) => text == null ? null : DateTime.parse(text);
    return ClockHistory(
      days: r.objects('days', (d) =>
          ClockDayJob(
            day: d.string('day'), job: d.string('job'), startedAt: DateTime.parse(d.string('started_at')), outcome: ClockOutcome.of(d.string('outcome')),
            made: d.intOrNull('made'), code: d.stringOrNull('code'), counts: d.isTrue('counts'),
          )),
      changes: r.objects('changes', (c) =>
          (changedAt: DateTime.parse(c.string('changed_at')), before: at(c.stringOrNull('chosen_before')), after: at(c.stringOrNull('chosen_after')))),
    );
  }

  final List<ClockDayJob> days;
  final List<ClockChange> changes;
}

/// Which of two equal local times is meant on the night the clocks go back.
enum ClockHour { first, second }

/// Reads and changes the date of a test business.
abstract interface class WorkspaceClockRepository {
  /// The clock of a business, for everybody in it.
  Future<WorkspaceClock> read(String workspaceId);

  /// The days, jobs and changes, for who may choose the date.
  Future<ClockHistory> history(String workspaceId);

  /// Chooses the [local] date and time of the business. [revision] is the one that was shown.
  Future<WorkspaceClock> choose(String workspaceId, DateTime local, {required int revision, bool runs, ClockHour? hour});

  /// Runs the next day that waits, or tries a stopped one again.
  Future<WorkspaceClock> runDay(String workspaceId);

  /// Gives the business real time again.
  Future<WorkspaceClock> reset(String workspaceId, {required int revision});
}
