// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4681 -- the Demo's promotions, with no end so the Demo shows them whatever its day: the gift basket at the counter and
// on its price tag, and the coffee picked on a quote or an invoice line.
import '../../../features/money/domain/item_promotion.dart';
import 'demo_stock_registry.dart';

/// The gift basket's promotional price, in cents (its regular price is 39.00).
const demoBasketPromotion = ItemPromotion(priceCents: 3400);

/// The coffee's promotional price, in cents (its regular price is 1.50).
const demoCoffeePromotion = ItemPromotion(priceCents: 120);

/// The price the Demo's till charges for [itemId] today: its promotion, else the registry's price or [unstocked]'s.
int? demoTillPrice(String itemId, Map<String, int> unstocked) =>
    (itemId == 'demo-item-basket' ? demoBasketPromotion.priceCents : null) ??
    DemoStockRegistry.catalogue[itemId]?.$2 ??
    unstocked[itemId];
