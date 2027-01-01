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

/// Who the note is from and to, and what it delivers: the document's number or reference ([source]), the customer, the
/// issuer, the customer's order reference and the letterhead (the space's name and address).
typedef DeliveryNoteHeading = ({
  String source,
  ({String name, String address}) customer,
  String issuedBy,
  String purchaseOrder,
  Map<String, Object?> letterhead,
});

/// What the note says of the way of the goods, worded: the address they went to, who carries them and the code to follow
/// them by; each empty when it is not known.
typedef DeliveryNoteCarriage = ({String shipTo, String carrier, String trackingCode});

/// The goods lines of the document, and what the customer calls their articles, by line id; no entry where it has no code.
typedef DeliveryNoteLines = ({List<GoodsLine> lines, Map<String, String> customerCodes});

/// The goods of a note: the [document]'s lines, the lots and pieces that left on the delivery, in words, and how much was
/// [credited] before it left, both by line id.
typedef DeliveryNoteGoods = ({DeliveryNoteLines document, Map<String, String> tracked, Map<String, ExactQuantity> credited});

/// The data of [delivery] for the `delivery_note` kind. [goods] are the document's goods, [deliveries] all its
/// deliveries oldest first (this one among them), [carriage] the words on their way.
Map<String, Object?> deliveryNoteReportData(
  GoodsDelivery delivery, {
  required DeliveryNoteGoods goods,
  required List<GoodsDelivery> deliveries,
  required DeliveryNoteHeading heading,
  required DeliveryNoteFormats format,
  DeliveryNoteCarriage carriage = (shipTo: '', carrier: '', trackingCode: ''),
}) {
  // what was left of each line once this delivery and the ones before it were made
  final upTo = [...deliveries.takeWhile((d) => d.id != delivery.id), delivery];
  final left = {
    for (final l in deliverableLines(goods.document.lines, upTo, goods.credited)) l.lineId: l.left,
  };
  return {
    ...heading.letterhead,
    'delivered': format.date(delivery.day),
    'source': heading.source,
    'purchase_order': heading.purchaseOrder,
    'issued_by': heading.issuedBy,
    'client_name': heading.customer.name,
    'client_address': heading.customer.address,
    'ship_to': carriage.shipTo,
    'carrier': carriage.carrier,
    'tracking_code': carriage.trackingCode,
    'lines': [
      for (final g in goods.document.lines)
        if (delivery.lines[g.lineId] case final ExactQuantity qty)
          {
            'label': g.label,
            'qty': format.quantity(qty.text),
            'left': format.quantity(
              (left[g.lineId] ?? ExactQuantity.zero).text,
            ),
            // only a line whose article the customer has a code for carries it
            'your_article': ?goods.document.customerCodes[g.lineId],
            // only a line of tracked goods carries it: any other prints as it always did
            'tracked': ?goods.tracked[g.lineId],
          },
    ],
  };
}
