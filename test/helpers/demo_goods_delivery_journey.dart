// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 C2 -- goods on deliveries of their own in the reference business, through the app's providers on a Demo scope
// of its own: the seeded mugs invoice (twenty, twelve delivered) took nothing out at its issue and twelve on its
// delivery; the rest is delivered once, the same request answers the same delivery, and more than is left is refused.
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/features/money/domain/goods_delivery_refusal.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'demo_outbox_journeys.dart' show withDemoSession;
import 'real_async.dart';

const _mugs = 'demo-item-mugs';

Future<bool> goodsDeliveryJourney() => withDemoSession((
  fixture,
  outbox,
  c,
) async {
  c.listen(currentWorkspaceProvider, (_, _) {});
  await c.read(currentWorkspaceProvider.future);
  final port = c.read(goodsDeliveryPortProvider);
  final ledger =
      (c.read(
            standaloneInvoiceCommandsProvider,
          ) as DemoStandaloneInvoiceCommands).goods!
          as DemoStockLedger;
  final invoices = c.read(invoiceQueriesProvider);
  // the seeded invoice: twenty mugs, one delivery
  await untilReal(
    () async => (await invoices.fetchInvoices('ws-1'))
        .any((i) => goodsLinesOf(i.lines).any((g) => g.quantity.text == '20')),
    what: 'the delivered goods invoice',
  );
  final invoice = (await invoices.fetchInvoices('ws-1')).firstWhere(
    (i) => goodsLinesOf(i.lines).any((g) => g.quantity.text == '20'),
  );
  final goods = goodsLinesOf(invoice.lines);
  // the seed issues the invoice, then records its delivery: wait for both, never read between them
  await untilReal(
    () async => (await port.deliveries('ws-1', GoodsDeliverySource.invoice, invoice.id)).isNotEmpty,
    what: 'the seeded delivery',
  );
  final made = await port.deliveries(
    'ws-1',
    GoodsDeliverySource.invoice,
    invoice.id,
  );
  final before = deliverableLines(goods, made).single;
  // what the store gave for this invoice: only its delivery, twelve
  final out = ledger.movements
      .where((m) => m.itemId == _mugs && m.causes['invoice'] == invoice.id)
      .fold(
        ExactQuantity.zero,
        (a, m) => a + (m.quantity.isNegative ? -m.quantity : m.quantity),
      );
  final stock = ledger.balance(_mugs, 'demo-place-main');
  final over = await port
      .deliver(
        'ws-1',
        GoodsDeliverySource.invoice,
        invoice.id,
        lines: {goods.single.lineId: ExactQuantity.parse('9')},
        requestId: 'scenario-delivery-over',
      )
      .then<String?>(
        (_) => null,
        onError: (Object e) => e is PostgrestException ? e.code : null,
      );
  final rest = await port.deliver(
    'ws-1',
    GoodsDeliverySource.invoice,
    invoice.id,
    lines: {goods.single.lineId: ExactQuantity.parse('8')},
    requestId: 'scenario-delivery-rest',
  );
  final again = await port.deliver(
    'ws-1',
    GoodsDeliverySource.invoice,
    invoice.id,
    lines: {goods.single.lineId: ExactQuantity.parse('8')},
    requestId: 'scenario-delivery-rest',
  );
  final after = deliverableLines(
    goods,
    await port.deliveries('ws-1', GoodsDeliverySource.invoice, invoice.id),
  ).single;
  return made.length == 1 &&
      before.delivered.text == '12' &&
      before.left.text == '8' &&
      out.text == '12' &&
      over == GoodsDeliveryRefusal.moreThanLeft.code &&
      !rest.replayed &&
      again.replayed &&
      again.deliveryId == rest.deliveryId &&
      after.done &&
      ledger.balance(_mugs, 'demo-place-main').text ==
          (stock - ExactQuantity.parse('8')).text;
});
