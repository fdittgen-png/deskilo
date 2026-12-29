// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- what the server names as missing from a standalone draft (stable
// keys, 0820), decoded once: a line's fact (`line_<n>_<fact>`) or a fact of
// the draft itself. A key this app does not know is [StandaloneLineFact.unknown]
// or [StandaloneDraftFact.unknown] and is shown as its own text.

/// A fact one line of the draft lacks or breaks.
enum StandaloneLineFact {
  description('description'),
  quantity('quantity'),
  unit('unit'),
  unitPrice('unit_price'),
  baseQuantity('base_quantity'),
  basis('basis'),
  supply('supply'),
  vatRate('vat_rate'),

  // Work on a building abroad: nobody said yet that the customer owes the VAT there, the customer is no business, or the
  // place is no country.
  placeVat('place_vat'),
  placeVatBuyer('place_vat_buyer'),
  placeCountry('place_country'),

  /// What the line sells: another word than goods or service.
  sells('sells'),
  amount('amount'),
  lineId('line_id'),

  /// #4510 -- a service the business does not offer.
  service('service'),

  // #4996 -- a quotation's or an order's line number: not digits, not 1 to 9999, or held by another line.
  lineNoDigits('line_no_digits'),
  lineNoRange('line_no_range'),
  lineNoTaken('line_no_taken'),

  /// An order line naming another quote line than the one it came from, or a quote line it never came from.
  origin('origin'),

  /// A quotation's or an order's line: where its price comes from is no word the server knows.
  priceSource('price_source'),

  /// A quotation's or an order's line: the day it is wanted by is no day, or before the document's date; the day it
  /// ships is before the order's date.
  requestedOn('requested_on'),
  shipConfirmedOn('ship_confirmed_on'),

  /// A quotation's or an order's line: the address its goods go to is none of the customer's.
  deliveryAddress('delivery_address'),

  // The rental a line bills: not one of this customer's, cancelled since, or on another line too.
  rental('rental'),
  rentalCancelled('rental_cancelled'),
  rentalTwice('rental_twice'),

  // #4433 -- a goods line: what it sells, and what the stock says when it would leave.
  item('item'),
  variant('variant'),
  lot('lot'),
  units('units'),
  goodsOff('goods_off'),
  goodsCrossBorder('goods_cross_border'),

  /// The goods of a customer at home change hands or end abroad, and nobody said that the home VAT is right.
  goodsHomeVat('goods_home_vat'),

  /// The address the goods go to says no country.
  goodsDeliveryCountry('goods_delivery_country'),

  // Goods for a customer abroad: what is missing before they are without VAT, why they are refused, and a delivery charge
  // beside goods whose VAT differs.
  goodsSender('goods_sender'),
  goodsFromPostalCode('goods_from_postal_code'),
  goodsPostalCode('goods_postal_code'),
  goodsBuyerCapacity('goods_buyer_capacity'),
  goodsBuyerVatId('goods_buyer_vat_id'),
  goodsVatIdHome('goods_vat_id_home'),
  goodsVatIdCountry('goods_vat_id_country'),
  goodsVatIdInvalid('goods_vat_id_invalid'),
  goodsVatCheck('goods_vat_check'),
  goodsVatCheckNoAnswer('goods_vat_check_no_answer'),
  goodsDeposit('goods_deposit'),
  goodsTerritory('goods_territory'),
  goodsSenderCustomer('goods_sender_customer'),
  goodsPrivate('goods_private'),
  goodsThirdCountry('goods_third_country'),
  goodsCharge('goods_charge'),
  stockNotEnough('stock_not_enough'),

  /// The goods a cancelled invoice left with the customer are no longer there as the line says.
  goodsOut('goods_out'),
  stockPieces('stock_pieces'),
  stockLot('stock_lot'),
  stockLotExpired('stock_lot_expired'),
  stock('stock'),

  /// A fact a newer server sent and this app does not know (#3730).
  unknown('');

  const StandaloneLineFact(this.wire);

  /// The fact as the key names it.
  final String wire;

  /// The facts of a goods line that a component of its item can be the cause of.
  static const _ofComponent = {stockNotEnough, stockPieces, stockLot, stockLotExpired, stock, variant, unit};

  /// Whether a component of the item the line sells can be what lacks this.
  bool get canNameComponent => _ofComponent.contains(this);

  /// [raw] as this app reads it; a fact it does not know is [unknown].
  static StandaloneLineFact fromWire(String? raw) {
    for (final f in values) {
      if (f != unknown && f.wire == raw) return f;
    }
    return unknown;
  }
}

