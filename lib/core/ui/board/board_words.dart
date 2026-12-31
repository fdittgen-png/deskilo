// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the boards say, in the app's language and in the reader's own formats of a date and a time.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../l10n/app_localizations.dart';
import '../../i18n/app_format.dart';
import '../../i18n/format_controller.dart';
import '../../l10n/closure_reason_words.dart';
import '../../l10n/context_l10n.dart';
import 'board_zones.dart' show BoardDay;

class AppBoardWords extends BoardWords {
  const AppBoardWords(this.l10n, this.format, super.dates);

  /// On a business's page: its formats.
  static BoardWords of(BuildContext context) =>
      AppBoardWords(context.l10n, appFormatOf(context), MaterialLocalizations.of(context));

  /// On a person's own page: theirs.
  static BoardWords personal(BuildContext context) =>
      AppBoardWords(context.l10n, personalFormatOf(context), MaterialLocalizations.of(context));

  final AppLocalizations l10n;
  final AppFormat format;

  @override
  String get today => l10n.calendarToday;
  @override
  String get earlier => l10n.calendarPrevious;
  @override
  String get later => l10n.calendarNext;
  @override
  String get allDay => l10n.boardAllDay;
  @override
  String get free => l10n.legendFree;
  @override
  String get waiting => l10n.boardWaiting;
  @override
  String get cancelled => l10n.boardCancelled;
  @override
  String get nothing => l10n.meCalendarEmpty;
  @override
  String closedOn(String reason) => reason.isEmpty ? l10n.calendarClosedDay : l10n.calendarClosedDayReason(closureReasonText(l10n, reason));
  @override
  String nextOn(Day day) => l10n.boardNextOn(this.day(day));
  @override
  String get view => l10n.calendarDeskViewLabel;
  @override
  String get undo => l10n.shortcutUndo;
  @override
  String get redo => l10n.shortcutRedo;
  @override
  String get moveEarlier => l10n.boardMoveEarlier;
  @override
  String get moveLater => l10n.boardMoveLater;
  @override
  String get makeLonger => l10n.boardMakeLonger;
  @override
  String get makeShorter => l10n.boardMakeShorter;
  @override
  String get remove => l10n.boardRemove;
  @override
  String get zoomIn => l10n.calendarDeskZoomIn;
  @override
  String get zoomOut => l10n.calendarDeskZoomOut;

  @override
  String told(ChangeKind kind, String where) => switch (kind) {
    ChangeKind.create => l10n.boardAdded(where),
    ChangeKind.move || ChangeKind.resize => l10n.boardNow(where),
    ChangeKind.remove => l10n.boardRemoved,
  };

  @override
  String items(int count) => l10n.boardItems(count);

  @override
  String get chart => l10n.boardPlanChart;
  @override
  String get done => l10n.boardPlanDone;
  @override
  String get critical => l10n.boardPlanCritical;
  @override
  String get spare => l10n.boardPlanSpare;
  @override
  String get deadline => l10n.boardPlanDeadline;
  @override
  String get promised => l10n.boardPlanPromised;
  @override
  String ends(Day day) => l10n.boardPlanEnds(this.day(day));
  @override
  String endMoves(int days) => days < 0 ? l10n.boardPlanEarlier(-days) : l10n.boardPlanLater(days);
  @override
  String toDeadline(int days) => days < 0 ? l10n.boardPlanAfterDeadline(-days) : l10n.boardPlanBeforeDeadline(days);
  @override
  String startsAfter(String titles) => l10n.boardPlanStartsAfter(titles);
  @override
  String slack(int days) => l10n.boardPlanSlack(days);
  @override
  String circle(String titles) => l10n.boardPlanCircle(titles);

  @override
  String period(BoardPeriod period) => switch (period) {
    BoardPeriod.day => l10n.calendarDay,
    BoardPeriod.threeDays => l10n.boardThreeDays,
    BoardPeriod.week => l10n.calendarViewWeek,
    BoardPeriod.month => l10n.reserveMonthView,
  };

  @override
  String form(BoardForm form) => switch (form) {
    BoardForm.times => l10n.boardFormTimes,
    BoardForm.resources => l10n.boardFormResources,
    BoardForm.list => l10n.boardFormList,
  };

  @override
  String issue(BoardIssue issue, String? words) => switch (issue) {
    BoardIssue.notAllowed => words ?? l10n.boardNotAllowed,
    BoardIssue.closed => l10n.boardClosed,
    BoardIssue.taken => words == null ? l10n.boardTaken : l10n.boardTakenBy(words),
    BoardIssue.tooShort => l10n.boardTooShort,
    BoardIssue.past => l10n.boardPast,
    BoardIssue.circle => l10n.boardCircle,
    BoardIssue.other => words ?? l10n.boardNotPossible,
  };

  @override
  String time(int minute) => format.wallTime(DateTime(1970, 1, 1, 0, minute));

  @override
  String weekday(Day day, {bool narrow = false}) =>
      narrow ? super.weekday(day, narrow: true) : _date(DateShape.weekday, day);

  @override
  String day(Day day) => _date(DateShape.weekdayMonthDay, day);

  @override
  String month(Day day) => _date(DateShape.monthYear, day);

  @override
  String range(DayRange range) => range.length == 1
      ? day(range.first)
      : '${_date(DateShape.monthDay, range.first)} – ${_date(DateShape.date, range.last)}';

  String _date(DateShape shape, Day day) => format.dates(shape).format(day.date);
}

/// On a week that stands for every week: its days have a name and no date.
class EveryWeekWords extends AppBoardWords {
  const EveryWeekWords(super.l10n, super.format, super.dates);

  @override
  String dayNumber(Day day) => '';

  @override
  String day(Day day) => _date(DateShape.weekdayLong, day);

  @override
  String range(DayRange range) => range.length == 1 ? day(range.first) : '${day(range.first)} – ${day(range.last)}';
}
