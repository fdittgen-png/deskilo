// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person leaves a page while one of its readings still waits for an answer.
// The reading then goes on alone: it must neither fail nor reach the trace as
// an error, and whoever asked for it once gets its answer.
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/lifecycle/app_foreground.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/directory/domain/discovery_view.dart';
import 'package:deskilo/features/directory/providers/discovery_view_providers.dart';
import 'package:deskilo/features/directory/providers/saved_places_providers.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/profile/domain/profile_repository.dart';
import 'package:deskilo/features/profile/providers/profile_providers.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/screens/period_reservation_rows.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/providers/class_price_providers.dart';
import 'package:deskilo/features/sessions/providers/member_absence_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_resource_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/work_hours_provenance.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_repository.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;

import '../../helpers/business_letters.dart' show letterBusiness;
import '../../helpers/left_early.dart';
import '../../helpers/screens/events.dart' show adminMember;

/// Answers every reading of the classes with none.
class _NoSessions implements SessionBookingPort {
  @override
  Future<List<BookableSession>> upcoming(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async => const [];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A server that prices no class.
class _NoPrices implements ClassPricePort {
  @override
  Future<Map<String, ClassPrice>> prices(String workspaceId, {required DateTime from, required DateTime to}) async => const {};
}

/// A server that shows nobody's profile.
class _NoProfiles implements ProfileRepository {
  @override
  Future<List<Profile>> fetchProfiles(String workspaceId, List<String> userIds) async => const [];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A business with neither words nor hours of its own.
class _NoRules implements WorkspaceRepository {
  @override
  Future<Map<String, dynamic>> fetchLexicon(String workspaceId) async => const {};

  @override
  Future<WorkHoursProvenance> fetchWorkHoursProvenance(String workspaceId) async => WorkHoursProvenance.productDefault;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final bookings = levelPeriodReservationsProvider('2026-12', '2026-12', 'l1');
  leftEarly('the bookings of a level', bookings, bookings.future, (answer) => [
    periodReservationsProvider('2026-12', '2026-12').overrideWith((ref) async {
      await answer;
      return const <Reservation>[];
    }),
    bookingTargetLevelsProvider.overrideWith((ref) async => const {}),
  ]);

  final sessions = upcomingSessionsProvider('ws-1');
  leftEarly('the list of the classes', sessions, sessions.future, (answer) => [
    sessionWeeksAheadProvider('ws-1').overrideWith((ref) async {
      await answer;
      return 4;
    }),
    sessionBookingPortProvider.overrideWithValue(_NoSessions()),
  ]);

  final name = accountMemberNameProvider('user-1');
  leftEarly('the name of an account', name, name.future, (answer) => [
    workspaceMembersProvider.overrideWith((ref) async {
      await answer;
      return const <Member>[];
    }),
    memberNamesProvider.overrideWith((ref) async => const {}),
  ]);

  leftEarly(
    'the list of what waits for my decision',
    myPendingEventsProvider,
    myPendingEventsProvider.future,
    (answer) => [
      myMemberProvider.overrideWith((ref) async {
        await answer;
        return adminMember('member-1');
      }),
      validationPoliciesProvider.overrideWith((ref) async => const []),
      eventDecisionsProvider.overrideWith((ref) async => const {}),
      eventsProvider.overrideWith((ref) async => const <WorkspaceEvent>[]),
    ],
  );

  leftEarly(
    'the overview of the decisions',
    decisionOverviewProvider,
    decisionOverviewProvider.future,
    (answer) => [
      currentWorkspaceProvider.overrideWith((ref) async {
        await answer;
        return letterBusiness();
      }),
      eventsProvider.overrideWith((ref) async => const <WorkspaceEvent>[]),
      eventRepositoryProvider.overrideWithValue(FakeEventRepository()),
    ],
  );

  final rows = periodRowsProvider((from: '2026-12', to: '2026-12', level: null));
  leftEarly('the bookings of a period with their names', rows, rows.future, (answer) => [
    periodReservationsProvider('2026-12', '2026-12').overrideWith((ref) async {
      await answer;
      return const <Reservation>[];
    }),
    memberNamesProvider.overrideWith((ref) async => const {}),
    bookingTargetNamesProvider.overrideWith((ref) async => const {}),
    periodPlaceSeatsProvider.overrideWith((ref) async => const {}),
  ]);

  leftEarly('the kinds of the booked places', periodPlaceSeatsProvider, periodPlaceSeatsProvider.future, (answer) => [
    levelsProvider.overrideWith((ref) async {
      await answer;
      return const [Level(id: 'l1', workspaceId: 'ws-1', name: 'Ground floor', sortOrder: 0)];
    }),
    floorPlanProvider.overrideWith((ref, id) async => FloorPlan(levelId: id, offices: const [], desks: const [], seats: const [])),
  ]);

  final prices = classPricesProvider('ws-1');
  leftEarly('the prices of the classes', prices, prices.future, (answer) => [
    sessionWeeksAheadProvider('ws-1').overrideWith((ref) async {
      await answer;
      return 4;
    }),
    classPricePortProvider.overrideWithValue(_NoPrices()),
  ]);

  final untaught = sessionsWithoutTeacherProvider('ws-1');
  leftEarly('the classes without a teacher', untaught, untaught.future, (answer) => [
    absencesOnProvider.overrideWithValue(true),
    plansSessionsProvider.overrideWithValue(true),
    absenceDaysAroundProvider.overrideWith((ref, workspace) => (workspaceId: workspace, from: DateTime(2026, 12), to: DateTime(2027))),
    absencesProvider.overrideWith((ref, days) async {
      await answer;
      return [MemberAbsence(id: 'a-1', memberId: 'member-1', state: AbsenceState.approved, startsAt: DateTime.utc(2099))];
    }),
    absenceSessionsProvider.overrideWith((ref, key) async => const []),
  ]);

  leftEarly('the profiles of the members', memberProfilesProvider, memberProfilesProvider.future, (answer) => [
    workspaceMembersProvider.overrideWith((ref) async {
      await answer;
      return [adminMember('member-1')];
    }),
    appForegroundProvider.overrideWithValue(false),
    memberProfileRepositoryProvider.overrideWithValue(_NoProfiles()),
  ]);

  leftEarly('the view of the places to discover', discoveryViewProvider, discoveryViewProvider.future, (answer) => [
    savedPlacesNamespaceProvider.overrideWith((ref) async {
      await answer;
      return 'home';
    }),
    discoveryViewStoreProvider.overrideWithValue(InMemoryDiscoveryViewStore()),
  ]);

  final mine = myReservationsComposerProvider(MyReservationsQuery(from: DateTime(2026, 12), to: DateTime(2027)));
  leftEarly('my bookings of every host', mine, mine.future, (answer) => [
    sessionStateProvider.overrideWithValue(const AsyncData(null)),
    myReservationsLimitsProvider.overrideWith((ref) async {
      await answer;
      return const MyReservationsLimits(windowDays: 7, maxDays: 60, concurrency: 2, timeout: Duration(seconds: 5));
    }),
    myReservationsSourcesProvider.overrideWith((ref) async => const []),
  ]);

  leftEarly('the list of what waits for me', attentionProvider, attentionProvider.future, (answer) => [
    // The list lets the page of the open business ask first, so it needs to know which one is open.
    currentWorkspaceProvider.overrideWith((ref) async => letterBusiness()),
    enabledFeaturesSyncProvider.overrideWithValue(const {}),
    myPermissionsProvider.overrideWithValue(const {}),
    attentionSourcesProvider.overrideWithValue([
      AttentionSource(
        id: 'two-parts',
        lines: (ref) async {
          await answer;
          await ref.watch(memberNamesProvider.future);
          return const [];
        },
      ),
    ]),
    memberNamesProvider.overrideWith((ref) async => const {}),
  ]);

  leftEarly('the words of the business', lexiconProvider, lexiconProvider.future, (answer) => [
    enabledFeaturesProvider.overrideWith((ref) async {
      await answer;
      return const {WorkspaceFeature.workspaceVocabulary};
    }),
    currentWorkspaceProvider.overrideWith((ref) async => letterBusiness()),
    workspaceRepositoryProvider.overrideWithValue(_NoRules()),
  ]);

  leftEarly('where the opening hours come from', workHoursProvenanceProvider, workHoursProvenanceProvider.future, (answer) => [
    workHoursProvider.overrideWith((ref) async {
      await answer;
      return WorkHours.defaults;
    }),
    currentWorkspaceProvider.overrideWith((ref) async => letterBusiness()),
    workspaceRepositoryProvider.overrideWithValue(_NoRules()),
  ]);
}
