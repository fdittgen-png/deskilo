// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- the studio group's entries: the week planner (#3636), the timetable, the rooms, the practitioners and the passes the staff keep, each
// for whoever may use its page, in a business that gives classes and appointments.
// Each asks what its route asks (route_access.dart, session_routes.dart), so the entry, the link and the page agree.
import 'package:flutter/material.dart';

import '../../core/navigation/routes.dart';
import '../../features/sessions/domain/studio_pages.dart' show mayReadDeskCustomers;
import '../../features/sessions/presentation/session_my_rooms_screen.dart' show sessionMyRoomsTitle;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../desk_planner/desk_planner.dart';
import 'shell_drawer_entries.dart';

/// The studio group's entries.
extension SessionEntries on DrawerEntries {
  List<DrawerEntry> sessionPages() {
    if (!features.contains(WorkspaceFeature.sessions)) return const [];
    final staff = may(WorkspacePermission.manageServices);
    final reservesOwn = features.contains(WorkspaceFeature.sessionRoomReservations) && may(WorkspacePermission.reserveRooms);
    final invoicesHire = features.contains(WorkspaceFeature.sessionRoomHire) && may(WorkspacePermission.issueInvoices);
    DrawerEntry page(String key, IconData icon, String label, String route) =>
        DrawerEntry(key, icon, label, () => go(route), route: route);
    return [
      // #3635 -- the roster of the day, for whoever may read rosters (the instructors, not only the planners)
      if (may(WorkspacePermission.viewRoster))
        page('drawer-session-roster', Icons.fact_check_outlined, l10n.sessionRosterTitle, Routes.sessionRoster),
      // the rooms a practitioner holds, also for one who reads no roster, and the rooms hired for whoever invoices them
      if (reservesOwn || invoicesHire)
        page(
          'drawer-session-my-rooms',
          Icons.meeting_room_outlined,
          sessionMyRoomsTitle(l10n, reservesOwn: reservesOwn, invoices: invoicesHire),
          Routes.sessionMyRooms,
        ),
      // the studio's customers, for the desk and for a practitioner: the server scopes whom and what each reads
      if (mayReadDeskCustomers(permissions))
        page('drawer-session-customers', Icons.people_alt_outlined, l10n.deskCustomersTitle, Routes.sessionCustomers),
      if (staff) ...[
        // #3636 -- the week planner, at the calendar's address
        if (features.contains(WorkspaceFeature.calendarTab))
          page(
            'drawer-session-planner',
            Icons.calendar_view_week_outlined,
            l10n.sessionPlannerTitle,
            calendarBoardLocation(CalendarBoard.sessions),
          ),
        page(
          'drawer-session-timetable',
          Icons.view_week_outlined,
          l10n.sessionTimetableTitle,
          Routes.sessionTimetable,
        ),
        page(
          'drawer-session-rooms',
          Icons.meeting_room_outlined,
          l10n.sessionRoomsTitle,
          Routes.sessionRooms,
        ),
        page(
          'drawer-session-practitioners',
          Icons.badge_outlined,
          l10n.sessionPractitionersTitle,
          Routes.sessionPractitioners,
        ),
        if (features.contains(WorkspaceFeature.sessionPasses))
          page(
            'drawer-session-products',
            Icons.card_membership_outlined,
            l10n.sessionProductsTitle,
            Routes.sessionProducts,
          ),
      ],
    ];
  }
}
