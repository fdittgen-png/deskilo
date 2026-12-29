// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Giving up the rest of an invoice in the Demo, as the server decides it: approved, the match says so and nothing is owed
// any more; refused, everything stays; and while a payment waits it is neither asked for nor approved.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/fake_event_repository.dart';
import '../../helpers/screens/invoices.dart' show seededMoney;

/// A refusal with [code].
Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

void main() {
  late FakeEventRepository events;
  late DemoMoney money;
  late Invoice invoice;

  setUp(() async {
    events = FakeEventRepository();
    money = await seededMoney(matched: false, events: events);
    wireDecisionEffects(
      events,
      reservations: FakeReservationRepository(),
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      money: money,
      now: money.clock,
    );
    money.invoices.add(money.invoices.first.copyWith(id: 'part', number: 'P-1', totalCents: 10000));
    invoice = money.invoices.last;
    money.invoiceMatchesStore['part'] = InvoiceMatch(
      invoiceId: 'part',
      paidCents: 4000,
      resolution: 'under_accepted',
      matchedAt: money.clock(),
    );
  });

  /// Decides the request [id] by somebody other than who asked.
  Future<void> decide(String id, {required bool accept}) async {
    events.respondingMemberId = 'member-2';
    await events.respond(id, accept: accept);
  }

  /// A further payment of 20.00 that waits for its approval.
  void payMore() {
    money.invoiceMatchPaymentsStore['part'] = [
      money.invoiceMatchesStore['part']!,
      InvoiceMatch(
        invoiceId: 'part',
        paidCents: 2000,
        resolution: 'under_accepted',
        matchedAt: money.clock(),
        status: MatchStatus.pending.wire,
        eventId: 'more',
      ),
    ];
    events.events.add(
      WorkspaceEvent(
        id: 'more',
        workspaceId: 'ws-1',
        type: EventType.invoicePayment,
        action: EventAction.created,
        actorMemberId: 'member-1',
        subjectMemberId: 'member-1',
        payload: const {'invoice_id': 'part', 'paid_cents': 2000, 'resolution': 'under_accepted', 'additional': true},
        status: EventStatus.pending,
        createdAt: money.clock(),
      ),
    );
  }

  test('approved, the rest is given up: 40.00 paid, 60.00 given up, nothing to collect', () async {
    final id = await events.requestInvoiceWriteoff('part');
    expect(money.invoiceMatchesStore['part']!.writeoffAt, isNull, reason: 'asked is not decided');
    await decide(id, accept: true);
    final match = money.invoiceMatchesStore['part']!;
    expect((match.writeoffAt, match.paidCents), (money.clock(), 4000));
    final balance = demoInvoiceBalance(money, invoice);
    expect((balance.paid, balance.givenUp, balance.toCollect), (4000, 6000, 0));
  });

  test('refused, the rest is owed as before', () async {
    final id = await events.requestInvoiceWriteoff('part');
    await decide(id, accept: false);
    expect(money.invoiceMatchesStore['part']!.writeoffAt, isNull);
    expect(demoInvoiceBalance(money, invoice).toCollect, 6000);
  });

  test('while a payment waits it is not asked for', () async {
    payMore();
    await expectLater(events.requestInvoiceWriteoff('part'), _refused(DkCode.dki17));
    expect(events.events.where((e) => e.type == EventType.invoiceWriteoff), isEmpty);
  });

  test('asked before the payment came, it is not approved until that is decided', () async {
    final id = await events.requestInvoiceWriteoff('part');
    payMore();
    await expectLater(decide(id, accept: true), _refused(DkCode.dki17));
    expect(events.events.firstWhere((e) => e.id == id).isPending, isTrue, reason: 'it goes on waiting');
    expect(money.invoiceMatchesStore['part']!.writeoffAt, isNull);
    // the payment refused, the rest can be given up again
    await decide('more', accept: false);
    await decide(id, accept: true);
    expect(demoInvoiceBalance(money, invoice).givenUp, 6000);
  });
}
