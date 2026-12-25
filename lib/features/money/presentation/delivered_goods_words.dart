// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the lots and pieces that left on a delivery, the same on its record and on its printed note.
import '../../../l10n/app_localizations.dart';
import '../domain/delivered_lots.dart';
import '../domain/delivery_facts.dart';
import '../domain/delivery_note_report.dart' show DeliveryNoteFormats;
import 'quotes/quote_text.dart' show composerUnitQuantity;
import 'standalone/line_unit_text.dart' show lineUnitName;

/// What left on the delivery [deliveryId], a sentence per line id; a line of untracked goods has none.
Map<String, String> deliveredGoodsWords(
  AppLocalizations l10n,
  DeliveryNoteFormats format,
  DeliveryFacts facts,
  String deliveryId,
) => {
  for (final MapEntry(key: line, value: goods) in facts.delivered.entries)
    if (deliveredLots(goods, deliveryId) case final lots when lots.isNotEmpty)
      line: lots.map((lot) => _lotWords(l10n, format, lot)).join('; '),
};

/// One lot with its day of expiry and what left of it: its pieces by their codes, else the quantity in its unit.
String _lotWords(AppLocalizations l10n, DeliveryNoteFormats format, DeliveredLot lot) {
  final goods = lot.tags.isEmpty
      ? _quantityWords(l10n, format, lot)
      : l10n.goodsDeliveredPieces(lot.tags.length, lot.tags.join(', '));
  final code = lot.lot;
  if (code == null) return goods;
  final name = l10n.goodsDeliverLot(code);
  final expires = lot.expiresOn;
  return l10n.goodsDeliveredOfLot(expires == null ? name : l10n.goodsDeliverLotExpiry(name, format.date(expires)), goods);
}

/// The quantity of [lot] with the word of its unit; the number alone where the unit is not said.
String _quantityWords(AppLocalizations l10n, DeliveryNoteFormats format, DeliveredLot lot) {
  final number = format.quantity(lot.quantity.text);
  if (lot.unit.isEmpty) return number;
  return composerUnitQuantity(l10n, lot.unit, num.parse(lot.quantity.text)) ??
      l10n.purchaseOrderQuantityInUnit(number, lineUnitName(l10n, code: lot.unit));
}
