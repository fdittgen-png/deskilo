// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The demo pays a credit note back as the server does: whole or in parts, or kept as credit for the next invoice, with
// the same refusals, one act per request id, and a second person where the business wants one.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_book_matches.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/invoices.dart' show seededMoney;

void main() {
  late DemoMoney money;
  late Invoice note;
  late DateTime today;

  setUp(() async {
    money = await seededMoney(matched: false, events: FakeEventRepository());
    today = money.clock();
    note = money.invoices.single.copyWith(
      id: 'note',
      totalCents: -3000,
      issuedAt: today.subtract(const Duration(days: 3)),
    );
    money.invoices
      ..clear()
      ..add(note);
  });

  Future<void> pay(String request, {int? cents, DateTime? day, RefundWay? way}) => FakeInvoiceActionCommands(money)
      .settleCreditInvoice(note.id, requestId: request, amountCents: cents, day: day, way: way);

  int due() => creditNoteRefundDueCents(note, all: money.invoices, matches: money.invoiceMatchesStore);
  InvoiceLifecycle stage() => invoiceLifecycleOf(
    note,
    money.invoiceMatchesStore[note.id],
    all: money.invoices,
    matches: money.invoiceMatchesStore,
  );

  Matcher refused(String code, [String? details]) => throwsA(
    isA<PostgrestException>().having((e) => e.code, 'code', code).having((e) => e.details, 'details', details),
  );

  test('two parts: the rest stays open until everything is given back', () async {
    await pay('a', cents: 1000, day: today, way: RefundWay.cash);
    expect((due(), stage()), (2000, InvoiceLifecycle.open));
    await pay('b', cents: 2000, day: today, way: RefundWay.transfer);
    expect((due(), stage()), (0, InvoiceLifecycle.refunded));
    final parts = (await money.invoiceQueries.fetchCreditNoteRefunds(note.workspaceId))[note.id]!;
    expect([for (final p in parts) (p.amountCents, p.way, p.pending)], [
      (1000, RefundWay.cash, false),
      (2000, RefundWay.transfer, false),
    ]);
    await expectLater(pay('c', cents: 1), refused(DkCode.dki06));
  });

  test('a part recorded later with an earlier day leaves the others their numbers', () async {
    Future<List<(int, int)>> numbered() async => [
      for (final m in moneyMovesOf(note, matchesWithRefunds(
        money.invoiceMatchesStore,
        await money.invoiceQueries.fetchCreditNoteRefunds(note.workspaceId),
      )[note.id]))
        (m.cents, m.part),
    ];
    await pay('a', cents: 1000, day: today.subtract(const Duration(days: 1)), way: RefundWay.cash);
    await pay('b', cents: 500, day: today, way: RefundWay.transfer);
    expect(await numbered(), [(1000, 1), (500, 2)]);
    await pay('c', cents: 700, day: today.subtract(const Duration(days: 2)), way: RefundWay.cash);
    expect(await numbered(), [(700, 3), (1000, 1), (500, 2)]);
  });

  test('kept as credit: no money goes out, the customer has a credit', () async {
    await pay('a', cents: 3000, day: today, way: RefundWay.credit);
    final entry = money.ledger.last;
    expect((entry.kind, entry.category, entry.amountCents), (LedgerKind.credit, LedgerCategory.adjustment, 3000));
    expect((due(), stage()), (0, InvoiceLifecycle.refunded));
  });

  test('a repeated request id pays once', () async {
    await pay('a', cents: 1000);
    await pay('a', cents: 1000);
    expect(due(), 2000);
  });

  test('the refusals', () async {
    await expectLater(pay('a', cents: 0), refused(DkCode.dkb02, 'refund_amount'));
    await expectLater(pay('b', cents: 3001), refused(DkCode.dk409));
    await expectLater(
      pay('c', cents: 1, day: today.add(const Duration(days: 1))),
      refused(DkCode.dkb02, 'refund_day_future'),
    );
    await expectLater(
      pay('d', cents: 1, day: today.subtract(const Duration(days: 4))),
      refused(DkCode.dkb02, 'refund_day_before'),
    );
    expect(money.invoiceMatchesStore, isEmpty);
  });

  test('where a second person decides, the payout waits and asks once', () async {
    money.refundPolicyConfigured = true;
    await expectLater(pay('a', cents: 1000), throwsA(isA<PendingValidationException>()));
    await expectLater(pay('a', cents: 1000), throwsA(isA<PendingValidationException>()));
    expect(due(), 3000);
    final receipt = await money.invoiceQueries.invoiceCommandOutcome(workspaceId: note.workspaceId, requestId: 'a');
    expect(receipt.state, CommandReceiptState.pending);
    await expectLater(pay('b', cents: 1000), refused(DkCode.dki06));
  });

  group('a rule with a limit of 100.00', () {
    setUp(() {
      note = note.copyWith(totalCents: -11000);
      money.invoices
        ..clear()
        ..add(note);
      money
        ..refundPolicyConfigured = true
        ..refundPolicyMinCents = 10000;
    });

    test('a payout below it is paid at once', () async {
      await pay('a', cents: 4000);
      expect(due(), 7000);
    });

    test('a second part waits when both together reach it', () async {
      await pay('a', cents: 4000);
      await expectLater(pay('b', cents: 7000), throwsA(isA<PendingValidationException>()));
      expect(due(), 7000);
    });
  });

  group('the decision of the second person', () {
    late FakeEventRepository events;

    setUp(() {
      events = money.eventRepository!;
      wireDecisionEffects(
        events,
        reservations: FakeReservationRepository(),
        workspaces: FakeWorkspaceRepository.withWorkspace(),
        money: money,
        now: () => today,
      );
    });

    Future<void> asked(String request, {int? cents, RefundWay? way}) =>
        expectLater(pay(request, cents: cents, day: today, way: way), throwsA(isA<PendingValidationException>()));
    WorkspaceEvent open() => events.events.singleWhere((e) => e.isPending);

    test('approved, a payout is paid as it was asked for', () async {
      money.refundPolicyConfigured = true;
      await asked('a', cents: 1000, way: RefundWay.cash);
      await events.respond(open().id, accept: true);
      final part = money.creditNoteRefundsStore[note.id]!.single;
      expect((part.amountCents, part.way, part.pending), (1000, RefundWay.cash, false));
      expect((due(), money.ledger.last.category), (2000, LedgerCategory.refund));
    });

    test('refused, nothing is paid and the amount can be paid back again', () async {
      money.refundPolicyConfigured = true;
      final entries = money.ledger.length;
      await asked('a', cents: 1000);
      await events.respond(open().id, accept: false);
      expect((due(), money.ledger.length, money.creditNoteRefundsStore.length), (3000, entries, 0));
      await asked('b', cents: 3000);
      await events.respond(open().id, accept: true);
      expect(due(), 0);
    });

    test('a part that waits as a payment counts once it is approved', () async {
      money.matchPolicyConfigured = true;
      await pay('a', cents: 1000, day: today, way: RefundWay.transfer);
      expect(money.invoiceMatchesStore[note.id]!.pending, isTrue);
      await events.respond(open().id, accept: true);
      expect((due(), money.invoiceMatchesStore[note.id]!.paidCents), (2000, 1000));
      // a further part waits beside the sum that stands
      await pay('b', cents: 2000, day: today, way: RefundWay.credit);
      expect(due(), 2000);
      await events.respond(open().id, accept: true);
      expect((due(), money.invoiceMatchesStore[note.id]!.paidCents), (0, 3000));
      expect(money.ledger.last.kind, LedgerKind.credit);
    });

    test('a part that waits as a payment goes when it is refused', () async {
      money.matchPolicyConfigured = true;
      await pay('a', cents: 1000, day: today, way: RefundWay.transfer);
      await events.respond(open().id, accept: false);
      expect((due(), money.invoiceMatchesStore.length, money.creditNoteRefundsStore[note.id]!.length), (3000, 0, 0));
      await pay('b', cents: 1000, day: today, way: RefundWay.transfer);
      expect(open().payload['amount_cents'], 1000);
    });
  });

  test('the books of the Demo read the parts and what a kept credit paid', () async {
    final next = note.copyWith(id: 'next', totalCents: 5000);
    money.invoices.add(next);
    await pay('a', cents: 1000, day: today, way: RefundWay.cash);
    await pay('b', cents: 2000, day: today, way: RefundWay.credit);
    await money.invoiceCommands.matchInvoice(
      invoiceId: next.id,
      paymentLedgerId: money.ledger.last.id,
      resolution: MatchResolution.underAccepted,
      note: 'the rest follows',
    );
    final books = demoBookMatches(money);
    expect([for (final p in moneyMovesOf(note, books[note.id])) (p.cents, p.out)], [(1000, true)]);
    expect((books[next.id]!.paidCents, books[next.id]!.keptCreditCents), (2000, 2000));
    expect(moneyMovesOf(next, books[next.id]), isEmpty);
  });
}
