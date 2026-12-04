// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- the Demo's goods delivered on deliveries of their own: twenty mugs invoiced to a customer, twelve delivered,
// eight still to deliver. The invoice took nothing out of the store at its issue; the
// delivery took the twelve out.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;

import '../../../features/money/domain/goods_delivery.dart';
import '../../../features/money/domain/standalone_invoice.dart';
import '../../time/calendar_days.dart';
import '../data/demo_money.dart';
import '../data/money/demo_goods_delivery.dart';
import '../demo_dataset.dart' show demoCast;

/// The seed's request ids: a second seed of the same session replays them and writes nothing twice.
const _deliveredGoodsRequests = (
  invoice: 'demo-seed-delivery-invoice',
  delivery: 'demo-seed-delivery-1',
);

const _mugs = StandaloneLine(
  description: 'Mugs',
  quantity: '20',
  unitCode: 'piece',
  unitLabel: 'pc',
  unitPrice: '9.50',
  supply: 'goods',
  itemId: 'demo-item-mugs',
);

/// Issues, in [workspaceId]'s [money], the mugs invoice with its goods on deliveries, and delivers twelve of twenty.
Future<void> seedDemoDeliveredGoods(
  DemoMoney money,
  DemoInvoiceGoods goods,
  String workspaceId,
  DateTime day,
) async {
  final deliveries = demoGoodsDeliveryOf(money, () => goods, money.clock);
  final commands = money.standaloneInvoiceCommands..goods = goods;
  final before = commands.goodsOnDelivery;
  commands.goodsOnDelivery = () => true;
  try {
    final saved = await commands.saveDraft(
      workspaceId: workspaceId,
      draft: StandaloneDraft(
        subjectMemberId: demoCast[2].memberId,
        serviceDate: day,
        dueOn: addCalendarDays(day, 30),
        lines: const [_mugs],
      ),
    );
    final sold = await commands.issue(
      workspaceId: workspaceId,
      draftId: saved.draftId,
      revision: saved.revision,
      requestId: _deliveredGoodsRequests.invoice,
    );
    final invoice = money.invoices.firstWhere((i) => i.id == sold.invoiceId);
    await deliveries.deliver(
      workspaceId,
      GoodsDeliverySource.invoice,
      invoice.id,
      lines: {
        goodsLinesOf(invoice.lines).single.lineId: ExactQuantity.parse('12'),
      },
      requestId: _deliveredGoodsRequests.delivery,
    );
  } finally {
    commands.goodsOnDelivery = before;
  }
}
