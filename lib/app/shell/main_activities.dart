// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- the person's main activities, the section that opens the menu: what they do every day, first, in the order
// their role works in. An activity shows when its feature is on and the person holds what its page asks, never because
// of the kind of business, so a change of kind or of an unrelated flag neither hides nor moves it.
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';

/// One main activity.
enum MainActivity {
  /// The business at a glance.
  overview,

  /// Booking a place on the plan.
  reserve,

  /// The calendar.
  calendar,

  /// The classes: the timetable the staff keep, or the classes a member books.
  classes,

  /// The till.
  till,
}

/// How a person works, read from what they may do: the owner or an administrator runs the business, the staff serve
/// others, a member serves themselves.
enum _MenuRole { member, staff, owner }

/// The role [permissions] give.
_MenuRole _menuRoleOf(Set<WorkspacePermission> permissions) {
  if (permissions.contains(WorkspacePermission.workspaceSettings) ||
      permissions.contains(WorkspacePermission.manageMembers)) {
    return _MenuRole.owner;
  }
  const serving = {
    WorkspacePermission.manageReservations,
    WorkspacePermission.issueInvoices,
    WorkspacePermission.manageServices,
    WorkspacePermission.operateKiosk,
  };
  return permissions.any(serving.contains) ? _MenuRole.staff : _MenuRole.member;
}

/// The order each role takes its activities in: a member books, then looks at the calendar; the staff plan from the
/// calendar, book for others and sell; the owner starts from the overview, then works as the staff do.
const _orderOf = {
  _MenuRole.member: [
    MainActivity.reserve,
    MainActivity.calendar,
    MainActivity.classes,
  ],
  _MenuRole.staff: [
    MainActivity.calendar,
    MainActivity.reserve,
    MainActivity.classes,
    MainActivity.till,
  ],
  _MenuRole.owner: [
    MainActivity.overview,
    MainActivity.calendar,
    MainActivity.reserve,
    MainActivity.classes,
    MainActivity.till,
  ],
};

/// The main activities of a person holding [permissions] in a business with [features] on, in their role's order:
/// each one only while its feature is on and its page is open to them.
List<MainActivity> mainActivitiesFor(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) {
  final role = _menuRoleOf(permissions);
  bool on(WorkspaceFeature f) => features.contains(f);
  bool may(WorkspacePermission p) => permissions.contains(p);
  bool offered(MainActivity a) => switch (a) {
    MainActivity.overview => on(WorkspaceFeature.workspaceOverview),
    MainActivity.reserve =>
      on(WorkspaceFeature.placeBooking) &&
          may(WorkspacePermission.makeReservations),
    MainActivity.calendar =>
      on(WorkspaceFeature.calendarTab) && may(WorkspacePermission.viewCalendar),
    MainActivity.classes =>
      on(WorkspaceFeature.sessions) &&
          (may(WorkspacePermission.manageServices) ||
              may(WorkspacePermission.makeReservations)),
    MainActivity.till =>
      on(WorkspaceFeature.counterReceipts) &&
          may(WorkspacePermission.issueInvoices),
  };
  return [
    for (final a in _orderOf[role]!)
      if (offered(a)) a,
  ];
}

/// Whether the classes activity opens the staff's timetable rather than the member's booking of a class.
bool classesOpenTimetable(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.manageServices);
