// SPDX-License-Identifier: AGPL-3.0-or-later
//
// From when a customer's payment counts in the Demo: the cases of the server's own test (935, 937), with the same answers.
import 'package:deskilo/core/demo/data/bank_unmatch_in.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/money/domain/invoice_payment.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/invoices.dart' show seededMoney;

/// Someone of the space: the owner enters, the second person approves.
Member _member(String id, {bool admin = true}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: 'user-$id',
  isAdmin: admin,
  isOwner: admin,
  status: MemberStatus.active,
);

void main() {
  late FakeEventRepository events;
  late DemoMoney money;
  late Member me;
  late DateTime today;
  late int request;

  /// Day [n] of last month.
  DateTime last(int n) => DateTime(today.year, today.month - 1, n);

  /// An invoice of 600.00, issued on the 20th of last month at ten.
  void invoice(String id) => money.invoices.add(
    money.invoices.first.copyWith(
      id: id,
      number: 'D-$id',
      totalCents: 60000,
      memberId: 'member-1',
      issuedAt: last(20).add(const Duration(hours: 10)),
    ),
  );

  setUp(() async {
    me = _member('owner');
    request = 0;
    events = FakeEventRepository(actor: () => me.id, decider: () => me)
      ..people = () => [
        for (final m in [me, _member('second'), _member('member-1', admin: false)])
          (member: m, name: m.id, rights: m.isOwner ? {...WorkspacePermission.values} : const {}),
      ];
    money = await seededMoney(matched: false, events: events);
    wireDecisionEffects(
      events,
      reservations: FakeReservationRepository(),
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      money: money,
      now: money.clock,
    );
    today = money.clock();
    invoice('a');
  });

  /// A transfer of [cents] that came [on] a day is entered today.
  Future<InvoicePaymentTaken> pay(int cents, DateTime on, {String of = 'a'}) => money.invoiceCommands.takeInvoicePayment(
    InvoicePaymentRequest(
      requestId: 'r${++request}',
      workspaceId: 'ws-1',
      invoiceId: of,
      amountCents: cents,
      method: PaymentMethod.bankTransfer,
      paidOn: on,
    ),
  );

  /// The day a moment falls on: month and day.
  String day(DateTime? at) => at == null ? 'none' : '${at.month}-${at.day}';
  String matched([String id = 'a']) => day(money.invoiceMatchesStore[id]?.matchedAt);
  List<String> parts() => [
    for (final p in money.invoiceMatchPaymentsStore['a'] ?? const <InvoiceMatch>[]) '${day(p.matchedAt)} ${p.paidCents}',
  ];

  test('in the Demo a transfer of the 28th entered in the next month counts in the month it came', () async {
    await pay(60000, last(28));
    expect(matched(), day(last(28)));
  });

  test('parts count on their own days, also entered in the wrong order; the match has the day of the last', () async {
    await pay(40000, last(28));
    await pay(20000, last(25));
    expect(parts(), ['${day(last(28))} 40000', '${day(last(25))} 20000']);
    expect(matched(), day(last(28)));
  });

  test('a payment that waits counts from its day once it is approved, or from the approval where that day is closed by then', () async {
    money.matchPolicyConfigured = true;
    final first = await pay(20000, last(25));
    me = _member('second');
    await events.respond(first.waitingEventId!, accept: true);
    expect(matched(), day(last(25)));
    me = _member('owner');
    final rest = await pay(40000, last(28));
    money.booksClosedOn = (d) => d.isBefore(DateTime(today.year, today.month));
    me = _member('second');
    await events.respond(rest.waitingEventId!, accept: true);
    expect(parts(), ['${day(last(25))} 20000', '${day(today)} 40000']);
    expect(matched(), day(today));
  });

  test('money that came before the invoice counts from the invoice, just after it', () async {
    await pay(60000, last(12));
    expect(matched(), day(last(20)));
    expect(money.invoiceMatchesStore['a']!.matchedAt.isAfter(last(20).add(const Duration(hours: 10))), isTrue);
  });

  test('a day whose books are closed: the payment counts from today', () async {
    // the money was on the account before the closing; it is put on the invoice after it
    await pay(70000, last(28));
    invoice('b');
    money.booksClosedOn = (d) => d.isBefore(DateTime(today.year, today.month));
    final credit = money.ledger.last;
    await money.invoiceCommands.matchInvoice(
      invoiceId: 'b',
      paymentLedgerId: credit.id,
      resolution: MatchResolution.underAccepted,
      note: 'the rest',
      amountCents: 10000,
    );
    expect(matched('b'), day(today));
  });

  test('a day whose VAT return is filed: the payment counts from today', () async {
    money.vatDeclarations.add(
      VatDeclaration(
        id: 'filed',
        workspaceId: 'ws-1',
        periodStart: last(1),
        periodEnd: DateTime(today.year, today.month, 0),
        status: 'filed',
        lines: const [],
        totalNetCents: 0,
        totalVatCents: 0,
        currency: 'EUR',
        invoiceCount: 0,
        createdAt: today,
      ),
    );
    await pay(60000, last(28));
    expect(matched(), day(today));
  });

  test('the part of an open day is undone while an earlier one stands in a closed month: the match has its day again', () async {
    await pay(20000, last(28));
    await pay(40000, DateTime(today.year, today.month, today.day));
    final target = demoUnmatchPart(
      money: money,
      invoiceId: 'a',
      paymentId: money.ledger.last.id,
      closedThrough: DateTime(today.year, today.month, 0),
    );
    demoApplyUnmatch(money, target, 'owner', today, reason: 'wrong');
    expect(matched(), day(last(28)));
    expect(money.invoiceMatchesStore['a']!.paidCents, 20000);
  });
}
