// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 -- Studio Brighton as the repositories hold it: a studio without places to book. Its floor plan is empty and
// nothing is booked; its money holds its two classes and the invoices and payments of the years behind it; its timetable
// is the Demo's in-memory one (demo_session_seed.dart), and its closure day is the one that timetable skips. #3642 fills
// the rest over the same parts.
import '../time/clock.dart' show FixedClock;
import 'data/booking_right_reservations.dart';
import 'data/calendar_repository.dart';
import 'data/decision_effects.dart';
import 'data/demo_money.dart';
import 'data/event_repository.dart';
import 'data/event_visibility.dart';
import 'data/floor_plan_repository.dart';
import 'data/money/demo_member_statement.dart';
import 'data/workspace_repository.dart';
import 'demo_clock.dart' show demoWallClockOr;
import 'demo_space_ids.dart';
import 'demo_space_listing.dart';
import 'demo_spaces.dart';
import 'seed/demo_calendar_seed.dart';
import 'seed/demo_session_seed.dart' show demoStudioZone, seedStudioRoomHire;
import 'seed/demo_space_seed.dart' show seedStudioClosures;
import 'seed/demo_studio_activities.dart' show demoStudioLanguageServices;
import 'seed/demo_studio_course.dart' show seedStudioCourseInvoice;
import 'seed/demo_studio_former_customer.dart' show seedStudioFormerCustomerInvoice;
import 'seed/demo_studio_history_money.dart';
import 'seed/demo_studio_history_seed.dart' show demoStudioHistory;
import 'seed/demo_studio_seed.dart';

class DemoStudioData with DemoOwnStores {
  DemoStudioData._({
    required this.workspaces,
    required this.reservations,
    required this.events,
    required this.calendar,
    required this.money,
  });

  /// The business's row and its owner, beside [home]: dormant, in no list of spaces until its link opens it
  /// ([DemoFixture.revealStudio]).
  static DemoSpaceListing list({required FakeWorkspaceRepository home, required DateTime now}) {
    final today = demoWallClockOr(now, demoStudioZone);
    // whoever leaves during the visit leaves on the Demo's day
    final space = FakeWorkspaceRepository(workspaces: home.workspaces)..termClock = FixedClock(today);
    home.workspaces.add(demoStudioSpace());
    seedStudioPeople(space, today);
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
    // its own classes and appointments only: a fresh money starts with the reference business's catalogue
    money.services
      ..clear()
      ..addAll(demoBrightonClasses)
      ..addAll(demoStudioLanguageServices)
      ..addAll(demoBrightonAppointments)
      ..add(demoBrightonCourse)
      ..add(demoBrightonRoomHire);
    seedStudioRoomHire(money, now); // the rooms Emil hired last month, on one invoice
    seedStudioCourseInvoice(money, now); // Ellie's place in the course
    seedStudioFormerCustomerInvoice(money, now); // what Callum bought after he left
    // everything sold in the years behind it, to yesterday by the studio's own clock
    seedStudioHistoryMoney(money, demoStudioHistory(demoWallClockOr(now, demoStudioZone)));
    seedStudioClosures(space, demoWallClockOr(now, demoStudioZone));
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
    wireEventPeople(
      events,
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
}
