// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4681 -- the Demo's promotions, with no end so the Demo shows them whatever its day: the gift basket at the counter and
// on its price tag (39.00, on promotion at 34.00), and the coffee picked on a quote or an invoice line (demo_money.dart).
import 'demo_stock_registry.dart';

/// The gift basket's promotional price, in cents.
const _basketPromotionCents = 3400;

/// The price the Demo's till charges for [itemId] today: its promotion, else the registry's price or [unstocked]'s.
int? demoTillPrice(String itemId, Map<String, int> unstocked) =>
    (itemId == 'demo-item-basket' ? _basketPromotionCents : null) ??
    DemoStockRegistry.catalogue[itemId]?.$2 ??
    unstocked[itemId];
