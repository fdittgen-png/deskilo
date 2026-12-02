// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 -- the reference business's credited goods invoice: Bruno Kessler bought 10 m of installation cable on an
// invoice of its own, and brought 4 m back; the credit note cites the invoice and its line, and the 4 m are back in the
// main store, recorded as the credit note's customer return. Issued through the Demo's own commands, so the invoice, the
// credit note and the movements are what the server's would be.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show creditableLines;

import '../../../features/money/domain/standalone_invoice.dart';
import '../data/demo_money.dart';
import '../demo_dataset.dart' show demoCast;

/// The request ids the seed issues under: a second seed of the same session replays them and writes nothing twice.
const demoCreditedGoodsRequests = (
  invoice: 'demo-seed-goods-invoice',
  credit: 'demo-seed-goods-credit',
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
      dueOn: day.add(const Duration(days: 30)),
      lines: const [
        StandaloneLine(
          description: 'Installation cable',
          quantity: '10',
          unitCode: 'm',
          unitLabel: 'm',
          unitPrice: '1.35',
          supply: 'goods',
          itemId: 'demo-item-cable',
        ),
      ],
    ),
  );
  final sold = await commands.issue(
    workspaceId: workspaceId,
    draftId: saved.draftId,
    revision: saved.revision,
    requestId: demoCreditedGoodsRequests.invoice,
  );
  final invoice = money.invoices.firstWhere((i) => i.id == sold.invoiceId);
  final line = creditableLines(invoice, money.invoices).first;
  await commands.issueCreditNote(
    workspaceId: workspaceId,
    invoiceId: sold.invoiceId,
    requestId: demoCreditedGoodsRequests.credit,
    lines: [(lineId: line.lineId, quantity: '4')],
  );
}
