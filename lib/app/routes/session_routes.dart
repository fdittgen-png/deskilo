// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the sessions' route list: the rooms and the practitioners of a business that gives sessions
// (Master data), asking the right to manage the services. The classes to book (#3632) are a page of the shell's
// first branch (shell_routes.dart), so the bar and the menu stay around them.
// Each asks the sessions; router.dart composes the list.
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart' show Day;

import '../../core/navigation/routes.dart';
import '../../core/ui/board/board_zones.dart' show BoardDay;
import '../../core/ui/with_business_time.dart';
import '../../features/members/presentation/widgets/member_money_card.dart';
import '../../features/sessions/domain/studio_pages.dart' show mayReadDeskCustomers;
import '../../features/sessions/presentation/absence_screen.dart';
import '../../features/sessions/presentation/appointment_book_button.dart' show mayBookClassForClient, mayBookForClient;
import '../../features/sessions/presentation/appointment_booking_screen.dart';
import '../../features/sessions/presentation/my_absences.dart';
import '../../features/sessions/presentation/my_session_fees_screen.dart';
import '../../features/sessions/presentation/session_customers_screen.dart';
import '../../features/sessions/presentation/session_holdings_screen.dart';
import '../../features/sessions/presentation/session_my_rooms_screen.dart';
import '../../features/sessions/presentation/session_practitioners_screen.dart';
import '../../features/sessions/presentation/session_rooms_screen.dart';
import '../../features/sessions/presentation/session_roster_day_screen.dart';
import '../../features/sessions/presentation/session_roster_one_page.dart';
import '../../features/sessions/presentation/session_timetable_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../catalogue_editors.dart';
import '../desk_appointments/book_for_client_page.dart';
import '../route_access.dart';
import '../route_env.dart';
import '../session_customer_details.dart';

/// The path parameter of [Routes.sessionRosterOne].
const _sessionIdParam = 'sessionId';

