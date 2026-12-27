// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The readings the app puts together from several features go to their end when the person has left their page.
import 'package:deskilo/app/desk_businesses/business_decisions.dart';
import 'package:deskilo/app/desk_calendar/desk_calendar_providers.dart';
import 'package:deskilo/app/finance_hosts_wiring.dart';
import 'package:deskilo/app/project_places/standing_bookings.dart';
import 'package:deskilo/app/setup_time_page.dart';
import 'package:deskilo/app/space_rental/rentable_places.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/providers/business_receivables_providers.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/providers/member_time_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/application/setup_goal_choosing.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../helpers/business_letters.dart' show letterBusiness;
import '../helpers/left_early.dart';
import '../helpers/screens/events.dart' show adminMember;

const _ws = 'ws-1';
const _floor = Level(id: 'l1', workspaceId: _ws, name: 'Ground floor', sortOrder: 0);
const _source = MyReservationsSource(installationId: 'inst-a', workspaceIds: [_ws], hostedHere: true, labels: ['One']);

/// One booking of the reader on one page, for every question.
class _OneBooking implements MyReservationsRepository {
  @override
  Future<MyReservationsPage> page(MyReservationsSource source, MyReservationsQuery query) async => MyReservationsPage(
    source: source.installationId,
    items: [
      MyReservationItem(
        id: 'r-1',
        workspaceId: _ws,
        workspaceName: 'One',
        placeKind: MyReservationPlaceKind.seat,
        placeId: 'seat-1',
        placeLabel: 'A1',
        startsAt: query.from,
        endsAt: query.from.add(const Duration(hours: 4)),
        status: ReservationStatus.reserved,
        checkedInAt: null,
        checkedOutAt: null,
      ),
    ],
    next: null,
    hasMore: false,
  );

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The one floor of the business, which comes with [answer], and its plan without a room.
List<Override> _plan(Future<void> answer) => [
  levelsProvider.overrideWith((ref) async {
    await answer;
    return const [_floor];
  }),
  floorPlanProvider.overrideWith((ref, id) async => FloorPlan(levelId: id, offices: const [], desks: const [], seats: const [])),
];

void main() {
  final decisions = businessDecisionsProvider(_ws);
  leftEarly('the number of decisions of a business', decisions, decisions.future, (answer) => [
    myMembershipsProvider.overrideWith((ref) async {
      await answer;
      return [adminMember('member-1')];
    }),
    eventRepositoryProvider.overrideWithValue(FakeEventRepository()),
  ]);

  final calendar = deskCalendarDataProvider((from: DateTime(2026, 12), to: DateTime(2027)));
  leftEarly('the desk calendar', calendar, calendar.future, (answer) => [
    ..._plan(answer),
    reservationsForMonthProvider.overrideWith((ref, month) async => const <Reservation>[]),
    targetNamesProvider.overrideWith((ref) async => const {}),
    targetLevelsProvider.overrideWith((ref) async => const {}),
  ]);

  for (final book in [true, false]) {
    final standing = standingBookingsProvider((workspace: _ws, book: book));
    leftEarly('the standing bookings${book ? ' of all projects' : ''}', standing, standing.future, (answer) => [
      waitingBookingIdsProvider.overrideWithValue(const {}),
      myReservationsLimitsProvider.overrideWith((ref) async {
        await answer;
        return const MyReservationsLimits(windowDays: 7, maxDays: 60, concurrency: 2, timeout: Duration(seconds: 5));
      }),
      myReservationsSourcesProvider.overrideWith((ref) async => const [_source]),
      myReservationsRepositoryProvider.overrideWithValue(_OneBooking()),
      projectDatedWorkProvider.overrideWith((ref, span) async => const ProjectBook()),
      memberTimeProvider.overrideWith((ref, workspace) async => const MemberTimeBook()),
    ]);
  }

  leftEarly('the places that may be rented', rentablePlacesProvider, rentablePlacesProvider.future, _plan);
  leftEarly('the places a field chooses from', planPlacesProvider, planPlacesProvider.future, (answer) => [
    ..._plan(answer),
    planPlacesFromApp,
    sitesProvider.overrideWith((ref) async => const []),
  ]);
  leftEarly('the parking areas', parkingAreasProvider, parkingAreasProvider.future, _plan);

  final rooms = hiredRoomsProvider(_ws);
  leftEarly('the rooms practitioners hire', rooms, rooms.future, (answer) => [
    ..._plan(answer),
    enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.sessionRoomHire}),
    myPermissionsProvider.overrideWithValue(const {WorkspacePermission.manageServices, WorkspacePermission.viewFinances}),
    sessionRoomsProvider.overrideWith((ref, workspace) async {
      await answer;
      return const [];
    }),
    sessionPractitionersProvider.overrideWith((ref, workspace) async => const []),
  ]);

  leftEarly('my production businesses', myBusinessWorkspacesProvider, myBusinessWorkspacesProvider.future, (answer) => [
    businessWorkspacesFromApp,
    myWorkspacesProvider.overrideWith((ref) async {
      await answer;
      return [letterBusiness()];
    }),
  ]);

  leftEarly('the page to record the first time', setupTimePageProvider, setupTimePageProvider.future, (answer) => [
    setupTimePageFromProjects,
    currentWorkspaceProvider.overrideWithValue(AsyncData(letterBusiness())),
    projectListProvider.overrideWith((ref, workspace) async {
      await answer;
      return const ProjectBook();
    }),
  ]);
}
