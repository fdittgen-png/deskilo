// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- the person's main activities, the section that opens the menu: what they do every day, first, in the order
// their role works in. An activity shows when its feature is on and the person holds what its page asks, never because
// of the kind of business, so a change of kind or of an unrelated flag neither hides nor moves it.
import '../../core/navigation/routes.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../route_access.dart' show landingFor, mayOpen;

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

/// What the business puts first: for its staff (and its owners, after the overview) and for its members. It counts
/// only while the business chooses the order (WorkspaceFeature.mainActivitiesOrder); null keeps the role's order.
class MainActivityLead {
  const MainActivityLead({this.staff, this.member});

  /// Nothing chosen: every role keeps its own order.
  static const none = MainActivityLead();

  /// The activity the staff and the owners see first.
  final MainActivity? staff;

  /// The activity a member sees first.
  final MainActivity? member;

  /// The lead the settings name: a code no activity carries is no choice.
  factory MainActivityLead.fromCodes({String? staff, String? member}) {
    MainActivity? of(String? code) =>
        MainActivity.values.where((a) => a.name == code).firstOrNull;
    return MainActivityLead(staff: of(staff), member: of(member));
  }

  @override
  bool operator ==(Object other) =>
      other is MainActivityLead && other.staff == staff && other.member == member;

  @override
  int get hashCode => Object.hash(staff, member);
}

/// [order] with [first] moved to its front, the overview kept before it.
List<MainActivity> _ledBy(List<MainActivity> order, MainActivity? first) {
  if (first == null || first == MainActivity.overview || !order.contains(first)) {
    return order;
  }
  final overview = order.where((a) => a == MainActivity.overview);
  return [...overview, first, ...order.where((a) => a != first && a != MainActivity.overview)];
}

/// The main activities of a person holding [permissions] in a business with [features] on, in their role's order:
/// each one only while its feature is on and its page is open to them. While the business chooses the order, [lead]'s
/// activity for the person's role comes first (after the overview).
List<MainActivity> mainActivitiesFor(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions, {
  MainActivityLead lead = MainActivityLead.none,
}) {
  final role = _menuRoleOf(permissions);
  final chosen = features.contains(WorkspaceFeature.mainActivitiesOrder)
      ? (role == _MenuRole.member ? lead.member : lead.staff)
      : null;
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
    for (final a in _ledBy(_orderOf[role]!, chosen))
      if (offered(a)) a,
  ];
}

/// Whether the classes activity opens the staff's timetable rather than the member's booking of a class.
bool classesOpenTimetable(Set<WorkspacePermission> permissions) =>
    permissions.contains(WorkspacePermission.manageServices);

/// The page [activity] opens for someone holding [permissions].
String _activityRoute(MainActivity activity, Set<WorkspacePermission> permissions) => switch (activity) {
  MainActivity.overview => Routes.workspaceOverview,
  MainActivity.reserve => Routes.reserve,
  MainActivity.calendar => '/calendar',
  MainActivity.classes => classesOpenTimetable(permissions) ? Routes.sessionTimetable : Routes.sessionBooking,
  MainActivity.till => '/till',
};

/// #4866 — the person's own start page: the page of their first main activity, the one their menu and their bar lead
/// with; with none, the first everyday page they hold ([landingFor]). A page closed to them lands here, and so does every way
/// into the business that names no page (start_page.dart).
String startPageFor(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions, {
  MainActivityLead lead = MainActivityLead.none,
}) {
  for (final a in mainActivitiesFor(features, permissions, lead: lead)) {
    final route = _activityRoute(a, permissions);
    if (mayOpen(route, permissions)) return route;
  }
  return landingFor(permissions, features);
}
