// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reference business's accepted quote with a paid deposit: a visitor sees the deposit, its invoice and the rest
// that is left to invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import '../../../features/money/domain/quote_deposit.dart';
import '../../time/calendar_days.dart';
import '../data/demo_money.dart';
import '../data/fake_customer_quotes.dart';
import '../data/quotes/demo_quotes_domain.dart';

/// Who accepted the quote.
const _customer = 'demo-customer-lumi';

/// The work that was offered: 3,114.00 before VAT.
const _fitOut = StandaloneLine(
  description: 'Fit-out of two offices',
  quantity: '1',
  unitCode: 'unit',
  unitLabel: 'unit',
  unEceCode: 'C62',
  unitPrice: '3114.00',
);

/// [quotes] of [workspaceId], whose money is [money], with one more: accepted, and its deposit of 30 % asked and paid
/// at the first read of the quotes.
FakeCustomerQuoteRepository seedDepositQuote(
  FakeCustomerQuoteRepository quotes,
  DemoMoney money,
  String workspaceId,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final index = quotes.of(workspaceId).length;
  quotes
    ..seedSent(
      workspaceId,
      subjectId: _customer,
      lines: const [_fitOut],
      issuedOn: addCalendarDays(today, -10),
      validUntil: addCalendarDays(today, 20),
    )
    ..seedAccepted(workspaceId, index, decidedOn: addCalendarDays(today, -2))
    ..onFirstRead = () async {
      final quoteId = quotes.of(workspaceId).elementAt(index).id;
      final prepared = await quotes.deposits.prepare(
        workspaceId,
        quoteId,
        ask: const DepositShare(30),
        dueOn: addCalendarDays(today, 14),
      );
      final issued = await quotes.deposits.issue(
        workspaceId,
        quoteId,
        draftRevision: prepared.draftRevision,
        requestId: 'demo-seed-quote-deposit',
      );
      await money.invoiceCommands.matchInvoice(
        invoiceId: issued.invoiceId,
        paymentLedgerId: money.seedPayment(_customer, prepared.acceptedTotalCents),
        resolution: MatchResolution.exact,
      );
    };
  return quotes;
}
