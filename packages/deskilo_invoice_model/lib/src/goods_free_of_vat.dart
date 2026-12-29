// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods sent to another country without VAT, as the invoice froze them: the way they took, the day of delivery and the day the
// sale is stated on. The server decides and writes these facts (goods_free_mark); nothing here decides anything again.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:xml/xml.dart';

import 'commercial_line_snapshot.dart';
import 'invoice.dart';

/// The category of goods sold to a business in another member state (EN 16931: intra-community supply).
const uncl5305UnionGoods = 'K';

/// The exemption code of [uncl5305UnionGoods].
const vatexUnionGoods = 'VATEX-EU-IC';

/// What a line without VAT says about the way of its goods.
class GoodsFreeOfVat {
  /// The facts as the line holds them; a day it does not say is null.
  const GoodsFreeOfVat({required this.to, required this.deliveredOn, required this.day});

  /// The country the goods went to, '' when the line says none.
  final String to;

  /// The day they were delivered.
  final DateTime? deliveredOn;

  /// The day the return and the list of sales state the sale on; only for goods inside the Union.
  final DateTime? day;
}

/// The goods without VAT of a line.
extension InvoiceLineGoodsFreeOfVat on InvoiceLine {
  /// What the line froze about its goods sent abroad; null for every other line.
  GoodsFreeOfVat? get goodsFreeOfVat {
    final facts = switch (commercial) {
      final CommercialLineV1 v1 => v1.taxFacts,
      final CommercialLineUnsupported u => u.raw['tax_facts'],
      null => null,
    };
    final mark = facts is Map ? facts['free_of_vat'] : null;
    if (mark is! Map) return null;
    DateTime? day(String key) => switch (DateTime.tryParse('${mark[key] ?? ''}')) {
      final d? => DateTime(d.year, d.month, d.day),
      null => null,
    };
    return GoodsFreeOfVat(to: '${mark['to'] ?? ''}'.trim(), deliveredOn: day('delivered_on'), day: day('day'));
  }

  /// Whether the line sells goods to a business in another member state, or is a delivery charge that is part of their price.
  bool get sellsInsideUnion => vatCategory == uncl5305UnionGoods;
}

/// The goods without VAT of an invoice.
extension InvoiceGoodsFreeOfVat on Invoice {
  /// Whether the invoice sells goods to a business in another member state.
  bool get sellsGoodsInsideUnion => vatTotals.any((t) => t.category == uncl5305UnionGoods);

  /// Where the goods sold inside the Union went and on which day the last of them arrived, for the structured document; null when the
  /// invoice sells none, a line does not say both or they went to several countries (BR-IC-11, BR-IC-12).
  ({String country, DateTime on})? get unionDelivery {
    String? country;
    DateTime? last;
    for (final line in lines.where((l) => l.sellsInsideUnion)) {
      final GoodsFreeOfVat(:to, :deliveredOn) = line.goodsFreeOfVat ?? const GoodsFreeOfVat(to: '', deliveredOn: null, day: null);
      // a document states one country of delivery
      if (to.isEmpty || deliveredOn == null || (country ?? to) != to) return null;
      country = to;
      if (last == null || deliveredOn.isAfter(last)) last = deliveredOn;
    }
    return country == null || last == null ? null : (country: country, on: last);
  }
}

/// Writes the delivery of the goods [invoice] sells inside the Union (BT-72, BT-80) as UBL has it; nothing for any other invoice.
void ublDelivery(XmlBuilder builder, Invoice invoice) {
  final delivery = invoice.unionDelivery;
  if (delivery == null) return;
  builder.element('cac:Delivery', nest: () {
    builder.element('cbc:ActualDeliveryDate', nest: isoDay(delivery.on));
    builder.element('cac:DeliveryLocation', nest: () {
      builder.element('cac:Address', nest: () {
        builder.element('cac:Country', nest: () => builder.element('cbc:IdentificationCode', nest: delivery.country));
      });
    });
  });
}

/// Writes the delivery of [invoice] as CII has it. The element is mandatory even when empty: services have no delivery event.
void ciiDelivery(XmlBuilder builder, Invoice invoice) {
  final delivery = invoice.unionDelivery;
  builder.element('ram:ApplicableHeaderTradeDelivery', nest: () {
    if (delivery == null) return;
    builder.element('ram:ShipToTradeParty', nest: () {
      builder.element('ram:PostalTradeAddress', nest: () => builder.element('ram:CountryID', nest: delivery.country));
    });
    builder.element('ram:ActualDeliverySupplyChainEvent', nest: () {
      builder.element('ram:OccurrenceDateTime', nest: () {
        builder.element('udt:DateTimeString', nest: () => builder
          ..attribute('format', '102')
          ..text(isoDay(delivery.on).replaceAll('-', '')));
      });
    });
  });
}
