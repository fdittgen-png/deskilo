// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's PayPal payout: 78.20 and 60.00 recorded by hand, 135.63 arrived. Matched, the bank has what arrived and the
// fee is a cost of 2.57; taken back, the movement is open and the fee gone. A payment just recorded on an invoice can be
// held by a payout too, cash never.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_pick.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/invoice_payment.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DemoFixture fixture;
  late ProviderContainer container;

  setUp(() async {
    fixture = DemoFixture.build(now: DateTime(2026, 6, 18, 10))..becomePersona(DemoPersona.owner);
    container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    container.listen(myPermissionsProvider, (_, _) {});
    await container.read(myMemberProvider.future);
    await pumpEventQueue();
  });

  Future<StoredBankLine> payout() async {
    final bank = container.read(bankStatementRepositoryProvider);
    for (final s in await bank.fetchStatements('ws-1')) {
      for (final l in await bank.fetchLines(s.id)) {
        if (l.remittance == 'PAYPAL TRANSFER') return l;
      }
    }
    fail('the statement holds no payout of PayPal');
  }

  test('the two payments are proposed, the fee is a cost, and all of it is taken back', () async {
    final bank = container.read(bankStatementRepositoryProvider);
    final line = await payout();
    final fits = line.tillMoney.recorded.proposedFor(line.amountCents);
    expect([for (final p in fits) p.cents], [7820, 6000]);
    await bank.matchRecordedPayments(
      line.id, paymentIds: [for (final p in fits) p.id], feeCents: 257, requestId: 'r1',
    );
    var now = await payout();
    expect((now.status, now.booked.feeCents, now.tillMoney.recorded.takenCents), (BankLineStatus.matched, 257, 13820));
    await bank.unmatchRecordedPayments(line.id, reason: 'another payout', requestId: 'r2');
    now = await payout();
    expect((now.status, now.booked.entries.length), (BankLineStatus.open, 0));
  });

  test('a payment just recorded on an invoice is offered with its number, cash is not', () async {
    final space = fixture.space(DemoSpaceKey.home);
    final open = space.money.invoices.where((i) => i.totalCents > 0 && !space.money.invoiceMatchesStore.containsKey(i.id)).take(2).toList();
    for (final (i, method) in [PaymentMethod.paypal, PaymentMethod.cash].indexed) {
      final taken = await space.money.invoiceCommands.takeInvoicePayment(InvoicePaymentRequest(
        requestId: 'pay-$i', workspaceId: 'ws-1', invoiceId: open[i].id, amountCents: 1000, method: method,
        paidOn: DateTime(2026, 6, 10), note: '',
      ));
      expect(taken.state, InvoicePaymentState.booked);
    }
    final offered = (await payout()).tillMoney.recorded.candidates;
    expect([for (final p in offered) if (p.id.startsWith('ledger-')) (p.method, p.cents, p.invoiceNumbers.single)], [
      (PaymentMethod.paypal.wireName, 1000, open.first.number),
    ]);
  });
}
