// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A drink that waited for the person's yes while the bill of its month went out, in the Demo: the acceptance puts it onto
// the next bill with the day it was taken on, as the server does.
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/money/domain/member_account_commands.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/linked_invoices.dart' show soldTo;

void main() {
  late FakeEventRepository events;
  late DemoMoney money;

  setUp(() {
    const me = Member(id: 'owner', workspaceId: 'ws-1', userId: 'user-owner', isAdmin: true, isOwner: true, status: MemberStatus.active);
    const clara = Member(id: 'member-1', workspaceId: 'ws-1', userId: 'user-1', isAdmin: false, isOwner: false, status: MemberStatus.active);
    events = FakeEventRepository(actor: () => me.id, decider: () => clara);
    money = DemoMoney(events: events)
      ..services.clear()
      ..services.add(const ServiceItem(id: 'svc-drink', workspaceId: 'ws-1', name: 'Drink', priceCents: 250, active: true));
    money.ledger.clear();
    money.invoices.clear();
    wireDecisionEffects(events,
        reservations: FakeReservationRepository(), workspaces: FakeWorkspaceRepository.withWorkspace(), money: money, now: money.clock);
  });

  /// Files one drink for the month [period] and gives the id of its entry.
  Future<String> drink(String period) => money.accountCommands.recordServiceCharge(ServiceChargeRequest(
        workspaceId: 'ws-1',
        subjectMemberId: 'member-1',
        serviceId: 'svc-drink',
        quantity: 1,
        period: period,
        requestId: 'r-1',
        expectedUnitCents: 250,
      ));
  void bill(String period) => money.invoices.add(soldTo('member-1').copyWith(period: period, kind: InvoiceKind.usage));

  test('accepted after the bill went out, it stands on the next one with its day', () async {
    final id = await drink('2027-01');
    bill('2027-01');
    await events.respond(id, accept: true);
    final entry = money.ledger.single;
    expect((entry.period, entry.amountCents), ('2027-02', 250));
    expect(entry.occurredOn, isNotNull);
  });

  test('accepted while its month is open, it stays there', () async {
    await events.respond(await drink('2027-01'), accept: true);
    expect((money.ledger.single.period, money.ledger.single.occurredOn), ('2027-01', null));
  });

  test('refused, it stands on no bill', () async {
    final id = await drink('2027-01');
    bill('2027-01');
    await events.respond(id, accept: false);
    expect(money.ledger, isEmpty);
  });
}
