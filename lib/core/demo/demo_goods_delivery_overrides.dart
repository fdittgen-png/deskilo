// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- the Demo's invoices and their goods deliveries: an invoice sells from the business's goods ledger (#4433),
// and with goods deliveries on its issue takes nothing out; a delivery does (demo_goods_delivery.dart), and a credit
// note gives back no more than was delivered.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/money/providers/goods_delivery_providers.dart';
import '../../features/money/providers/standalone_invoice_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart'
    show enabledFeaturesSyncProvider;
import 'data/demo_money.dart';
import 'data/money/demo_goods_delivery.dart';

List<Override> demoGoodsDeliveryOverrides(
  DemoMoney Function(Ref ref) money,
  DemoInvoiceGoods Function(Ref ref) goods,
) => [
  standaloneInvoiceCommandsProvider.overrideWith((ref) {
    final (m, g) = (money(ref), goods(ref));
    final deliveries = demoGoodsDeliveryOf(m, () => g, m.clock);
    return m.standaloneInvoiceCommands
      ..goods = g
      ..goodsOnDelivery = (() => ref
          .read(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.goodsDelivery))
      ..deliveredOf = deliveries.deliveredOf;
  }),
  goodsDeliveryPortProvider.overrideWith((ref) {
    final (m, g) = (money(ref), goods(ref));
    return demoGoodsDeliveryOf(m, () => g, m.clock);
  }),
];