/// Routes of the sessions feature.
List<RouteBase> sessionRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.sessionRooms,
    redirect: env.guard(
      const RouteAccess(permission: WorkspacePermission.manageServices, features: [WorkspaceFeature.sessions]),
    ),
    builder: (context, state) => const SessionRoomsScreen(),
  ),
  GoRoute(
    path: Routes.sessionPractitioners,
    redirect: env.guard(
      const RouteAccess(permission: WorkspacePermission.manageServices, features: [WorkspaceFeature.sessions]),
    ),
    builder: (context, state) => const SessionPractitionersScreen(),
  ),
  GoRoute(
    path: Routes.sessionTimetable,
    redirect: env.guard(
      const RouteAccess(permission: WorkspacePermission.manageServices, features: [WorkspaceFeature.sessions]),
    ),
    builder: (context, state) => const SessionTimetableScreen(),
  ),
  // #3633 -- the passes and memberships the business sells
  GoRoute(
    path: Routes.sessionProducts,
    redirect: env.guard(
      const RouteAccess(
        permission: WorkspacePermission.manageServices,
        features: [WorkspaceFeature.sessions, WorkspaceFeature.sessionPasses],
      ),
    ),
    builder: (context, state) => const StudioProductsPage(), // #4718 P3: the catalogue, filtered to sessions, when it is on
  ),
  // #3633 -- what a person holds: every member reads their own
  GoRoute(
    path: Routes.sessionHoldings,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.sessions, WorkspaceFeature.sessionPasses])),
    builder: (context, state) => const SessionHoldingsScreen(),
  ),
  // #3637 -- an appointment in a practitioner's free time: whoever may book books one for themselves
  GoRoute(
    path: Routes.sessionAppointment,
    redirect: env.guard(
      const RouteAccess(
        permission: WorkspacePermission.makeReservations,
        features: [WorkspaceFeature.sessions, WorkspaceFeature.sessionAppointments],
      ),
    ),
    // #3637 -- `?move=<booking>&service=<service>`: the person's appointment moved to another free time of its service
    builder: (context, state) => AppointmentBookingScreen(
      moving: state.uri.queryParameters[AppointmentBookingScreen.moveQuery],
      serviceId: state.uri.queryParameters[AppointmentBookingScreen.serviceQuery],
    ),
  ),
  // a class or an appointment booked for a client: whoever books for their own clients or for any practitioner; at the
  // desk the list beside a class's dates or the appointments by practitioner. `?service=<service>` opens one of them
  GoRoute(
    path: Routes.sessionAppointmentForClient,
    redirect: env.guard(
      RouteAccess(
        features: const [WorkspaceFeature.sessions, WorkspaceFeature.sessionAppointments],
        when: (c) => mayBookForClient(c.permissions),
        // the classes are booked for a client with the appointments off too
        or: RouteAccess(
          features: const [WorkspaceFeature.sessions],
          when: (c) => mayBookClassForClient(c.permissions),
        ),
      ),
    ),
    builder: (context, state) =>
        BookForClientPage(serviceId: state.uri.queryParameters[BookForClientPage.serviceQuery]),
  ),
  // #3635 -- the roster of the day and one session's people: whoever may see the rosters
  GoRoute(
    path: Routes.sessionRoster,
    redirect: env.guard(const RouteAccess(permission: WorkspacePermission.viewRoster, features: [WorkspaceFeature.sessions])),
    builder: (context, state) => WithBusinessTime(
      child: SessionRosterDayScreen(
        initialDay: Day.tryParse(state.uri.queryParameters[SessionRosterDayScreen.dayQuery])?.date,
        mine: bool.tryParse(state.uri.queryParameters[SessionRosterDayScreen.mineQuery] ?? ''),
      ),
    ),
  ),
  // a practitioner's own rooms: the server answers each reader their own reservations and refuses who has none to read
  GoRoute(
    path: Routes.sessionMyRooms,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.sessions])),
    builder: (context, state) => SessionMyRoomsScreen(
      reservationId: state.uri.queryParameters[SessionMyRoomsScreen.reservationQuery],
      at: DateTime.tryParse(state.uri.queryParameters[SessionMyRoomsScreen.atQuery] ?? ''),
    ),
  ),
  // a person's own time away; it stands also where the business has no classes
  GoRoute(
    path: Routes.myAbsences,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.memberAbsences])),
    builder: (context, state) => const MyAbsencesScreen(),
  ),
  // the sessions an absence left without a teacher, for whoever plans
  GoRoute(
    path: Routes.openSessions,
    redirect: env.guard(
      const RouteAccess(
        permission: WorkspacePermission.manageServices,
        features: [WorkspaceFeature.sessions, WorkspaceFeature.memberAbsences],
      ),
    ),
    builder: (context, state) => const OpenSessionsScreen(),
  ),
  // one absence: the server decides who may know of it, and how much
  GoRoute(
    path: Routes.absenceOne,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.memberAbsences])),
    builder: (context, state) => AbsenceScreen(absenceId: state.pathParameters['absenceId'] ?? ''),
  ),
  // a teacher's own fee statements: the server answers each reader the lines about themselves
  GoRoute(
    path: Routes.sessionMyFees,
    redirect: env.guard(
      const RouteAccess(features: [WorkspaceFeature.sessions, WorkspaceFeature.sessionFreelanceFees]),
    ),
    builder: (context, state) => const MySessionFeesScreen(),
  ),
  // the studio's customers: the desk reads every one, a practitioner their own (the server scopes the read)
  GoRoute(
    path: Routes.sessionCustomers,
    redirect: env.guard(
      RouteAccess(features: const [WorkspaceFeature.sessions], when: (c) => mayReadDeskCustomers(c.permissions)),
    ),
    // the customer's invoices are the members' money card: the app puts it in the pane, the studio does not import it
    builder: (context, state) => SessionCustomersScreen(
      invoicesOf: (memberId) => MemberMoneyCard(memberId: memberId, isSelf: false),
      detailsOf: (workspaceId, customer, saved) =>
          SessionCustomerDetails(workspaceId: workspaceId, customer: customer, onSaved: saved),
    ),
  ),
  GoRoute(
    path: Routes.sessionRosterOne,
    redirect: env.guard(const RouteAccess(permission: WorkspacePermission.viewRoster, features: [WorkspaceFeature.sessions])),
    builder: (context, state) => SessionRosterOnePage(
      sessionId: state.pathParameters[_sessionIdParam] ?? '',
      day: Day.tryParse(state.uri.queryParameters[SessionRosterDayScreen.dayQuery])?.date,
      mine: bool.tryParse(state.uri.queryParameters[SessionRosterDayScreen.mineQuery] ?? ''),
    ),
  ),
];
