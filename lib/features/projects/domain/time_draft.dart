// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timer of a member: what it measured and was not saved yet, and the rules it keeps. Nothing here ticks: how long
// something took is what lies between two moments.
import '../../../core/time/business_calendar.dart';
import '../../../core/time/workspace_calendar.dart';
import 'member_time.dart';
import 'project_dates.dart';

/// Work that was timed: it runs, or it waits to be saved.
class TimeDraft {
  const TimeDraft({required this.id, required this.start, this.stop, this.project, this.label = '', this.refusal});

  /// The id its time is filed under, so the server has it once however often it is sent.
  final String id;

  /// When it began and when it ended, in UTC; no end while it runs.
  final DateTime start;
  final DateTime? stop;

  /// The project it was for; null while none is chosen.
  final String? project;

  /// What was done; empty while nothing is said.
  final String label;

  /// Why the server did not take it at the last try, in the words the person read.
  final String? refusal;

  /// How long it has run at [now]; nothing where the clock of the device was set back since.
  Duration ranFor(DateTime now) => now.isBefore(start) ? Duration.zero : now.difference(start);

  /// How long it took: whole minutes, rounded to the nearest, and never less than one.
  int get minutes {
    final took = ranFor(stop ?? start).inMilliseconds / Duration.millisecondsPerMinute;
    return took < 1 ? 1 : took.round();
  }

  /// Whether nobody knows how long it took: the clock of the device was set back while it ran.
  bool get lengthUnknown => stop?.isBefore(start) ?? false;

  /// When it was done, as its time says it: on the day it began by the clock of the business, [calendar].
  MemberTimeSpan span(WorkspaceCalendar? calendar) =>
      (day: projectDay(businessDayOf(calendar, start)), at: start, minutes: minutes);

  /// The draft with its project, its words and its end as given. What the server refused is not said of the new values.
  TimeDraft _with({required String? project, required String label, required DateTime? stop}) =>
      TimeDraft(id: id, start: start, stop: stop, project: project, label: label);
}

/// The timer of one person in one business on this device: the draft that runs, and those that wait to be saved.
class TimeDrafts {
  const TimeDrafts({this.running, this.unsaved = const []});

  /// The one that runs; there is never a second.
  final TimeDraft? running;

  /// Those that ended and that the server does not have yet, the last one first.
  final List<TimeDraft> unsaved;

  /// Starts the draft [id] at [now]. One that runs ends at that moment and waits to be saved.
  TimeDrafts start(String id, DateTime now, {String? project, String label = ''}) => TimeDrafts(
    running: TimeDraft(id: id, start: now.toUtc(), project: project, label: label),
    unsaved: stop(now).unsaved,
  );

  /// Ends the one that runs at [now]; the same where none does.
  TimeDrafts stop(DateTime now) => switch (running) {
    null => this,
    final ran => TimeDrafts(
      unsaved: [
        ran._with(project: ran.project, label: ran.label, stop: now.toUtc()),
        ...unsaved,
      ],
    ),
  };

  /// Says for which [project] the draft [id] was and what was done.
  TimeDrafts describe(String id, {required String? project, required String label}) =>
      _change(id, (d) => d._with(project: project, label: label.trim(), stop: d.stop));

  /// Keeps on the draft [id] that the server did not take it, in the [words] the person read.
  TimeDrafts refused(String id, String words) => _change(
    id,
    (d) => TimeDraft(id: d.id, start: d.start, stop: d.stop, project: d.project, label: d.label, refusal: words),
  );

  /// Takes the words of the server off the draft [id]: what it missed is there now.
  TimeDrafts unrefused(String id) =>
      _change(id, (d) => d._with(project: d.project, label: d.label, stop: d.stop));

  /// Takes out the drafts [ids] that wait: the server has them, or the person discarded them. The one that runs stays.
  TimeDrafts without(Set<String> ids) => unsaved.any((d) => ids.contains(d.id))
      ? TimeDrafts(
          running: running,
          unsaved: [
            for (final d in unsaved)
              if (!ids.contains(d.id)) d,
          ],
        )
      : this;

  /// The drafts with [change] made to the one called [id]; the same where there is none.
  TimeDrafts _change(String id, TimeDraft Function(TimeDraft draft) change) {
    final ran = running;
    if (ran?.id != id && !unsaved.any((d) => d.id == id)) return this;
    return TimeDrafts(
      running: ran != null && ran.id == id ? change(ran) : ran,
      unsaved: [
        for (final d in unsaved)
          if (d.id == id) change(d) else d,
      ],
    );
  }
}
