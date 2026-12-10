// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 -- Studio Brighton as the repositories hold it: a studio without places to book. Its floor plan is empty and
// nothing is booked; its money holds its two classes; its timetable is the Demo's in-memory one (demo_session_seed.dart),
// and its closure day is the one that timetable skips. #3642 fills the rest over the same parts.
import 'data/accessory_repository.dart';
import 'data/booking_right_reservations.dart';
import 'data/calendar_repository.dart';
import 'data/credit_repository.dart';
import 'data/decision_effects.dart';
import 'data/demo_money.dart';
import 'data/event_repository.dart';
import 'data/event_visibility.dart';
import 'data/floor_plan_repository.dart';
import 'data/money/demo_member_statement.dart';
import 'data/plan_resource_repository.dart';
import 'data/workspace_fields_repository.dart';
import 'data/workspace_repository.dart';
import 'data/workspace_roles_repository.dart';
import 'demo_space_ids.dart';
import 'demo_space_listing.dart';
import 'demo_spaces.dart';
import 'seed/demo_calendar_seed.dart';
import 'seed/demo_space_seed.dart' show seedStudioClosure;
import 'seed/demo_studio_seed.dart';

class DemoStudioData implements DemoSpaceParts {
  DemoStudioData._({
    required this.workspaces,
    required this.reservations,
    required this.events,
    required this.calendar,
    required this.money,
  });

  /// The business's row and its owner, beside [home]: dormant, in no list of spaces until its link opens it
  /// ([DemoFixture.revealStudio]).
  static DemoSpaceListing list({required FakeWorkspaceRepository home}) {
    final space = FakeWorkspaceRepository(workspaces: home.workspaces);
    home.workspaces.add(demoStudioSpace());
    seedStudioPeople(space);
    return DemoSpaceListing(demoStudioSpaceId, space, home)..dormant = true;
  }

  /// Seeds the rest of the business over its [listing]. [actor] is the member
  /// the session acts as, read on every call.
  factory DemoStudioData.build({
    required DemoSpaceListing listing,
    required String Function() actor,
    required DateTime now,
  }) {
    final space = listing.workspaces;
    final reservations = RightsCheckedReservationRepository(actor: actor, clock: () => now);
    final events = FakeEventRepository(
      actor: actor,
      workspaceId: demoStudioSpaceId,
      clock: () => now,
      decider: () => space.memberOf(actor()),
    );
    final money = DemoMoney(events: events, clock: () => now)
      ..invoiceCommands.currency = 'GBP'
      ..standaloneInvoiceCommands.currency = 'GBP'
      ..paymentGateway.standIn = true;
    // its own classes only: a fresh money starts with the reference business's catalogue
    money.services
      ..clear()
      ..addAll(demoBrightonClasses);
    seedStudioClosure(space, now);
    money.accountQueries.statementSource = demoStatementSource(
      space,
      reservations,
      demoStudioSpaceId,
      actor: actor,
    );
    final calendar = FakeCalendarRepository(actor: actor);
    seedDemoCalendar(calendar, reservations: reservations, money: money, events: events);
    wireDecisionEffects(
      events,
      reservations: reservations,
      workspaces: space,
      money: money,
      now: () => now,
    );
    final data = DemoStudioData._(
      workspaces: space,
      reservations: reservations,
      events: events,
      calendar: calendar,
      money: money,
    );
    events.viewerPermissions = demoViewerPermissions(
      space,
      data.roles,
      demoStudioSpaceId,
      actor,
    );
    return data;
  }

  @override
  final FakeWorkspaceRepository workspaces;

  /// No floor plan: the business has no places.
  @override
  final floorPlan = FakeFloorPlanRepository();
  @override
  final RightsCheckedReservationRepository reservations;
  @override
  final FakeEventRepository events;
  @override
  final FakeCalendarRepository calendar;
  @override
  final DemoMoney money;

  /// What a studio does not have stays empty.
  @override
  final credits = FakeCreditRepository();
  @override
  final accessories = FakeAccessoryRepository();
  @override
  final chargingStations = FakeChargingStationRepository();
  @override
  final fields = FakeWorkspaceFields();
  @override
  final roles = FakeWorkspaceRoles();
  @override
  late final planResources = FakePlanResourceRepository(floorPlan);
}
