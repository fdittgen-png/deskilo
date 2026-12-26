// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the lots and pieces that left on a delivery, the same on its record and on its printed note.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../l10n/app_localizations.dart';
import '../domain/delivered_lots.dart';
import '../domain/delivery_facts.dart';
import 'widgets/purchase_labels.dart' show quantityWithUnit;

/// How the words write a day and an exact quantity: the reader's format on the record, the document's on the note.
typedef DeliveredGoodsFormats = ({
  String Function(DateTime day) date,
  String Function(ExactQuantity quantity) quantity,
});

/// What left on the delivery [deliveryId], a sentence per line id; a line of untracked goods has none.
Map<String, String> deliveredGoodsWords(
  AppLocalizations l10n,
  DeliveredGoodsFormats format,
  DeliveryFacts facts,
  String deliveryId,
) => {
  for (final MapEntry(key: line, value: goods) in facts.delivered.entries)
    if (deliveredLots(goods, deliveryId) case final lots when lots.isNotEmpty)
      line: lots.map((lot) => _lotWords(l10n, format, lot)).join('; '),
};

/// One lot with its day of expiry and what left of it: its pieces by their codes, else the quantity in its unit.
String _lotWords(AppLocalizations l10n, DeliveredGoodsFormats format, DeliveredLot lot) {
  final goods = lot.tags.isEmpty
      ? quantityWithUnit(l10n, lot.quantity, lot.unit, shown: format.quantity(lot.quantity))
      : l10n.goodsDeliveredPieces(lot.tags.length, lot.tags.join(', '));
  final code = lot.lot;
  if (code == null) return goods;
  final name = l10n.goodsDeliverLot(code);
  final expires = lot.expiresOn;
  return l10n.goodsDeliveredOfLot(expires == null ? name : l10n.goodsDeliverLotExpiry(name, format.date(expires)), goods);
}
