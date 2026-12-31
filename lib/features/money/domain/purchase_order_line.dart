// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One line of a purchase order as the server holds it.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'order_line_variant.dart';
import 'purchase_line_amounts.dart';
import 'purchase_match.dart';

/// One line: a catalogue item or free text, how many, in what unit, at what
/// unit price (minor units, before VAT unless [priceGross]) and VAT rate.
class PurchaseOrderLine {
  PurchaseOrderLine({
    required this.lineNo,
    required this.description,
    required this.quantity,
    required this.unitPriceCents,
    this.priceGross = false,
    this.saidAmounts,
    this.serviceId,
    this.variantId,
    this.variant = '',
    this.unit = '',
    this.vatRatePercent,
    this.vatRateId,
    this.sellerShipsOn,
    this.severalCodes = false,
    ExactQuantity? receivedQuantity,
    ExactQuantity? rejectedQuantity,
    ExactQuantity? replacedQuantity,
  }) : receivedQuantity = receivedQuantity ?? ExactQuantity.zero,
       rejectedQuantity = rejectedQuantity ?? ExactQuantity.zero,
       replacedQuantity = replacedQuantity ?? ExactQuantity.zero;

  factory PurchaseOrderLine.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase order line');
    return PurchaseOrderLine(
      lineNo: r.integer('line_no'),
      serviceId: r.stringOrNull('service_id'),
      variantId: r.stringOrNull('variant_id'),
      variant: r.stringOr('variant'),
      description: r.stringOr('description'),
      quantity: r.doubleOrNull('quantity') ?? 0,
      unit: r.stringOr('unit'),
      unitPriceCents: r.integer('unit_price_cents'),
      priceGross: r.boolOr('price_gross', fallback: false),
      saidAmounts: switch ((r.intOrNull('net_cents'), r.intOrNull('gross_cents'))) {
        (final net?, final gross?) => (netCents: net, grossCents: gross),
        _ => null,
      },
      vatRatePercent: r.doubleOrNull('vat_rate_percent'),
      vatRateId: r.stringOrNull('vat_rate_id'),
      sellerShipsOn: DateTime.tryParse(r.stringOr('seller_ships_on')),
      severalCodes: r.boolOr('several_codes', fallback: false),
      receivedQuantity: orderQuantityOf(r.raw('received_quantity')),
      rejectedQuantity: orderQuantityOf(r.raw('rejected_quantity')),
      replacedQuantity: orderQuantityOf(r.raw('replaced_quantity')),
    );
  }

  final int lineNo;
  final String? serviceId;

  /// The variant that is ordered; null where the order leaves it open, and then it is asked at the receipt.
  final String? variantId;

  /// What the variant is called ("Colour: Red"); empty without one.
  final String variant;
  final String description;

  /// The words of the line on a page and on paper: its description with the variant.
  String get text => withVariantName(description, variant);
  final double quantity;
  final String unit;
  final int unitPriceCents;

  /// Whether the VAT is in [unitPriceCents]; else it is a price before VAT.
  final bool priceGross;

  /// What the server says the line comes to; null from a server that says only its price, and then the app reckons it.
  final LineAmounts? saidAmounts;

  /// Null when the order does not state it.
  final double? vatRatePercent;

  /// The rate that was picked, when the line names one (#4479); a line stored before holds its percent alone.
  final String? vatRateId;

  /// Whether the line names a VAT rate, also one of 0 percent; a line without VAT names none.
  bool get statesVat => vatRateId != null || vatRatePercent != null;

  /// The day the linked seller says it ships this line; null while it said none.
  final DateTime? sellerShipsOn;

  /// Whether the linked supplier has several codes for the item and none fits alone: the order names none, so the text of
  /// the line has to say which size is meant.
  final bool severalCodes;

  /// What arrived of the line, exactly (#4963).
  final ExactQuantity receivedQuantity;

  /// #4968 -- what was refused at the door: never received, never put away, never charged.
  final ExactQuantity rejectedQuantity;

  /// How much of what was refused is sent again: it is open on the order until it arrives.
  final ExactQuantity replacedQuantity;

  /// What was refused and does not come any more.
  ExactQuantity get refusedForGood => rejectedQuantity - replacedQuantity;

  /// #4963 -- what was ordered, exactly: what a delivery is checked against (purchase_match.dart).
  ExactQuantity get ordered => orderQuantityOf(quantity);

  /// What the whole line comes to, before VAT and with it.
  LineAmounts get amounts => saidAmounts ?? amountsOf(ordered);

  /// What [part] of the line comes to at its price.
  LineAmounts amountsOf(ExactQuantity part) =>
      purchaseLineAmounts(quantity: part, unitPriceCents: unitPriceCents, percent: vatRatePercent, priceGross: priceGross);

  /// The line before VAT.
  int get netCents => amounts.netCents;

  /// Its VAT at the stated rate; 0 when none is stated.
  int get vatCents => amounts.grossCents - amounts.netCents;
}
