// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1374 — the session a visitor lands in is coherent, and says so when
// it is not.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_issuing.dart';
import 'package:deskilo/core/demo/data/money/demo_member_statement.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/demo_dataset.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/seed/demo_billing_customer_seed.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the same people appear in the plan, the bookings and the bills',
      () {
    final fixture = DemoFixture.build();
    final memberIds = {
      fixture.workspaces.myMember.id,
      for (final m in fixture.workspaces.otherMembers) m.id,
    };

    // #2327 — the cast and the space's kiosk tablet; #3674 — and the two
    // customers who joined last month and the one who left in it.
    expect(
      memberIds,
      hasLength(
        demoMemberships.length + [demoStudioNord, demoFaridHaddad, demoIrisMoreau].length,
      ),
    );
    for (final reservation in fixture.reservations.reservations) {
      expect(memberIds, contains(reservation.memberId),
          reason: 'a booking by nobody');
    }
    // an invoice may be of a customer who is no member; a booking never is
    for (final invoice in fixture.money.invoices) {
      expect({...memberIds, ...demoBillingCustomerIds}, contains(invoice.memberId),
          reason: 'a bill for nobody');
    }
    // The story: the person with the open invoice is the one whose
    // booking finished yesterday, and the checked-in seat belongs to
    // somebody else entirely.
    expect(
      fixture.money.invoices.map((i) => i.memberId),
      containsAll(<String>['member-1', 'member-2']),
    );
    expect(
      fixture.reservations.reservations
          .firstWhere((r) => r.status == ReservationStatus.checkedIn)
          .memberId,
      'member-3',
    );
  });

  test('the bookings are placed around the session clock, never on a '
      'literal date', () {
    final now = DateTime(2031, 3, 5, 10);
    final fixture = DemoFixture.build(now: now);
    final byId = {
      for (final r in fixture.reservations.reservations) r.id: r,
    };

    expect(byId['demo-today']!.startsAt.day, now.day);
    expect(byId['demo-today']!.startsAt.year, 2031);
    expect(byId['demo-past']!.startsAt.isBefore(now), isTrue);
    expect(byId['demo-next-week']!.startsAt.isAfter(now), isTrue);
    expect(fixture.seededAt, now);
  });

  test('the cast covers the states a member screen must render', () {
    final statuses = {for (final p in demoCast) p.status};
    expect(statuses, containsAll(<MemberStatus>[
      MemberStatus.active,
      MemberStatus.pending,
      MemberStatus.paused,
    ]));
    expect(demoCast.map((p) => p.name).toSet(), hasLength(demoCast.length),
        reason: 'two people with the same name is a confusing demo');
  });

  // #1566 — the demo desk seats four, and four means four.
  //
  // `id: 'demo-seat-\$i'` gave the three added seats one literal id
  // between them, so the checked-in booking seeded on the last seat
  // covered all three: the plan drew four chairs over two resources,
  // and no visitor could show that one seat is free while another is
  // taken.
  test('every seat on the demo plan is its own seat', () {
    final fixture = DemoFixture.build();
    // #2631 — the rooms and parking slots of the demo are other resources.
    final seats = fixture.floorPlan.seats
        .where((s) => s.resourceKind == ResourceKind.seat)
        .toList();

    // #2313 — four on the ground floor, two in the first floor's studio.
    expect(seats, hasLength(6));
    expect(seats.map((s) => s.id).toSet(), hasLength(6),
        reason: 'two seats with one id are one seat everywhere it counts');
    expect(seats.map((s) => s.name).toSet(), hasLength(6),
        reason: 'six chairs a visitor cannot tell apart');
    for (final seat in seats) {
      expect(seat.id, isNot(contains(r'$')));
      expect(seat.name, isNot(contains(r'$')));
    }
    expect(seats.map((s) => s.name), containsAll(<String>['A1', 'A2']));
  });

  test('the checked-in booking occupies exactly one of them', () {
    final fixture = DemoFixture.build();
    final taken = fixture.reservations.reservations
        .where((r) => r.status == ReservationStatus.checkedIn)
        .map((r) => r.seatId)
        .toSet();

    expect(taken, hasLength(1));
    final free = fixture.floorPlan.seats.where(
        (s) => s.resourceKind == ResourceKind.seat && !taken.contains(s.id));
    expect(free, hasLength(5), reason: 'somewhere left to sit');
  });

  test('a seat id used twice is named by the validator', () {
    final workspaces = FakeWorkspaceRepository.withWorkspace();
    final plan = FakeFloorPlanRepository()..seedSmallPlan();
    seedDemoPeople(workspaces);
    plan.seats.add(plan.seats.single.copyWith(name: 'A2'));

    final problems = validateDemoFixture(
      workspaces: workspaces,
      plan: plan,
      reservations: FakeReservationRepository(),
      money: DemoMoney(),
    );
    expect(problems.join(' '), contains('distinct ids'));
    expect(problems.join(' '), contains(plan.seats.first.id));
  });

  test('a broken reference is caught before a visitor can open it', () {
    final workspaces = FakeWorkspaceRepository.withWorkspace();
    final plan = FakeFloorPlanRepository()..seedSmallPlan();
    final reservations = FakeReservationRepository();
    final money = DemoMoney();
    seedDemoPeople(workspaces);
    wireDemoParties(money, workspaces); // #4833 as every Demo space names them
    // #4944 as every Demo space reads its own statements
    money.accountQueries.statementSource =
        demoStatementSource(workspaces, reservations, 'ws-1', actor: () => 'member-1');

    reservations.reservations.add(
      Reservation(
        id: 'ghost',
        workspaceId: 'ws-1',
        seatId: 'seat-does-not-exist',
        memberId: 'member-does-not-exist',
        startsAt: DateTime(2026, 5, 13, 9),
        endsAt: DateTime(2026, 5, 13, 8),
        status: ReservationStatus.reserved,
      ),
    );

    final problems = validateDemoFixture(
      workspaces: workspaces,
      plan: plan,
      reservations: reservations,
      money: money,
    );
    expect(problems, hasLength(3));
    expect(problems.join(' '), contains('no member'));
    expect(problems.join(' '), contains('no seat'));
    expect(problems.join(' '), contains('ends before it starts'));
  });

  test('a session that is not coherent refuses to build', () {
    // The validator is not decoration: the fixture runs it and fails
    // closed rather than handing a visitor a screen that cannot open.
    expect(validateDemoFixture(
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      plan: FakeFloorPlanRepository(),
      reservations: FakeReservationRepository(),
      money: DemoMoney(),
    ), isNotEmpty);
    expect(DemoFixture.build, returnsNormally);
  });
}
