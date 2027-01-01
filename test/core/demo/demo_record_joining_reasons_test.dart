// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What speaks against joining two records in the Demo, by the reasons the server names, and what the lists count of a record
// that was joined.
import 'package:deskilo/app/desk_members/demo_employment.dart';
import 'package:deskilo/app/record_joining/record_joining_providers.dart';
import 'package:deskilo/core/demo/data/demo_record_joinings.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart';
import 'package:deskilo/core/demo/seed/demo_studio_course.dart';
import 'package:deskilo/core/demo/seed/demo_two_records_seed.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/members/providers/employment_providers.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/providers/overview_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_roles_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

const _stays = demoTwiceCustomerId;
const _goes = demoTwiceAtDeskId;
const _line = StandaloneLine(description: 'Tea', quantity: '1', unitCode: 'piece', unitLabel: 'piece', unitPrice: '3.00');

void main() {
  late DemoVisit visit;
  late ProviderContainer look;
  late String ws;
  late DemoRecordJoinings joinings;

  setUp(() async {
    visit = DemoVisit();
    look = await visit.startOver();
    ws = (await look.read(currentWorkspaceProvider.future))!.id;
    joinings = look.read(recordJoiningsProvider) as DemoRecordJoinings;
    (look.read(billingCustomerRepositoryProvider) as FakeBillingCustomerRepository).seed(ws, demoDelormeAgain);
  });

  /// What speaks against joining [goes] into [stays].
  Future<List<String>> against({String stays = _stays, String goes = _goes}) async =>
      (await joinings.preview(ws, one: stays, other: goes)).oneStays.refused;

  /// The orders of the business.
  FakeCustomerOrderRepository orders() => look.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;

  /// Writes a draft of an order for the record of the desk.
  Future<OrderSaved> draftOrder() =>
      orders().saveDraft(ws, input: const OrderDraftInput(subjectId: _goes, lines: [_line]));

  test('a draft of an order goes to the record that stays and comes back', () async {
    final draft = (await draftOrder()).orderId;
    final before = orders().draftsOf(ws, _stays);
    final way = (await joinings.preview(ws, one: _stays, other: _goes)).oneStays;
    expect(way.effect.moves['order_drafts'], 1);
    final done = await joinings.join(ws, stays: _stays, goes: _goes, revision: way.revision, requestId: 'r-1');
    expect(orders().draftsOf(ws, _stays), [...before, draft]);
    expect(orders().draftsOf(ws, _goes), isEmpty);
    await joinings.separate(ws, joiningId: done.id, requestId: 's-1');
    expect(orders().draftsOf(ws, _stays), before);
    expect(orders().draftsOf(ws, _goes), [draft]);
  });

  test('two who booked the same class are not joined', () async {
    expect(await against(), isEmpty);
    final book = look.read(sessionBookingPortProvider) as DemoSessionBooking;
    final booked = {for (final b in await book.bookingsOf(ws, _goes)) b.id: b.sessionId};
    final session = book.sessionOf(booked[book.bookingsAheadOf(_goes).first]!)!;
    book.placed(session, bookingId: 'beside-her', memberId: _stays);
    expect(await against(), ['both_booked']);
  });

  test('a confirmed order stops the record that goes, and not the one that stays', () async {
    final draft = await draftOrder();
    expect(await against(), isEmpty);
    await orders().confirm(ws, draft.orderId, revision: draft.revision, version: draft.version);
    expect(await against(), ['order_open']);
    expect(await against(stays: _goes, goes: _stays), isNot(contains('order_open')));
  });

  test('a teacher of the studio is joined with nobody, whichever of the two stays', () async {
    await visit.openSpace(demoStudioSpaceId);
    ws = demoStudioSpaceId;
    joinings = look.read(recordJoiningsProvider) as DemoRecordJoinings;
    final one = (await look.read(billingCustomerRepositoryProvider).fetch(ws)).first.subjectId;
    final other = demoStudioCourseOpen.memberId;
    expect(await against(stays: one, goes: other), isNot(contains('teaches')));
    for (final teacher in const [demoStudioDaliaMemberId, demoStudioEmilMemberId]) {
      expect(await against(stays: one, goes: teacher), contains('teaches'));
      expect(await against(stays: teacher, goes: one), contains('teaches'));
    }
  });

  test('an employee is joined with nobody, whichever of the two stays', () async {
    for (final employee in [demoEmployee, demoEmployeeWithoutAccount]) {
      expect(await against(stays: employee), contains('works_here'));
      expect(await against(goes: employee), contains('works_here'));
    }
  });

  test('an employee stops a joining for a reader who sees no pay', () async {
    look = await visit.lookAs(DemoPersona.admin);
    joinings = look.read(recordJoiningsProvider) as DemoRecordJoinings;
    expect(look.read(employmentReachProvider(demoEmployeeWithoutAccount)).seesTerms, isFalse);
    expect(await against(stays: demoEmployeeWithoutAccount), contains('works_here'));
  });

  test('a role stops the record that goes, and not the one that stays', () async {
    expect(await against(), isEmpty);
    final roles = look.read(workspaceRolesRepositoryProvider) as FakeWorkspaceRoles;
    roles.assignments['demo-role-accountant']!.add(_goes);
    expect(await against(), ['works_here']);
    expect(await against(stays: _goes, goes: _stays), isNot(contains('works_here')));
  });

  test('the numbers of the customers follow the number of the last member', () async {
    final members = await look.read(workspaceRepositoryProvider).fetchMembers(ws);
    expect(([for (final m in members) m.memberNumber]..sort()).last, 'M-0009');
    final ids = {for (final m in members) if (!m.isOnlyCustomer) m.id};
    final customers = [for (final c in await look.read(billingCustomerRepositoryProvider).fetch(ws)) c.subjectId];
    // whoever is a member too keeps the number of the member
    final first = customers.takeWhile((id) => !ids.contains(id)).take(2).toList();
    final seen = await joinings.preview(ws, one: first.first, other: first.last);
    expect(seen.numbers, {first.first: 'M-0010', first.last: 'M-0011'});
  });

  test('a list of a class the desk wrote names who stays, and again who went after a separation', () async {
    final book = look.read(sessionBookingPortProvider) as DemoSessionBooking;
    await book.bookingsOf(ws, _goes);
    final booked = book.bookingsAheadOf(_goes).first;
    final session = book.sessionOf(
      (await book.bookingsOf(ws, _goes)).firstWhere((b) => b.id == booked).sessionId,
    )!;
    book.keepPlaces(
      SessionRoster(
        sessionId: session.id, startsAt: session.startsAt, endsAt: session.endsAt, state: RosterSessionState.scheduled,
        service: session.serviceName, practitioner: '', capacity: session.capacity,
        places: [RosterPlace(bookingId: booked, memberId: _goes, person: 'Desk', state: RosterPlaceState.booked)],
      ),
    );
    String holder() => book.keptPlacesOf(session.id)!.single.memberId;
    final way = (await joinings.preview(ws, one: _stays, other: _goes)).oneStays;
    final done = await joinings.join(ws, stays: _stays, goes: _goes, revision: way.revision, requestId: 'r-1');
    expect(holder(), _stays);
    await joinings.separate(ws, joiningId: done.id, requestId: 's-1');
    expect(holder(), _goes);
  });

  test('a joined member is not among the members the Overview counts', () async {
    final today = look.read(clockProvider).now();
    final month = '${today.year}-${'${today.month}'.padLeft(2, '0')}';
    Future<int?> people() async => (await look
            .read(overviewKpiRepositoryProvider)
            .figure(ws, activeMembershipsKpiId, fromMonth: month, toMonth: month))
        .people;
    final before = (await people())!;
    // only a member who left can be joined by the rules; the figure is asked about one it counted
    (look.read(workspaceRepositoryProvider) as FakeWorkspaceRepository).joinedInto[DemoPersona.member.memberId] = _stays;
    expect(await people(), before - 1);
  });
}
