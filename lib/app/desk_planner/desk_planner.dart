// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner at the desk, without a widget: which board `/calendar` shows, and the week and the
// columns a planner's address names. The planner lives at the place calendar's address; its parameters are its own
// (`board`, `cols`; a session will be `session`), so a link never opens a booking's pane on a session or the reverse.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../features/calendar/providers/calendar_view_request.dart' show CalendarAddressWords;
import '../../features/sessions/domain/session_plan.dart';

/// The address' parameters: the board, the week's day and the columns -- apart from a booking's (`res`, `member`).
const _board = 'board';
const _day = 'day';
const _view = 'view';
const _mode = 'mode';
const _cols = 'cols';
const _col = 'col';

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

enum PlannerView { day, week, month, agenda }

/// The planner's address: `/calendar?board=sessions&day=2026-12-07&cols=rooms`.
class DeskPlannerAddress {
  const DeskPlannerAddress({
    required this.day,
    this.view = PlannerView.week,
    this.explicitWeek = false,
    this.columns = PlanColumnSource.rooms,
    this.focus,
    this.projects = false,
    this.alerts = false,
  });

  /// The business's alerts in place of the board; [view], [day] and the columns stay those to come back to.
  final bool alerts;

  /// #5012 -- the projects' dated work in place of the rooms or the practitioners (`cols=projects`).
  final bool projects;

  /// #4837 -- the column the week shows (`all`, or one column's word); null: all of them when they fit, else the first.
  final String? focus;

  final PlannerView view;

  /// Old unqualified links open a day on phones and a week at the desk.
  final bool explicitWeek;

  static const String path = '/calendar';

  /// The day the week is anchored on (date-only).
  final DateTime day;
  final PlanColumnSource columns;

  /// The address [query] names; anything missing or malformed reads as the default (the week of [today], by room).
  factory DeskPlannerAddress.parse(Map<String, String> query, {required DateTime today}) => DeskPlannerAddress(
    explicitWeek: query[_view] == 'week',
    view: PlannerView.values.where((v) => v.name == query[_view]).firstOrNull ?? PlannerView.week,
    day: _dayOf(query[_day]) ?? today,
    columns: PlanColumnSource.of(query[_cols]),
    focus: query[_col],
    projects: query[_cols] == 'projects',
    alerts: query[_mode] == CalendarAddressWords.alerts || query[_view] == CalendarAddressWords.alerts,
  );

  static DateTime? _dayOf(String? text) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text ?? '');
    if (m == null) return null;
    final (y, mo, d) = (int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
    final day = DateTime(y, mo, d);
    return day.year == y && day.month == mo && day.day == d ? day : null;
  }

  /// A change of [columns] (rooms or practitioners) lets go of the column kept.
  /// A change of [columns] lets go of the projects; [projects] chooses them.
  /// Any change is one of the board, so it leaves the alerts unless [alerts] asks for them.
  DeskPlannerAddress copyWith({
    PlannerView? view,
    DateTime? day,
    PlanColumnSource? columns,
    String? Function()? focus,
    bool? projects,
    bool alerts = false,
  }) =>
      DeskPlannerAddress(
        alerts: alerts,
        view: view ?? this.view,
        explicitWeek: view == PlannerView.week || (view == null && explicitWeek),
        day: day ?? this.day,
        columns: columns ?? this.columns,
        focus: focus != null ? focus() : (columns == null || columns == this.columns ? this.focus : null),
        projects: projects ?? (columns == null && this.projects),
      );

  /// The address as a location of the app.
  String get location => Uri(
    path: path,
    queryParameters: {
      _board: CalendarBoard.sessions.wire,
      _day: isoDay(day),
      if (view != PlannerView.week || explicitWeek) 'view': view.name,
      if (projects) _cols: 'projects' else if (columns != PlanColumnSource.rooms) _cols: columns.wire,
      _col: ?focus,
      if (alerts) _mode: CalendarAddressWords.alerts,
    },
  ).toString();
}

/// Validates the shared calendar day before handing it to the attendance page.
DateTime? plannerDayOf(String? text) => DeskPlannerAddress._dayOf(text);

/// The location of [board] at the desk.
String calendarBoardLocation(CalendarBoard board, {Map<String, String> query = const {}}) =>
    Uri(path: DeskPlannerAddress.path, queryParameters: {
      _board: board.wire,
      if (DeskPlannerAddress._dayOf(query[_day]) case final day?) _day: isoDay(day),
      if (board == CalendarBoard.sessions && query[_mode] == 'agenda')
        'view': 'agenda'
      else if (board == CalendarBoard.places && query[_view] == 'agenda')
        'mode': 'agenda'
      else if (query[_view] == 'day' || query[_view] == 'month')
        'view': query[_view],
    }).toString();
