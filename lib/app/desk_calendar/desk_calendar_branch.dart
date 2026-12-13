// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3626 (desk M7) — the Calendar branch at the desk. From the expanded window
// class (the navigation stands beside the page), and while the calendar hub is
// on, `/calendar` is the desk calendar: a week, a day and a month that use the
// monitor, the booking beside them. Below it, or with the hub off, the branch
// is the phone's, unchanged (`CalendarBranch`).
//
// It lives with the app's composition: it joins the calendar, reservations and
// plan features without adding a coupling between them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/adaptive/window_class.dart';
import '../../features/calendar/presentation/screens/calendar_branch.dart';
import '../../features/projects/presentation/project_button.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_planner/desk_planner.dart';
import '../desk_planner/desk_planner_page.dart';
import '../desk_planner/planner_day_page.dart';
import '../resource_agenda/resource_agenda.dart';
import 'desk_calendar_page.dart';

class DeskCalendarBranch extends ConsumerWidget {
  const DeskCalendarBranch({this.query = const {}, super.key});

  /// The address' query: the board, the view, the day and the open booking or week.
  final Map<String, String> query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    final desk = features.contains(WorkspaceFeature.calendarHub) &&
        WindowClass.of(context).atLeast(WindowClass.expanded);
    // #3863 — the desk's grids are places down the side: a business
    // without places keeps the calendar it has on every window.
    // #3636 — a business planning sessions has the planner, to whoever may
    // manage its services; with places too, a switch chooses the board.
    final boards = calendarBoardsOf(
      places: features.contains(WorkspaceFeature.placeBooking),
      sessions: features.contains(WorkspaceFeature.sessions) &&
          ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageServices),
    );
    // #3636 -- on a phone the planner is its day as a list, at its own address
    if (!desk && boards.contains(CalendarBoard.sessions) && CalendarBoard.named(query) == CalendarBoard.sessions) {
      return PlannerDayPage(query: query);
    }
    if (!desk || boards.isEmpty) return const CalendarBranch(projectsFor: projectButtonFor, agendaFor: resourceAgendaFor);
    final board = CalendarBoard.of(query, boards);
    final boardSwitch = boards.length > 1 ? CalendarBoardSwitch(board: board, query: query) : null;
    return switch (board) {
      CalendarBoard.places => DeskCalendarPage(query: query, boardSwitch: boardSwitch),
      CalendarBoard.sessions => DeskPlannerPage(query: query, boardSwitch: boardSwitch),
    };
  }
}
