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
import 'dart:async';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/adaptive/window_class.dart';
import '../../features/calendar/presentation/screens/calendar_branch.dart';
import '../../features/calendar/providers/calendar_view_request.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_planner/desk_planner.dart';
import '../desk_planner/desk_planner_page.dart';
import '../desk_planner/planner_day_page.dart';
import '../projects_calendar.dart';
import '../resource_agenda/resource_agenda.dart';
import 'desk_calendar_page.dart';

/// The Calendar branch: chooses the board a business shows, and leads to its
/// alerts from every one of them, keeping what was open for the way back.
class DeskCalendarBranch extends ConsumerStatefulWidget {
  const DeskCalendarBranch({this.query = const {}, super.key});

  /// The address' query: the board, the view, the day and the open booking or week.
  final Map<String, String> query;

  @override
  ConsumerState<DeskCalendarBranch> createState() => _DeskCalendarBranchState();
}

class _DeskCalendarBranchState extends ConsumerState<DeskCalendarBranch> {
  /// The last address of a board, which the alerts' own address does not carry.
  Map<String, String> _before = const {};

  /// The business [_before] was open in.
  String? _workspaceId;

  /// Whether the address itself names the alerts.
  bool get _addressed => hubViewOfAddress(widget.query)?.alerts ?? false;

  @override
  void initState() {
    super.initState();
    if (!_addressed) _before = widget.query;
  }

  @override
  void didUpdateWidget(DeskCalendarBranch oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only an address that changed: one left standing while the business
    // changed is still the other business's.
    if (!_addressed && !mapEquals(widget.query, oldWidget.query)) _before = widget.query;
  }

  /// Forgets the board of another business: its day and its booking say
  /// nothing in [workspaceId].
  void _enter(String? workspaceId) {
    if (workspaceId == null || workspaceId == _workspaceId) return;
    if (_workspaceId != null) _before = const {};
    _workspaceId = workspaceId;
  }

  /// The query to show: the address', or, while the alerts are asked for, the
  /// board open before with the alerts in its place.
  Map<String, String> _shown({required bool alertsOffered, required bool requested}) {
    if (!alertsOffered || !(_addressed || requested)) return widget.query;
    return {
      ..._before,
      // The address names the alerts as a view or a mode; here they are a
      // mode, so that the view stays the board's.
      for (final MapEntry(:key, :value) in widget.query.entries)
        if (value != CalendarAddressWords.alerts) key: value,
      CalendarAddressWords.mode: CalendarAddressWords.alerts,
    };
  }

  /// Takes the request for the alerts once, off the build frame, and names
  /// them in the address unless it does already. The phone's hub takes its own.
  void _takeRequest(Map<String, String> shown) => scheduleMicrotask(() {
    if (!mounted || !ref.read(calendarAlertsRequestProvider)) return;
    ref.read(calendarAlertsRequestProvider.notifier).consume();
    final offered = ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.eventsTab);
    if (offered && !_addressed) context.go(Uri(path: DeskPlannerAddress.path, queryParameters: shown).toString());
  });

  @override
  Widget build(BuildContext context) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    final requested = ref.watch(calendarAlertsRequestProvider);
    _enter(ref.watch(currentWorkspaceProvider.select((w) => w.value?.id)));
    final query = _shown(alertsOffered: features.contains(WorkspaceFeature.eventsTab), requested: requested);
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
      if (requested) _takeRequest(query);
      return PlannerDayPage(query: query);
    }
    if (!desk || boards.isEmpty) return const CalendarBranch(agendaFor: resourceAgendaFor, projects: projectsOnCalendar);
    if (requested) _takeRequest(query);
    final board = CalendarBoard.of(query, boards);
    final boardSwitch = boards.length > 1 ? CalendarBoardSwitch(board: board, query: query) : null;
    return switch (board) {
      CalendarBoard.places => DeskCalendarPage(query: query, boardSwitch: boardSwitch),
      CalendarBoard.sessions => DeskPlannerPage(query: query, boardSwitch: boardSwitch),
    };
  }
}
