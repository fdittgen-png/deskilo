// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods of an order that left on a delivery and were then invoiced come back by a credit note on that invoice: they are
// said back on the delivery they left on, and whoever shares the order is told.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/money/demo_goods_delivery.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/credit_note_check.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

const _cable = StandaloneLine(
  description: 'Installation cable',
  quantity: '5',
  unitCode: 'm',
  unitLabel: 'm',
  unEceCode: 'MTR',
  unitPrice: '9',
  supply: 'goods',
  itemId: 'demo-item-cable',
);

void main() {
  testWidgets('a credit note on the invoice of a delivered order says the goods back on their delivery', (tester) async {
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    journey.root
        .read(pendingDemoLinkProvider.notifier)
        .hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final orders = container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
    final port = container.read(goodsDeliveryPortProvider) as DemoGoodsDelivery;
    final commands = container.read(standaloneInvoiceCommandsProvider);
    orders.seedConfirmed(
      demoFirstSpaceId,
      subjectId: 'demo-customer-weiss',
      lines: const [_cable],
      orderedOn: journey.fixture.seededAt,
    );
    final id = orders.owing(demoFirstSpaceId).last.id;
    final line = orders.linesInForce(demoFirstSpaceId, id).single.lineId!;
    await port.deliver(
      demoFirstSpaceId,
      GoodsDeliverySource.order,
      id,
      lines: {line: ExactQuantity.parse('5')},
      requestId: 'gone',
    );
    ExactQuantity? back() => port.shippedOf({id}).single.back[line];
    expect(back(), ExactQuantity.zero);

    final money = journey.fixture.space(DemoSpaceKey.home).money;
    final prepared = await orders.prepareInvoice(demoFirstSpaceId, id, serviceDate: money.clock(), dueOn: money.clock());
    final issued = await orders.invoice(demoFirstSpaceId, id, draftRevision: prepared.draftRevision, requestId: 'invoice');
    final told = <String>[];
    orders.onShipped = (workspaceId) async => told.add(workspaceId);
    final sold = money.invoices.singleWhere((i) => i.id == issued.invoiceId);
    await commands.issueCreditNote(
      workspaceId: demoFirstSpaceId,
      invoiceId: sold.id,
      requestId: 'credit',
      lines: [(lineId: creditableLines(sold, money.invoices).single.lineId, quantity: '2')],
      reason: 'two metres too many',
      goods: const CreditNoteGoods(CreditGoodsTo.place, placeId: 'demo-place-main'),
    );
    expect(back(), ExactQuantity.parse('2'));
    expect(told, [demoFirstSpaceId]);
  });
}
