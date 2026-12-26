// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A credit note that comes to exactly zero, because it gives the deposit back in the same amount as the work: it reads as a
// credit note in the register's figures, on its page and on the page of its invoice.
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'quote_deposit_kit.dart';

/// Credits as much of the final invoice as the deposit it takes off: 1,121.04 less 1,121.04.
Future<({Invoice note, Invoice rest})> _creditToZero(WidgetTester tester, DepositBusiness business) async {
  final rest = await business.invoiceRest(tester);
  late final Invoice note;
  await tester.runAsync(() async {
    final made = await business.money.standaloneInvoiceCommands.issueCreditNote(
      workspaceId: depositHome,
      invoiceId: rest.id,
      requestId: 'to-zero',
      lines: [
        for (final l in rest.lines) (lineId: l.commercialLineId!, quantity: l.amountCents > 0 ? '0.3' : '1'),
      ],
    );
    note = business.money.invoices.firstWhere((i) => i.id == made.invoiceId);
  });
  expect(note.totalCents, 0);
  return (note: note, rest: rest);
}

void main() {
  testWidgets('it is taken off its invoice, never an open invoice of zero', (tester) async {
    final business = await DepositBusiness.open(tester);
    final (:note, :rest) = await _creditToZero(tester, business);
    final all = business.money.invoices;
    expect(invoiceLifecycleOf(note, null, all: all), InvoiceLifecycle.takenOffInvoice);
    expect(liveCreditNotesOf(rest, all).map((c) => c.id), [note.id]);
    expect(invoiceBalanceOf(rest, null, all: all).stillDueCents, rest.totalCents);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('its page and the page of its invoice say a credit note ($width)', (tester) async {
      final business = await DepositBusiness.open(tester);
      final (:note, :rest) = await _creditToZero(tester, business);
      await business.show(tester, InvoicePage(invoiceId: note.id), width);
      // a phone's bar has room for the number alone
      expect(find.textContaining(width < 600 ? note.number : 'Credit note ${note.number}'), findsWidgets);
      expect(find.byKey(const ValueKey('invoice-page-receive')), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('invoice-story-invoice-${rest.id}')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(ValueKey('invoice-story-invoice-${rest.id}')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the page of its invoice tells of it', (tester) async {
    final business = await DepositBusiness.open(tester);
    final (:note, :rest) = await _creditToZero(tester, business);
    await business.show(tester, InvoicePage(invoiceId: rest.id), 390);
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('invoice-story-credit-${note.id}')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(ValueKey('invoice-story-credit-${note.id}')), findsOneWidget);
  });
}
