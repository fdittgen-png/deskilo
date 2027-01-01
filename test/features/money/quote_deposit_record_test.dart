// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit that stands on a quote and on its order, read from their pages over the Demo's own money: what is said
// of it, the invoice it opens, and the rest that is invoiced less it.
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'quote_deposit_kit.dart';

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('a quote says its paid deposit, whose invoice opens from it ($width)', (tester) async {
      final business = await DepositBusiness.open(tester);
      final deposit = business.quote.deposit!;
      await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), width);
      await scrollToDeposit(tester);
      const card = 'quote-deposit';
      expect(inDeposit(card, '1,121.04'), findsOneWidget);
      expect(inDeposit(card, 'Paid on'), findsOneWidget);
      expect(inDeposit(card, deposit.number), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapDeposit(tester, 'quote-deposit-open');
      expect(find.text('invoice ${deposit.invoiceId}'), findsOneWidget);
    });

    testWidgets('the rest is invoiced: the deduction stands below the agreed lines, then what remains ($width)', (tester) async {
      final business = await DepositBusiness.open(tester);
      await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), width);
      expect(find.text('Invoice this quote'), findsNothing);
      expect(find.text('Invoice the rest'), findsOneWidget);
      await tapDeposit(tester, 'quote-convert');
      await tapDeposit(tester, 'quote-convert-check');
      const card = 'quote-convert-document';
      // the French business writes its paper in French, whoever prepares it
      final deduction = inDeposit(card, "Moins facture d'acompte n° ${business.quote.deposit!.number}");
      expect(deduction, findsOneWidget);
      expect(
        tester.getTopLeft(deduction).dy,
        greaterThan(tester.getTopLeft(inDeposit(card, 'Fit-out of two offices')).dy),
        reason: 'the agreed lines come first',
      );
      for (final amount in ['3,114.00', '934.20', '2,179.80', '435.96', '2,615.76']) {
        expect(inDeposit(card, amount), findsOneWidget, reason: amount);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('the order of the quote says the deposit too, and its invoice is the rest ($width)', (tester) async {
      final business = await DepositBusiness.open(tester);
      final orderId = await business.orderOfQuote(tester);
      await business.show(tester, CustomerOrderScreen(orderId: orderId), width);
      expect(inDeposit('order-deposits', '1,121.04'), findsOneWidget);
      expect(inDeposit('order-deposits', 'Paid on'), findsOneWidget);
      expect(find.text('Invoice the rest'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a deposit nobody has paid says what is due and when', (tester) async {
    final business = await DepositBusiness.open(tester);
    await business.askUnpaid(tester, const DepositAmount(50000));
    await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), 390);
    await scrollToDeposit(tester);
    expect(inDeposit('quote-deposit', '500.00'), findsWidgets);
    expect(inDeposit('quote-deposit', 'Not paid yet'), findsOneWidget);
    expect(inDeposit('quote-deposit', 'Paid on'), findsNothing);
  });

  testWidgets('a deposit paid in part says what is still due', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    await business.pay(tester, asked, 20000);
    await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), 390);
    await scrollToDeposit(tester);
    expect(inDeposit('quote-deposit', 'Partly paid: '), findsOneWidget);
    expect(inDeposit('quote-deposit', '300.00'), findsOneWidget);
    expect(inDeposit('quote-deposit', 'Not paid yet'), findsNothing);
  });

  testWidgets('a deposit whose payment nobody has approved says that it waits', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    await business.pay(tester, asked, 50000, waits: true);
    await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), 390);
    await scrollToDeposit(tester);
    expect(inDeposit('quote-deposit', 'A payment waits for approval'), findsOneWidget);
    expect(inDeposit('quote-deposit', 'Paid on'), findsNothing);
  });

  testWidgets('a deposit credited in part says what came back of it', (tester) async {
    final business = await DepositBusiness.open(tester);
    await tester.runAsync(() async {
      final deposit = business.money.invoices.firstWhere((i) => i.id == business.quote.deposit!.invoiceId);
      await business.money.standaloneInvoiceCommands.issueCreditNote(
        workspaceId: depositHome,
        invoiceId: deposit.id,
        requestId: 'half-given-back',
        lines: [(lineId: deposit.lines.first.commercialLineId!, quantity: '0.5')],
      );
    });
    await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), 390);
    await scrollToDeposit(tester);
    expect(inDeposit('quote-deposit', '560.52 of it was credited'), findsOneWidget);
    expect(inDeposit('quote-deposit', '1,121.04'), findsOneWidget);
  });
}
