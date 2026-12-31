// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — what the purchase order's document prints: the supplier in the
// address window, the order's number, its dates, its lines and totals, in
// the order's currency. Pure: the words and the formats come in.
library;

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../../../core/jurisdiction/installed_postal_layouts.dart';
import 'purchase_order.dart';

/// How the document writes an amount (minor units of the order's
/// currency), a day and a quantity, in the reader's locale.
typedef PurchaseOrderFormats = ({
  String Function(int minor) money,
  String Function(DateTime day) date,
  String Function(double quantity) quantity,
  OrderPriceWords priced,
});

/// When an order is issued and by whom (the space's name), and whether that business charges VAT.
typedef PurchaseOrderIssue = ({DateTime on, String by, bool chargesVat});

/// Writes the [amount] of a price with the words that say whether the VAT is in it ([gross]) or comes on top.
typedef OrderPriceWords = String Function(String amount, {required bool gross});

/// The data of [order] to [supplier] for the `purchase_order` kind, under
/// [letterhead] (the space's name, address and legal mentions). Where the business charges no VAT, an order that names no
/// rate has no amount before VAT, since its prices are what is paid. Where a price has the VAT in it, each says which one it is.
Map<String, Object?> purchaseOrderReportData(
  PurchaseOrder order, {
  required Supplier? supplier,
  required PurchaseOrderFormats format,
  required PurchaseOrderIssue issued,
  Map<String, Object?> letterhead = const {},
  String contactName = '',
}) => {
  ...letterhead,
  'number': order.reference,
  'issued': format.date(order.sentAt ?? issued.on),
  'issued_by': issued.by,
  'expected_on': switch (order.expectedOn) {
    final d? => format.date(d),
    null => '',
  },
  'client_name': supplier?.name ?? order.supplierName,
  'client_address': [
    // #4518 -- the preferred purchasing contact, named first, where the supplier has one.
    contactName,
    if (supplier != null) ...[
      supplier.street,
      // #3649 -- in the order of the supplier's country.
      ...postalLayoutOf(supplier.countryCode).render(
        postalCode: supplier.postalCode,
        city: supplier.city,
        region: supplier.subdivision,
        capitals: false,
      ),
      supplier.countryCode,
    ],
  ].where((p) => p.trim().isNotEmpty).join('\n'),
  'lines': [
    for (final l in order.lines)
      {
        'label': l.unit.isEmpty
            ? l.text
            : '${l.text} (${l.unit})',
        'qty': format.quantity(l.quantity),
        'unit_price': switch (format.money(l.unitPriceCents)) {
          final amount when order.lines.any((l) => l.priceGross) => format.priced(amount, gross: l.priceGross),
          final amount => amount,
        },
        'amount': format.money(l.netCents),
      },
  ],
  'net_total': issued.chargesVat || order.statesVat ? format.money(order.netCents) : '',
  'vat_total': format.money(order.vatCents),
  'has_vat': order.vatCents != 0,
  'total': format.money(order.totalCents),
  'note': order.note,
};
