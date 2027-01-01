// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reference business's accepted quote with a paid deposit: a visitor sees the deposit, its invoice and the rest
// that is left to invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import '../../time/calendar_days.dart';
import '../data/demo_money.dart';
import '../data/fake_customer_quotes.dart';
import '../data/quotes/demo_quote_records.dart' show DemoQuote;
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

/// [quotes] of [workspaceId] with one more, accepted: its deposit is asked and paid by [payDemoQuoteDeposit].
FakeCustomerQuoteRepository seedDepositQuote(FakeCustomerQuoteRepository quotes, String workspaceId, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final index = quotes.of(workspaceId).length;
  return quotes
    ..seedSent(
      workspaceId,
      subjectId: _customer,
      lines: const [_fitOut],
      issuedOn: addCalendarDays(today, -10),
      validUntil: addCalendarDays(today, 20),
    )
    ..seedAccepted(workspaceId, index, decidedOn: addCalendarDays(today, -2));
}

bool _isFitOut(DemoQuote quote) => quote.revisions.last.lines.any((l) => l.description == _fitOut.description);

/// Issues the deposit invoice of 30 % of that quote among [quotes] into [money], and records that it was paid.
Future<void> payDemoQuoteDeposit(
  FakeCustomerQuoteRepository quotes,
  DemoMoney money,
  String workspaceId,
  DateTime now,
) => quotes.deposits.beforeTheVisit(() async {
  final quoteId = quotes.of(workspaceId).firstWhere(_isFitOut).id;
  final prepared = await quotes.deposits.prepare(
    workspaceId,
    quoteId,
    ask: const DepositShare(30),
    dueOn: addCalendarDays(DateTime(now.year, now.month, now.day), 14),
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
});
