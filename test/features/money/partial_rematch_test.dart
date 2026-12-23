// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Additional payments onto a PARTIALLY PAID invoice (#506): matched
// against the REMAINING amount — maybe until fully paid, maybe the
// rest is written off (#504).

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/money/demo_book_matches.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/refusal_matchers.dart';
import '../../helpers/screens/invoice_writeoff.dart' show partialMatch;
import '../../helpers/screens/invoices.dart' show seededMoney;
import '../../helpers/test_clock.dart';

void main() {
  test('a second payment covering the REMAINDER settles the invoice — '
      'the aggregate flips to exact and the lifecycle to paid (#506)',
      () async {
    final money = await seededMoney(matched: false);
    final invoice = money.invoices.single; // €250.00
    // €10.00 paid so far; the rest arrives as a second payment.
    money.invoiceMatchesStore[invoice.id] =
        partialMatch(invoice.id).copyWith(paidCents: 1000);
    final paymentId =
        money.seedPayment(invoice.memberId, invoice.totalCents - 1000);

    await money.invoiceCommands.matchInvoice(
      invoiceId: invoice.id,
      paymentLedgerId: paymentId,
      resolution: MatchResolution.exact,
    );

    final match = money.invoiceMatchesStore[invoice.id]!;
    expect(match.paidCents, invoice.totalCents);
    expect(match.resolution, 'exact');
    expect(money.usedPaymentCents[paymentId], isNotNull);
  });

  test('a second payment SMALLER than the remainder keeps the invoice '
      'partial — the aggregate grows (#506)', () async {
    final money = await seededMoney(matched: false);
    final invoice = money.invoices.single;
    money.invoiceMatchesStore[invoice.id] =
        partialMatch(invoice.id).copyWith(paidCents: 1000);
    final paymentId = money.seedPayment(invoice.memberId, 500);

    await money.invoiceCommands.matchInvoice(
      invoiceId: invoice.id,
      paymentLedgerId: paymentId,
      resolution: MatchResolution.underAccepted,
      note: 'second instalment',
    );

    final match = money.invoiceMatchesStore[invoice.id]!;
    expect(match.paidCents, 1500);
    expect(match.resolution, 'under_accepted');
  });

  test('the books and the tax return hold each payment on its own day', () async {
    final money = await seededMoney(matched: false);
    final invoice = money.invoices.single;
    final first = DateTime(2026, 3, 5, 10);
    money.invoiceMatchesStore[invoice.id] = partialMatch(
      invoice.id,
    ).copyWith(paidCents: 1000, matchedAt: first);
    await money.invoiceCommands.matchInvoice(
      invoiceId: invoice.id,
      paymentLedgerId: money.seedPayment(invoice.memberId, 500),
      resolution: MatchResolution.underAccepted,
      note: 'second instalment',
    );

    final second = money.invoiceMatchesStore[invoice.id]!.matchedAt;
    expect(second.isAfter(first), isTrue);
    final receipts = demoBookMatches(money)[invoice.id]!.receipts!;
    expect(receipts.map((r) => (r.cents, r.part)), [(1000, 1), (500, 2)]);
    expect(receipts.first.day, isNot(receipts.last.day));
    final told = await money.invoiceQueries.fetchInvoiceInstalments('ws-1');
    expect(told[invoice.id]!.map((p) => (p.on, p.cents)), [
      (first, 1000),
      (second, 500),
    ]);
  });

  test('the amount rules compare against the REMAINDER, not the total '
      '(#506)', () async {
    final money = await seededMoney(matched: false);
    final invoice = money.invoices.single;
    money.invoiceMatchesStore[invoice.id] =
        partialMatch(invoice.id).copyWith(paidCents: 1000);
    // A payment equal to the ORIGINAL total is no longer 'exact' — the
    // remainder is smaller now.
    final paymentId =
        money.seedPayment(invoice.memberId, invoice.totalCents);

    await expectLater(
      money.invoiceCommands.matchInvoice(
        invoiceId: invoice.id,
        paymentLedgerId: paymentId,
        resolution: MatchResolution.exact,
      ),
      throwsStateError,
    );
  });

  test('a written-off or fully matched invoice refuses further '
      'payments (#506)', () async {
    final money = await seededMoney(matched: false);
    final invoice = money.invoices.single;
    money.invoiceMatchesStore[invoice.id] =
        partialMatch(invoice.id, writeoffAt: kTestNow)
            .copyWith(paidCents: 1000);
    final paymentId =
        money.seedPayment(invoice.memberId, invoice.totalCents - 1000);

    await expectLater(
      money.invoiceCommands.matchInvoice(
        invoiceId: invoice.id,
        paymentLedgerId: paymentId,
        resolution: MatchResolution.exact,
      ),
      throwsRefusal(DkCode.dki06),
    );
  });

}
