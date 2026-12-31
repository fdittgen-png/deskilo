// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

/// Every word and every date a board shows. Dates follow the app's [MaterialLocalizations]; the words are English until
/// the host overrides them with its own.
class BoardWords {
  const BoardWords(this.dates);

  final MaterialLocalizations dates;

  String get today => 'Today';
  String get earlier => 'Earlier';
  String get later => 'Later';
  String get allDay => 'All day';
  String get free => 'Free';
  String get waiting => 'Waiting for a decision';
  String get cancelled => 'Cancelled';
  String get nothing => 'Nothing in these days';

  /// Of a day that is closed; [reason] is empty where none was given.
  String closedOn(String reason) => reason.isEmpty ? 'Closed' : 'Closed: $reason';
  String nextOn(Day day) => 'Next: ${this.day(day)}';
  String get view => 'View';
  String get undo => 'Undo';
  String get redo => 'Redo';
  String get moveEarlier => 'Move earlier';
  String get moveLater => 'Move later';
  String get makeLonger => 'Make longer';
  String get makeShorter => 'Make shorter';
  String get remove => 'Remove';
  String get zoomIn => 'Zoom in';
  String get zoomOut => 'Zoom out';

  String more(int count) => '+$count';

  /// What was done; [where] names the new place and time.
  String told(ChangeKind kind, String where) => switch (kind) {
    ChangeKind.create => 'Added: $where',
    ChangeKind.move || ChangeKind.resize => 'Now $where',
    ChangeKind.remove => 'Removed',
  };
  String items(int count) => count == 1 ? '1 entry' : '$count entries';

  // a project
  String get chart => 'Chart';
  String get done => 'Done';
  String get critical => 'Decides the end date';
  String get spare => 'Days to spare';
  String get deadline => 'Deadline';
  String get promised => 'First promised';
  String ends(Day day) => 'Ends ${this.day(day)}';
  String endMoves(int days) => '${_days(days)} ${days < 0 ? 'earlier' : 'later'}';
  String toDeadline(int days) => '${_days(days)} ${days < 0 ? 'after' : 'before'} the deadline';
  String startsAfter(String titles) => 'Starts after $titles';
  String slack(int days) => '${_days(days)} to spare';
  String circle(String titles) => 'These wait for one another: $titles';

  static String _days(int days) => days.abs() == 1 ? '1 day' : '${days.abs()} days';

  String period(BoardPeriod period) => switch (period) {
    BoardPeriod.day => 'Day',
    BoardPeriod.threeDays => '3 days',
    BoardPeriod.week => 'Week',
    BoardPeriod.month => 'Month',
  };

  String form(BoardForm form) => switch (form) {
    BoardForm.times => 'Calendar',
    BoardForm.resources => 'By place',
    BoardForm.list => 'List',
  };

  /// Why a change does not fit; [words] are the host's, or name what is in the way.
  String issue(BoardIssue issue, String? words) => switch (issue) {
    BoardIssue.notAllowed => 'You cannot change this',
    BoardIssue.closed => 'Closed at this time',
    BoardIssue.taken => words == null ? 'Taken at this time' : 'Taken: $words',
    BoardIssue.tooShort => 'Too short',
    BoardIssue.past => 'This time is over',
    BoardIssue.circle => 'They would wait for each other',
    BoardIssue.other => words ?? 'Not possible',
  };

  /// `09:30`; 1440 is the midnight that ends the day.
  String time(int minute) =>
      dates.formatTimeOfDay(TimeOfDay(hour: minute ~/ 60 % 24, minute: minute % 60), alwaysUse24HourFormat: true);

  /// `09:30–11:00`, or `09:30` for a moment.
  String times(MinuteSpan span) => span.from == span.to ? time(span.from) : '${time(span.from)}–${time(span.to)}';

  /// The day and the times of [placement], or its days.
  String placement(Placement placement, BoardZone zone) {
    final days = daysOf(placement.start, placement.end, zone);
    if (placement.allDay) return range(days);
    final (:from, :to) = wallTimes(placement, zone);
    return days.length == 1
        ? '${day(days.first)}, ${times((from: from, to: to))}'
        : '${day(days.first)} ${time(from)} – ${day(zone.wallOf(placement.end).day)} ${time(to % minutesPerDay)}';
  }

  /// `Tue`, or one letter where there is no room for more.
  String weekday(Day day, {bool narrow = false}) => narrow
      ? dates.narrowWeekdays[day.weekday % 7]
      : _letters.stringMatch(this.day(day)) ?? weekday(day, narrow: true);

  /// The number of [day] beside its weekday; empty on a board whose days stand for every such weekday.
  String dayNumber(Day day) => '${day.dayOfMonth}';

  /// `Tue, Feb 3`.
  String day(Day day) => dates.formatMediumDate(_date(day));

  String month(Day day) => dates.formatMonthYear(_date(day));

  String range(DayRange range) => range.length == 1
      ? day(range.first)
      : '${dates.formatShortMonthDay(_date(range.first))} – '
            '${dates.formatShortDate(_date(range.last))}';

  /// The weekday stands first in a medium date wherever dates begin with a word.
  static final _letters = RegExp(r'^\p{L}+\.?', unicode: true);

  static DateTime _date(Day day) => DateTime(day.year, day.month, day.dayOfMonth);
}

/// The words, the clock and the present moment of the boards below it. A host mounts one above its pages.
class BoardScope extends InheritedWidget {
  const BoardScope({
    required super.child,
    this.words,
    this.zone = const UtcZone(),
    this.now = DateTime.now,
    this.pickDay,
    super.key,
  });

  /// Null for the English ones.
  final BoardWords Function(BuildContext context)? words;
  final BoardZone zone;
  final DateTime Function() now;

  /// Asks a person for a day, from the one shown: the host's own calendar, with its week and its way to open a window
  /// once. Null where it has none; then the days of a board are read and not pressed.
  final Future<Day?> Function(BuildContext context, Day from)? pickDay;

  static BoardScope? _of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BoardScope>();

  static BoardWords wordsOf(BuildContext context) =>
      _of(context)?.words?.call(context) ?? BoardWords(MaterialLocalizations.of(context));

  static BoardZone zoneOf(BuildContext context) => _of(context)?.zone ?? const UtcZone();

  static DateTime nowOf(BuildContext context) => (_of(context)?.now ?? DateTime.now)();

  static Future<Day?> Function(BuildContext context, Day from)? pickDayOf(BuildContext context) => _of(context)?.pickDay;

  static Day todayOf(BuildContext context) => zoneOf(context).wallOf(nowOf(context)).day;

  @override
  bool updateShouldNotify(BoardScope oldWidget) =>
      oldWidget.words != words || oldWidget.zone != zone || oldWidget.now != now || oldWidget.pickDay != pickDay;
}

/// The words of the scope for [placement].
String placementWords(BuildContext context, Placement placement) =>
    BoardScope.wordsOf(context).placement(placement, BoardScope.zoneOf(context));

/// Where [change] puts its item: the day and the times, after the name of its row in [resources] where that is another one.
String whereWords<T>(BuildContext context, BoardChange<T> change, List<BoardResource> resources) {
  final after = change.after;
  if (after == null) return '';
  final to = change.changesResource ? resources.where((row) => row.id == after.resourceId).firstOrNull : null;
  return [?to?.title, placementWords(context, after)].join(', ');
}
