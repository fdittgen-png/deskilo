// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Emil Brandt Pilates as the repositories hold it: the business of a practitioner who hires the studio's rooms. It has no
// places and no timetable of its own here; its money is the ten places it sold in one class. What it pays the studio stands
// in its purchases (demo_space_stores.dart).
import 'data/booking_right_reservations.dart';
import 'data/calendar_repository.dart';
import 'data/decision_effects.dart';
import 'data/demo_money.dart';
import 'data/event_repository.dart';
import 'data/event_visibility.dart';
import 'data/floor_plan_repository.dart';
import 'data/money/demo_member_statement.dart';
import 'data/workspace_repository.dart';
import 'demo_space_ids.dart';
import 'demo_space_listing.dart';
import 'demo_spaces.dart';
import 'seed/demo_calendar_seed.dart';
import 'seed/demo_pilates_seed.dart';

/// Everything Emil's business holds, in stores of its own: nothing of the studio he hires from is among it.
class DemoPilatesData with DemoOwnStores {
  DemoPilatesData._({
    required this.workspaces,
    required this.reservations,
    required this.events,
    required this.calendar,
    required this.money,
  });

  /// The business's row and its people, beside [home]: dormant, in no list of spaces until its link opens it
  /// ([DemoFixture.revealPilates]).
  static DemoSpaceListing list({required FakeWorkspaceRepository home}) {
    final space = FakeWorkspaceRepository(workspaces: home.workspaces);
    home.workspaces.add(demoPilatesSpace());
    seedPilatesPeople(space);
    return DemoSpaceListing(demoPilatesSpaceId, space, home)..dormant = true;
  }

  /// Seeds the rest of the business over its [listing]. [actor] is the member the session acts as, read on every call.
  factory DemoPilatesData.build({
    required DemoSpaceListing listing,
    required String Function() actor,
    required DateTime now,
  }) {
    final space = listing.workspaces;
    final reservations = RightsCheckedReservationRepository(actor: actor, clock: () => now);
    final events = FakeEventRepository(
      actor: actor,
      workspaceId: demoPilatesSpaceId,
      clock: () => now,
      decider: () => space.memberOf(actor()),
    );
    final money = DemoMoney(events: events, clock: () => now)
      ..invoiceCommands.currency = 'GBP'
      ..standaloneInvoiceCommands.currency = 'GBP'
      ..paymentGateway.standIn = true;
    // a fresh money starts with the reference business's catalogue, which is not Emil's
    money.services.clear();
    seedPilatesSales(money, now);
    money.accountQueries.statementSource = demoStatementSource(
      space,
      reservations,
      demoPilatesSpaceId,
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
    final data = DemoPilatesData._(
      workspaces: space,
      reservations: reservations,
      events: events,
      calendar: calendar,
      money: money,
    );
    wireEventPeople(events, space, data.roles, demoPilatesSpaceId, actor);
    return data;
  }

  @override
  final FakeWorkspaceRepository workspaces;

  /// No floor plan: the rooms Emil works in belong to the studio.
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
}
