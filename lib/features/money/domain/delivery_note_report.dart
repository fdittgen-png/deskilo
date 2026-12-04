// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 — what a delivery note prints: the customer in the address window, the day the goods left and the document
// they were sold on (an invoice's number or a quote's reference), each line of this delivery with what it took and
// what is left of the line after it and every delivery before it. No price: the note goes with the goods. Pure: the
// words and the formats come in.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;

import 'goods_delivery.dart';

/// How the note writes a day and a quantity, in the reader's locale.
typedef DeliveryNoteFormats = ({
  String Function(DateTime day) date,
  String Function(String decimal) quantity,
});

/// The data of [delivery] for the `delivery_note` kind. [goods] are the document's goods lines, [deliveries] all its
/// deliveries oldest first (this one among them), [source] the document's number or reference.
Map<String, Object?> deliveryNoteReportData(
  GoodsDelivery delivery, {
  required List<GoodsLine> goods,
  required List<GoodsDelivery> deliveries,
  required String source,
  required ({String name, String address}) customer,
  required DeliveryNoteFormats format,
  required String issuedBy,
  String purchaseOrder = '',
  Map<String, Object?> letterhead = const {},
}) {
  // what was left of each line once this delivery and the ones before it were made
  final upTo = [...deliveries.takeWhile((d) => d.id != delivery.id), delivery];
  final left = {
    for (final l in deliverableLines(goods, upTo)) l.lineId: l.left,
  };
  return {
    ...letterhead,
    'delivered': format.date(delivery.deliveredAt),
    'source': source,
    'purchase_order': purchaseOrder,
    'issued_by': issuedBy,
    'client_name': customer.name,
    'client_address': customer.address,
    'lines': [
      for (final g in goods)
        if (delivery.lines[g.lineId] case final ExactQuantity qty)
          {
            'label': g.label,
            'qty': format.quantity(qty.text),
            'left': format.quantity(
              (left[g.lineId] ?? ExactQuantity.zero).text,
            ),
          },
    ],
  };
}
