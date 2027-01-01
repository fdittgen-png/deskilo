// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1913 — an issuer can hold the reminders of an invoice (a dispute, a
// wrong person, insolvency) and release the hold; while it holds, the
// sheet says so and no reminder goes out by hand. An invoice whose due
// date was never agreed says that reminders wait for a review.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/invoices.dart';

/// An OPEN invoice's page, from the invoicing home (#3587).
Future<void> _openOpenInvoice(WidgetTester tester, String id) =>
    openInvoice(tester, id);

void main() {
  testWidgets('hold with a reason, see it, release it', (tester) async {
    final money = await seededMoney(matched: false);
    final invoice = money.invoices.single;
    await pumpInvoices(tester, money: money);
    await _openOpenInvoice(tester, invoice.id);

    // #3587 R1-d — the page's More, under Reminders.
    await openInvoicePageMore(tester);
    expect(find.text('Hold reminders'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('invoice-more-hold')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('dunning-hold-dispute')));
    await tester.enterText(
      find.byKey(const ValueKey('dunning-hold-note')),
      'contests the hours',
    );
    await tester.tap(find.byKey(const ValueKey('dunning-hold-confirm')));
    await tester.pumpAndSettle();
    expect(money.dunningHolds[invoice.id], 'dispute');

    // A held invoice is not reminded by hand either.
    await expectLater(money.invoiceCommands.remindInvoice(invoice.id, requestId: 'remind-1'), throwsStateError);

    await _openOpenInvoice(tester, invoice.id);
    // The page's "now" line says the reminders are held, and why.
    expect(find.textContaining('Reminders on hold:'), findsOneWidget);
    await openInvoicePageMore(tester);
    expect(find.text('Release the hold'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('invoice-more-hold')));
    await tester.pumpAndSettle();
    expect(money.dunningHolds.containsKey(invoice.id), isFalse);
  });

  testWidgets('a due date nobody agreed to says reminders wait for review',
      (
    tester,
  ) async {
    final money = await seededMoney(matched: false);
    money.invoices[0] = money.invoices[0].copyWith(
      dueOn: DateTime(2026, 3, 2),
      maturityBasis: 'default_term',
    );
    final Invoice invoice = money.invoices.single;
    await pumpInvoices(tester, money: money);
    await _openOpenInvoice(tester, invoice.id);
    // A quiet line in the summary, under the due date.
    final note = find.byKey(const ValueKey('invoice-page-term-note'));
    expect(note, findsOneWidget);
    expect(
      tester.widget<Text>(note).data,
      contains('No agreed payment term was recorded'),
    );
  });
}
