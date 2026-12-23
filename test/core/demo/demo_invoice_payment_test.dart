// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A payment recorded on its invoice in one step, in the Demo, with the amounts of the server's own test
// (973_take_invoice_payment): 405.00 in four invoices, a part, an excess, the same request twice, and a second person.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/money/domain/invoice_payment.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/invoices.dart' show seededMoney;

/// The customer of every invoice here.
const _customer = 'member-1';

Member _member(String id, {bool owner = false}) =>
    Member(id: id, workspaceId: 'ws-1', userId: 'user-$id', isAdmin: owner, isOwner: owner, status: MemberStatus.active);

DemoSpacePerson _person(Member member) =>
    (member: member, name: member.id, rights: member.isOwner ? {...WorkspacePermission.values} : const {});

void main() {
  late FakeEventRepository events;
  late DemoMoney money;
  late Member me;
  late List<Member> people;

  setUp(() async {
    me = _member('owner', owner: true);
    people = [me, _member(_customer)];
    events = FakeEventRepository(actor: () => me.id, decider: () => me)..people = () => [...people.map(_person)];
    money = await seededMoney(matched: false, events: events);
    wireDecisionEffects(
      events,
      reservations: FakeReservationRepository(),
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      money: money,
      now: money.clock,
    );
  });

  /// Issues an invoice of [cents] to [to].
  void invoice(String id, int cents, {String to = _customer}) =>
      money.invoices.add(money.invoices.first.copyWith(id: id, number: 'P-$id', totalCents: cents, memberId: to));
  Future<InvoicePaymentTaken> take(
    String request,
    String invoice,
    int cents, {
    PaymentMethod method = PaymentMethod.cash,
    DateTime? on,
  }) => money.invoiceCommands.takeInvoicePayment(
    InvoicePaymentRequest(
      requestId: request,
      workspaceId: 'ws-1',
      invoiceId: invoice,
      amountCents: cents,
      method: method,
      paidOn: on,
    ),
  );
  String said(InvoicePaymentTaken a) =>
      '${a.state.wire} ${a.matchedCents} ${a.dueAfterCents} ${a.excessCents}${a.replayed ? ' again' : ''}';
  List<int> booked() => [
    for (final e in money.ledger)
      if (e.category == LedgerCategory.payment) e.amountCents,
  ];
  Matcher refused(String code) => throwsA(isA<Refusal>().having((e) => e.code, 'code', code));
  void rule(String type, {bool own = false}) => events.policies
    ..clear()
    ..add(ValidationPolicy.defaults('ws-1', type).copyWith(ownerMaySelfValidate: own));

  test('405.00 in four invoices, cash today: each is paid by one payment', () async {
    for (final (i, cents) in [12000, 10500, 9000, 9000].indexed) {
      invoice('$i', cents);
      expect(said(await take('r$i', '$i', cents)), 'booked $cents 0 0');
      expect(money.invoiceMatchesStore['$i']?.resolution, MatchResolution.exact.name);
    }
    expect(booked(), [12000, 10500, 9000, 9000]);
    expect(events.events.last.payload['method'], 'cash');
    await expectLater(take('r9', '0', 100), refused(DkCode.dki06));
  });

  test('a part leaves the rest due, and what is above it stays a credit', () async {
    invoice('a', 10000);
    expect(said(await take('r1', 'a', 4000, method: PaymentMethod.card)), 'booked 4000 6000 0');
    final rest = await take('r2', 'a', 7500, method: PaymentMethod.cheque);
    expect(said(rest), 'booked 6000 0 1500');
    expect(money.remainingOf(money.ledger.singleWhere((e) => e.id == rest.paymentId)), 1500);
  });

  test('the same request books nothing twice, and with other values it is refused', () async {
    invoice('a', 10000);
    invoice('b', 10000);
    final first = await take('r1', 'a', 4000);
    final again = await take('r1', 'a', 4000);
    expect(said(again), 'booked 4000 6000 0 again');
    expect(again.paymentId, first.paymentId);
    await expectLater(take('r1', 'b', 4000), refused(DkCode.dkg30));
    expect(booked(), [4000]);
  });

  test('what cannot be recorded is refused and books nothing', () async {
    invoice('a', 10000);
    await expectLater(take('r1', 'none', 100), refused(DkCode.dkb02));
    await expectLater(take('r2', 'a', 0), refused(DkCode.dkc07));
    final tomorrow = money.clock().add(const Duration(days: 1));
    await expectLater(take('r3', 'a', 100, on: tomorrow), refused(DkCode.dkc17));
    expect(booked(), isEmpty);
  });

  test('a rule for the payments of invoices: the payment is booked and its match waits', () async {
    money.matchPolicyConfigured = true;
    invoice('a', 10000);
    final answer = await take('r1', 'a', 12000);
    expect(said(answer), 'waiting 10000 0 2000');
    expect(answer.paymentId, isNotNull);
    expect(events.events.map((e) => e.id), contains(answer.waitingEventId));
    await expectLater(take('r2', 'a', 100), refused(DkCode.dki06));
  });

  test('a rule for payments: nothing is booked before a second person approves it', () async {
    rule('payment');
    people.add(_member('second', owner: true));
    invoice('a', 10000);
    invoice('b', 10000);
    final whole = await take('r1', 'a', 12000);
    expect(said(whole), 'waiting 10000 0 2000');
    expect(whole.paymentId, isNull);
    expect(booked(), isEmpty);
    await expectLater(take('r2', 'a', 5000), refused(DkCode.dkc06));
    final part = await take('r3', 'b', 4000);
    me = people.last;
    await events.respond(whole.waitingEventId!, accept: true);
    await events.respond(part.waitingEventId!, accept: true);
    expect(money.invoiceMatchesStore['a']?.paidCents, 10000);
    expect(money.invoiceMatchesStore['b']?.paidCents, 4000);
    expect(booked(), [12000, 4000]);
  });

  test("one's own invoice waits for a second person where there is one", () async {
    for (final id in ['a', 'b', 'c']) {
      invoice(id, 10000, to: me.id);
    }
    expect(said(await take('r1', 'a', 10000)), 'booked 10000 0 0', reason: 'an owner alone in the business');
    people.add(_member('second', owner: true));
    final waits = await take('r2', 'b', 13000);
    expect(said(waits), 'waiting 10000 0 3000');
    expect(waits.paymentId, isNull);
    expect(booked(), [10000]);
    rule('payment', own: true);
    expect(said(await take('r3', 'c', 10000)), 'booked 10000 0 0', reason: 'the rule lets owners validate their own');
  });
}
