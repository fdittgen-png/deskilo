// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures a proposal of the Reorder page comes from, in words: on hand, on order, promised to customers.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/widgets.dart';

import '../../../core/l10n/context_l10n.dart';
import '../domain/stock_reorder.dart';
import 'stock_place_text.dart';

/// The lines that say what is [onHand] in [unit] and what [outlook] adds to it: the three figures, then, only where
/// there is any, what stands in draft orders and how many order lines could not be counted.
List<String> stockFiguresLines(
  BuildContext context, {
  required ExactQuantity onHand,
  required String unit,
  required StockOutlook outlook,
}) {
  final l10n = context.l10n;
  // the three figures are in the item's inventory unit, and each says so: an order is written in the unit it is bought in
  final held = stockQuantityShown(context, onHand, unit);
  final onOrder = stockQuantityShown(context, outlook.onOrder, unit);
  final promised = stockQuantityShown(context, outlook.promised, unit);
  return [
    if (outlook.allPlaces)
      l10n.stockReorderFiguresAllPlaces(held, onOrder, promised)
    else
      l10n.stockReorderFigures(held, onOrder, promised),
    if (!outlook.inDrafts.isZero)
      l10n.stockReorderInDrafts(stockQuantityShown(context, outlook.inDrafts, unit)),
    if (outlook.unread > 0) l10n.stockReorderUnread(outlook.unread),
  ];
}
