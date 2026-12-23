// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's match that waits for its approval, by the server's rules: the credit it kept of the payment pays nothing
// until then, a rejection takes everything back, and one whose credit already pays an invoice is refused.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/invoices.dart' show seededMoney;

void main() {
  late DemoMoney money;
  late FakeEventRepository events;
  late Invoice invoice;
  late Invoice next;
  late String payment;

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
    money.matchPolicyConfigured = true;
    invoice = money.invoices.single;
    next = invoice.copyWith(id: 'next', number: 'INV-NEXT', totalCents: 5000);
    money.invoices.add(next);
    payment = money.seedPayment(invoice.memberId, invoice.totalCents + 2000);
  });

  Future<void> match(Invoice of, String paymentId, MatchResolution resolution, {int? cents}) =>
      money.invoiceCommands.matchInvoice(
        invoiceId: of.id,
        paymentLedgerId: paymentId,
        resolution: resolution,
        note: 'agreed',
        amountCents: cents,
      );
  Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));
  LedgerEntry credit() => money.ledger.singleWhere((e) => money.creditsMade.containsKey(e.id));
  int left(String id) => money.remainingOf(money.ledger.singleWhere((e) => e.id == id));
  Future<void> decide({required bool accept}) => events.respond(events.events.last.id, accept: accept);

  test('the credit of a waiting match is on the account and pays nothing', () async {
    await match(invoice, payment, MatchResolution.overCreditNote);
    final kept = credit();
    expect(kept.amountCents, 2000);
    expect(await money.invoiceQueries.fetchWaitingCreditIds(invoice.workspaceId), {kept.id});
    await expectLater(match(next, kept.id, MatchResolution.underAccepted), refused(DkCode.dki12));
    await expectLater(
      money.invoiceCommands.applyPaymentToInvoices(
        workspaceId: invoice.workspaceId,
        paymentLedgerId: kept.id,
        allocations: [(invoiceId: next.id, amountCents: 1000)],
        note: 'agreed',
      ),
      refused(DkCode.dki12),
    );
    expect(
      money.derivedLines(invoice.memberId, kept.period).where((l) => l.label == kept.description),
      isEmpty,
      reason: 'a new invoice leaves it out',
    );
    expect(left(kept.id), 2000);
  });

  test('rejected: the invoice is open, the payment free, the credit gone', () async {
    await match(invoice, payment, MatchResolution.overCreditNote);
    await decide(accept: false);
    expect(money.invoiceMatchesStore[invoice.id], isNull);
    expect(money.creditsMade, isEmpty);
    expect(money.ledger.where((e) => e.category == LedgerCategory.adjustment), isEmpty);
    expect(left(payment), invoice.totalCents + 2000);
    await match(invoice, payment, MatchResolution.overCreditNote);
    expect(credit().amountCents, 2000, reason: 'it can be matched again');
  });

  test('approved: the invoice is paid and a person assigns the credit', () async {
    await match(invoice, payment, MatchResolution.overCreditNote);
    await decide(accept: true);
    expect(money.invoiceMatchesStore[invoice.id]!.pending, isFalse);
    expect(await money.invoiceQueries.fetchWaitingCreditIds(invoice.workspaceId), isEmpty);
    final kept = credit();
    expect(money.derivedLines(invoice.memberId, kept.period).where((l) => l.label == kept.description), isEmpty);
    await match(next, kept.id, MatchResolution.underAccepted);
    expect(left(kept.id), 0);
  });

  test('without a rule for approvals the credit is free at once', () async {
    money.matchPolicyConfigured = false;
    await match(invoice, payment, MatchResolution.overCreditNote);
    await match(next, credit().id, MatchResolution.underAccepted);
    expect(money.invoiceMatchesStore[next.id]!.paidCents, 2000);
  });

  group('a further payment of an invoice with a part paid', () {
    late String first;

    setUp(() async {
      first = money.seedPayment(invoice.memberId, 1000);
      money.matchPolicyConfigured = false;
      await match(next, first, MatchResolution.underAccepted);
      money.matchPolicyConfigured = true;
      await match(next, payment, MatchResolution.overCreditNote, cents: 4500);
    });

    test('waits: the part that stands is unchanged', () async {
      final standing = money.invoiceMatchesStore[next.id]!;
      expect((standing.paidCents, standing.pending), (1000, false));
      final parts = money.invoiceMatchPaymentsStore[next.id]!;
      expect([for (final p in parts) (p.paidCents, p.pending)], [(1000, false), (4500, true)]);
      await expectLater(match(invoice, credit().id, MatchResolution.underAccepted), refused(DkCode.dki12));
    });

    test('approved, it adds up', () async {
      await decide(accept: true);
      final whole = money.invoiceMatchesStore[next.id]!;
      expect((whole.paidCents, whole.pending, whole.paymentLedgerId), (5500, false, payment));
      expect(money.invoiceMatchPaymentsStore[next.id]!.any((p) => p.pending), isFalse);
    });

    test('rejected, only it goes', () async {
      await decide(accept: false);
      expect(money.invoiceMatchesStore[next.id]!.paidCents, 1000);
      expect([for (final p in money.invoiceMatchPaymentsStore[next.id]!) p.paidCents], [1000]);
      expect((left(payment), left(first)), (invoice.totalCents + 2000, 0));
      expect(money.creditsMade, isEmpty);
    });
  });

  test('a credit used earlier keeps its match from being rejected, and the invoice is named', () async {
    await match(invoice, payment, MatchResolution.overCreditNote);
    final kept = credit();
    // Used before the rule was there: the refusal of today would not let it.
    money.invoiceMatchesStore[next.id] = InvoiceMatch(
      invoiceId: next.id,
      paidCents: 2000,
      resolution: MatchResolution.underAccepted.wire,
      paymentLedgerId: kept.id,
      matchedAt: money.clock(),
    );
    await expectLater(
      decide(accept: false),
      throwsA(
        isA<PostgrestException>()
            .having((e) => e.code, 'code', DkCode.dki13)
            .having((e) => jsonDecode('${e.details}'), 'details', {'number': 'INV-NEXT'}),
      ),
    );
    expect(events.events.last.isPending, isTrue, reason: 'the request still waits');
    expect(events.decisions, isEmpty);
    expect(money.invoiceMatchesStore[invoice.id]!.pending, isTrue);
  });
}
