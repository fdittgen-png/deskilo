// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner at the desk, without a widget: which board `/calendar` shows, and the week and the
// columns a planner's address names. The planner lives at the place calendar's address; its parameters are its own
// (`board`, `cols`; a session will be `session`), so a link never opens a booking's pane on a session or the reverse.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../features/sessions/domain/session_plan.dart';

/// The address' parameters: the board, the week's day and the columns -- apart from a booking's (`res`, `member`).
const _board = 'board';
const _day = 'day';
const _cols = 'cols';

/// What `/calendar` shows at the desk: the places booked, or the sessions planned.
enum CalendarBoard {
  places('places'),
  sessions('sessions');

  const CalendarBoard(this.wire);

  final String wire;

  /// The board [query] names outright, or null.
  static CalendarBoard? named(Map<String, String> query) => values.where((b) => b.wire == query[_board]).firstOrNull;

  /// The board [query] names; [offered] are those the business has, the first of them by default.
  static CalendarBoard of(Map<String, String> query, List<CalendarBoard> offered) {
    final named = CalendarBoard.named(query);
    return named != null && offered.contains(named) ? named : offered.first;
  }
}

/// The boards a business has at the desk: places while it books them, sessions while it plans them.
List<CalendarBoard> calendarBoardsOf({required bool places, required bool sessions}) => [
  if (places) CalendarBoard.places,
  if (sessions) CalendarBoard.sessions,
];

/// The planner's address: `/calendar?board=sessions&day=2026-12-07&cols=rooms`.
enum PlannerView { day, week, month, agenda }

class DeskPlannerAddress {
  final PlannerView view;
  const DeskPlannerAddress({required this.day, this.view = PlannerView.week, this.columns = PlanColumnSource.rooms});

  static const String path = '/calendar';

  /// The day the week is anchored on (date-only).
  final DateTime day;
  final PlanColumnSource columns;

  /// The address [query] names; anything missing or malformed reads as the default (the week of [today], by room).
  factory DeskPlannerAddress.parse(Map<String, String> query, {required DateTime today}) => DeskPlannerAddress(
    view: PlannerView.values.where((v) => v.name == query['view']).firstOrNull ?? PlannerView.week,
    day: _dayOf(query[_day]) ?? today,
    columns: PlanColumnSource.of(query[_cols]),
  );

  static DateTime? _dayOf(String? text) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text ?? '');
    if (m == null) return null;
    final (y, mo, d) = (int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
    final day = DateTime(y, mo, d);
    return day.year == y && day.month == mo && day.day == d ? day : null;
  }

  DeskPlannerAddress copyWith({PlannerView? view, DateTime? day, PlanColumnSource? columns}) =>
      DeskPlannerAddress(view: view ?? this.view, day: day ?? this.day, columns: columns ?? this.columns);

  /// The address as a location of the app.
  String get location => Uri(
    path: path,
    queryParameters: {
      _board: CalendarBoard.sessions.wire,
      _day: isoDay(day),
      if (view != PlannerView.week) 'view': view.name,
      if (columns != PlanColumnSource.rooms) _cols: columns.wire,
    },
  ).toString();
}

/// The location of [board] at the desk.
String calendarBoardLocation(CalendarBoard board, {Map<String, String> query = const {}}) =>
    Uri(path: DeskPlannerAddress.path, queryParameters: {
      _board: board.wire,
      if (DeskPlannerAddress._dayOf(query[_day]) case final day?) _day: isoDay(day),
      if (query['view'] == 'day' || query['view'] == 'month') 'view': query['view']!,
    }).toString();
