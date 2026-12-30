// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form for goods asks an example for: everything typed and chosen that changes what a purchase or a sale does.
import 'package:flutter/foundation.dart';

import 'stock_item_form_draft.dart';
import 'stock_item_uses_draft.dart';

/// Stands for text that is no number, so that the answer names the field and never counts it as nothing.
const _unreadable = '?';

/// The draft of the [form] as `item_example_v1` takes it; null while the price is still missing, because an example at no
/// price would be wrong. Whoever may not change the prices sees the one that is stored.
Map<String, Object?>? itemExampleDraft(StockItemFormDraft form) {
  final uses = form.uses;
  if (uses == null) return null;
  final typed = form.fields.text(StockItemFormField.price).trim();
  if (form.sold && form.setup.mayServices && typed.isEmpty) return null;
  final more = uses.more;
  final size = uses.isOn(StockItemUse.variants) ? uses.variants?.rows.where((r) => r.active).firstOrNull : null;
  final cost = form.pricing?.basis;
  return {
    'item_id': uses.itemId,
    'inventory_unit': form.unit,
    'stockable': more.stockable,
    'sold': form.sold,
    'bought': form.bought,
    'price_cents': !form.sold ? null : form.setup.mayServices ? form.price ?? _unreadable : form.save.storedPrice,
    'sale_unit': form.saleUnit,
    'purchase_unit': form.purchaseUnit,
    'vat_rate_id': form.setup.chargesVat ? form.rate?.id : null,
    'group_id': more.groupId,
    'units': [
      if (uses.isOn(StockItemUse.packs))
        for (final p in uses.settings.units)
          {'unit': p.draft.unit, 'factor_num': p.draft.factorNum, 'factor_den': p.draft.factorDen, 'price_cents': p.priceProblem ? _unreadable : p.priceCents},
    ],
    'components': [
      for (final c in more.components)
        if (c.itemId != null) c.toJson(),
    ],
    if (size != null) 'variant': {'id': size.id, 'price_cents': size.priceProblem != null ? _unreadable : size.priceCents},
    if (cost != null) 'cost': {'minor': cost.minor, 'num': cost.num, 'den': cost.den},
  };
}

/// The text fields of the [form] the example depends on: typing in them does not draw the form again.
List<Listenable> itemExampleFields(StockItemFormDraft form) => [
  form.fields[StockItemFormField.price],
  ?form.pricing?.cost,
  for (final p in form.uses?.settings.units ?? const <Never>[]) ...[p.unit, p.num, p.den, p.price],
  for (final v in form.uses?.variants?.rows ?? const <Never>[]) if (v.active) v.price,
  for (final c in form.uses?.components?.rows ?? const <Never>[]) ...[c.amount, c.waste],
];
