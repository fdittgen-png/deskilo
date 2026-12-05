// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- the entries of the person's main activities (main_activities.dart), the section that opens the menu: each
// is the entry its page already has, so it is selected, named and placed as it is elsewhere.
import 'package:flutter/material.dart';

import '../../core/navigation/routes.dart';
import 'main_activities.dart';
import 'shell_destinations.dart';
import 'shell_drawer_entries.dart';
import 'shell_sales_entries.dart';
import 'shell_session_entries.dart';

export 'main_activities.dart' show MainActivityLead;

/// The main activities' entries.
extension MainActivityEntries on DrawerEntries {
  /// The entries of this person's main activities, in their role's order, taken from [destinations] and the groups'
  /// pages; an activity whose entry is not offered is left out. [lead] is what the business puts first.
  List<DrawerEntry> mainActivityEntries(
    List<DrawerEntry> destinations, {
    MainActivityLead lead = MainActivityLead.none,
  }) {
    final overview = DrawerEntry(
      'drawer-nav-overview',
      Icons.space_dashboard_outlined,
      l10n.overviewTitle,
      () => go(Routes.workspaceOverview, push: false),
      route: Routes.workspaceOverview,
    );
    final offered = {
      for (final e in [
        overview,
        ...sessionPages(),
        ...salesPages(),
        ...destinations,
      ])
        e.key: e,
    };
    return [
      for (final a in mainActivitiesFor(features, permissions, lead: lead))
        ?offered[switch (a) {
          MainActivity.overview => 'drawer-nav-overview',
          MainActivity.reserve => 'drawer-reserve',
          MainActivity.calendar => 'drawer-tab-${ShellBranch.calendar}',
          MainActivity.classes =>
            classesOpenTimetable(permissions)
                ? 'drawer-session-timetable'
                : 'drawer-nav-classes',
          MainActivity.till => 'drawer-till',
        }],
    ];
  }
}