/// A fact of the draft as a whole: its dates, its lines, its total, its state.
enum StandaloneDraftFact {
  serviceDate('service_date'),
  dueOn('due_on'),
  dueOnBeforeIssue('due_on_before_issue'),
  dueOnTooFar('due_on_too_far'),
  lines('lines'),
  linesTooMany('lines_too_many'),
  totalAmount('total_amount'),
  totalNotPositive('total_not_positive'),
  totalMismatch('total_mismatch'),
  currency('currency'),
  unknownSubject('unknown_subject'),

  /// The document has goods, and the customer's record says no country.
  goodsCustomerCountry('goods_customer_country'),
  stockSalePlace('stock_sale_place'),
  goodsOff('goods_off'),
  draftStale('draft_stale'),
  draftUnknown('draft_unknown'),
  draftClosed('draft_closed'),
  approvalRequired('approval_required'),
  salesTaxUnsupported('sales_tax_unsupported'),

  /// The deposit invoice of the quote is not covered by confirmed money.
  depositUnpaid('deposit_unpaid'),

  /// The deposit is higher than what is left to invoice at one of the rates.
  depositExceeds('deposit_exceeds'),

  /// A key this list does not have: an invoice essential (0365) or one from a
  /// newer server, worded by the invoice's own missing labels.
  unknown('');

  const StandaloneDraftFact(this.wire);

  /// The key the server sends.
  final String wire;

  /// [raw] as this app reads it; a key it does not know is [unknown].
  static StandaloneDraftFact fromWire(String? raw) {
    for (final f in values) {
      if (f != unknown && f.wire == raw) return f;
    }
    return unknown;
  }
}

final _lineKey = RegExp(r'^line_(\d+)_(.+)$');

/// A missing key that names one line: its position as the server counts it,
/// the fact decoded, the fact as sent (kept for a fact this app does not know), and the component of the item the line
/// was refused for, when the key names one.
typedef StandaloneLineMissing = ({String position, StandaloneLineFact fact, String raw, String? component});

/// [key] read as a line's fact, or null when it names the draft.
StandaloneLineMissing? standaloneLineMissing(String key) {
  final m = _lineKey.firstMatch(key);
  if (m == null) return null;
  final raw = m.group(2)!;
  final cut = raw.indexOf(':');
  final named = cut < 0 ? StandaloneLineFact.unknown : StandaloneLineFact.fromWire(raw.substring(0, cut));
  // a price that moved carries colons too (`unit_price:12:13`): only behind a goods fact is what follows a component
  return named.canNameComponent
      ? (position: m.group(1)!, fact: named, raw: raw.substring(0, cut), component: raw.substring(cut + 1))
      : (position: m.group(1)!, fact: StandaloneLineFact.fromWire(raw), raw: raw, component: null);
}

/// #5002 -- what a quote or an order names as missing of its own, beside the facts an invoice draft names.
enum SalesDocumentFact {
  validUntil('valid_until'),
  requestedOn('requested_on'),
  decidedOn('decided_on'),

  /// The order's own ship day, before the order's date.
  shipConfirmedOn('ship_confirmed_on'),

  /// How the goods change hands.
  deliveryMode('delivery_mode'),

  /// The choice of the addresses, or the one the goods go to.
  addresses('addresses'),
  deliveryAddress('delivery_address'),

  /// The delivery term, its code or its place.
  deliveryTerm('delivery_term'),
  deliveryTermCode('delivery_term_code'),
  deliveryTermPlace('delivery_term_place'),

  /// Who sends goods that leave the country, and the country a customer takes them to.
  goodsWay('goods_way'),
  goodsWaySender('goods_way_sender'),
  goodsWayTo('goods_way_to'),

  /// The VAT number chosen for the document, which the customer does not have.
  buyerVatId('buyer_vat_id'),
  unknown('');

  const SalesDocumentFact(this.wire);

  final String wire;

  static SalesDocumentFact fromWire(String key) => values.firstWhere((f) => f.wire == key, orElse: () => unknown);
}

/// A delivery charge a person typed where none may stand: the position of its line, and the level whose word stops the
/// charges, by the server's word for it ([stoppedChargeFeature] while the feature is off).
typedef StoppedCharge = ({String position, String source});

/// The word a refusal names in place of a level when the business has the delivery charges switched off.
const stoppedChargeFeature = 'feature';

/// [key] read as a stopped delivery charge (`line_2_charge:customer`); null for any other key.
StoppedCharge? stoppedCharge(String key) {
  final m = RegExp(r'^line_(\d+)_charge:(.+)$').firstMatch(key);
  return m == null ? null : (position: m.group(1)!, source: m.group(2)!);
}

/// #5002 -- the position of a whole line a refusal names as incomplete (`line_2`); null for any other key.
String? wholeLineMissing(String key) => RegExp(r'^line_(\d+)$').firstMatch(key)?.group(1);
