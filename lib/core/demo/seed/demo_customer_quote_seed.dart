// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the reference organisation's quotes: one sent to Atelier Lumi
// (1.5 hours of consulting, valid for a month), one draft for Hanna Weiss that
// was never sent. They are synthetic and belong to the Demo's seller space alone.
//
// #4558 -- and its credited goods invoice: Bruno Kessler bought 10 m of installation cable on an invoice of its own
// and brought 4 m back; the credit note cites the invoice and its line, and the 4 m are back in the main store as the
// credit note's customer return. Issued through the Demo's own commands, so the documents and the movements are what
// the server's would be.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show creditableLines;

import '../../../features/money/domain/quote_validity.dart';
import '../../../features/money/domain/standalone_invoice.dart';
import '../../time/calendar_days.dart';
import '../data/demo_money.dart';
import '../data/fake_customer_quotes.dart';
import '../demo_dataset.dart' show demoCast;

const _consulting = StandaloneLine(
  description: 'Consulting',
  quantity: '1.5',
  unitCode: 'hour',
  unitLabel: 'h',
  unEceCode: 'HUR',
  unitPrice: '80',
);

const _workshop = StandaloneLine(
  description: 'Workshop day',
  quantity: '1',
  unitCode: 'day',
  unitLabel: 'd',
  unEceCode: 'DAY',
  unitPrice: '650',
);

FakeCustomerQuoteRepository seedDemoCustomerQuotes(
  String workspaceId, {
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  return FakeCustomerQuoteRepository(clock: () => now)
    ..seedSent(
      workspaceId,
      subjectId: 'demo-customer-lumi',
      lines: const [_consulting],
      issuedOn: addCalendarDays(today, -5),
      validUntil: addCalendarDays(today, 25),
      extras: (notes: 'Payable within 30 days of the invoice.', amendments: const []),
    )
    ..seedDraft(
      workspaceId,
      subjectId: 'demo-customer-weiss',
      lines: const [_workshop],
      issuedOn: today,
      validUntil: const QuoteValidity().defaultEnd(today),
    )
    // a third offer the customer answered: the issuer recorded its acceptance,
    // and it waits to be invoiced
    ..seedSent(
      workspaceId,
      subjectId: 'demo-customer-nordlicht',
      lines: const [_workshop],
      issuedOn: addCalendarDays(today, -12),
      validUntil: addCalendarDays(today, 18),
    )
    ..seedAccepted(workspaceId, 2, decidedOn: addCalendarDays(today, -3));
}

/// The goods seed's request ids: a second seed of the same session replays them and writes nothing twice.
const _creditedGoodsRequests = (
  invoice: 'demo-seed-goods-invoice',
  credit: 'demo-seed-goods-credit',
);

const _cable = StandaloneLine(
  description: 'Installation cable',
  quantity: '10',
  unitCode: 'm',
  unitLabel: 'm',
  unitPrice: '1.35',
  supply: 'goods',
  itemId: 'demo-item-cable',
);

/// Issues, in [workspaceId]'s [money], the cable invoice from [goods] and its credit note; [day] is the service date.
Future<void> seedDemoCreditedGoods(
  DemoMoney money,
  DemoInvoiceGoods goods,
  String workspaceId,
  DateTime day,
) async {
  final commands = money.standaloneInvoiceCommands..goods = goods;
  final saved = await commands.saveDraft(
    workspaceId: workspaceId,
    draft: StandaloneDraft(
      subjectMemberId: demoCast[1].memberId,
      serviceDate: day,
      dueOn: addCalendarDays(day, 30),
      lines: const [_cable],
    ),
  );
  final sold = await commands.issue(
    workspaceId: workspaceId,
    draftId: saved.draftId,
    revision: saved.revision,
    requestId: _creditedGoodsRequests.invoice,
  );
  final invoice = money.invoices.firstWhere((i) => i.id == sold.invoiceId);
  final line = creditableLines(invoice, money.invoices).first;
  await commands.issueCreditNote(
    workspaceId: workspaceId,
    invoiceId: sold.invoiceId,
    requestId: _creditedGoodsRequests.credit,
    lines: [(lineId: line.lineId, quantity: '4')],
  );
}
