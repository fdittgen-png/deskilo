// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One line of a commercial document as a person enters it, as a save sends it and as the server answers it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'document_charge.dart';
import 'document_handover.dart';
import 'line_price.dart';
import 'sales_policy.dart';

export 'document_charge.dart';

/// One itemised line as entered. Quantities and prices stay decimal TEXT:
/// the server reads them exactly and refuses what it cannot keep.
class StandaloneLine {
  const StandaloneLine({
    required this.description,
    required this.quantity,
    required this.unitCode,
    required this.unitLabel,
    required this.unitPrice,
    this.lineId,
    this.unEceCode = '',
    this.grossPrice = false,
    this.baseQuantity = '1',
    this.supply = 'general',
    this.vatRateId,
    this.itemId,
    this.pieceTags = const [],
    this.serviceId,
    this.variantId,
    this.lineNo,
    this.requestedOn,
    this.price,
    this.policies = const SalesPolicies(),
    this.deliveryAddress,
    this.reservationChargeId,
    this.charge,
    this.textFacts,
    this.sells,
    this.placeCountry,
    this.placeVatReviewed = false,
  });

  /// The line's own identity, kept across saves; null until the server gave it.
  final String? lineId;
  final String description;
  final String quantity;
  final String unitCode;
  final String unitLabel;
  final String unEceCode;
  final String unitPrice;

  /// Whether [unitPrice] includes the tax.
  final bool grossPrice;
  final String baseQuantity;

  /// `general` or `property`: what the line supplies, for the place of supply; `goods` for a line that sells a
  /// stock item ([itemId], #4433).
  final String supply;

  /// One of the business's own VAT rates; null takes its default (for goods, the item's own rate first).
  final String? vatRateId;

  /// #4433 -- the stock item a goods line sells; null for a service or property line.
  final String? itemId;

  /// #4433 -- the tags of the pieces a goods line sells, for an item tracked piece by piece; empty otherwise.
  final List<String> pieceTags;

  /// #4510 -- the catalogue service the line was picked from; null for an ad-hoc line. The line's price, rate and supply are
  /// what was agreed and stay as saved: the catalogue only fills the line in.
  final String? serviceId;

  /// #4544 -- the variant of [itemId] the line sells; null for an item that has none and for a line that sells no goods.
  final String? variantId;

  /// #4996 -- the line number of a quotation or a sales order line, the digit string as typed or given (`0010`, `007`);
  /// null on an invoice line and on a line not numbered yet (`line_numbering.dart`).
  final String? lineNo;

  /// The day the customer wants this line by, on a quotation or an order line; null: none of its own. The server
  /// replaces it by the document's own day when that is set.
  final DateTime? requestedOn;

  /// Where [unitPrice] comes from, on a quotation or an order line; null on an invoice line and from a server that does
  /// not say.
  final LinePrice? price;

  /// Whether a part of the line may be delivered, on a quotation or an order line; nothing said: the order's word.
  final SalesPolicies policies;

  /// Where the line's goods go, on a quotation or an order line; null: where the document's go.
  final HandoverAddress? deliveryAddress;

  /// The charge of the rental the line bills; null for any other line. The server writes such a line from its charge, and
  /// ignores whatever else is sent for it.
  final String? reservationChargeId;

  /// What makes the line a delivery charge of a quotation or an order; null for any other line.
  final DocumentCharge? charge;

  /// What the line says as facts (its kind, version and values), so that it reads in any language; null when it has none.
  final Map<String, Object?>? textFacts;

  /// Whether the line is work connected with a property, taxed where the property lies.
  bool get onProperty => isOnProperty(supply);

  /// Whether a line or a service that supplies [supply] is work connected with a property.
  static bool isOnProperty(String? supply) => supply == 'property';

  /// The country the building of the line stands in; null for one in the business's own country and for any other line.
  final String? placeCountry;

  /// Whether it was said that the customer owes the VAT in [placeCountry].
  final bool placeVatReviewed;

  /// The same line on a building in [country] (null: at home), where the customer owes the VAT when [owes]. A line that is
  /// no work on a building keeps neither.
  StandaloneLine withPlace(String? country, {required bool owes}) => _copy(
    (c) => c
      ..placeCountry = onProperty ? country : null
      ..placeVatReviewed = onProperty && country != null && owes,
  );

  /// What a person said the line sells, `goods` or `service`; null while nobody said it. It moves no VAT: [supply] does.
  final String? sells;

  /// Whether what the line sells is asked: an item, a catalogue service, a rental and work on a property say it themselves.
  bool get asksWhatItSells => supply == 'general' && !isGoods && serviceId == null && !isRental;

  /// Whether the answer of the line is one there is: goods, a service or none. Any other word is refused.
  bool get sellsIsKnown => !asksWhatItSells || const [null, 'goods', 'service'].contains(sells);

  /// What the line says it sells once it is frozen: a catalogue service and a rental are a service, an item says it by its
  /// supply, and any other line keeps what a person said.
  String? get frozenSells => suppliesGoods ? null : (serviceId != null || isRental ? 'service' : sells);

  /// The same line answered [sells] (null: no answer).
  StandaloneLine withSells(String? sells) => _copy((c) => c.sells = sells);

  /// The line as the delivery charge [charge]; null makes it an ordinary line.
  StandaloneLine withCharge(DocumentCharge? charge) => _copy((c) => c.charge = charge);

  /// Whether the line bills a rental: it is read, never edited.
  bool get isRental => reservationChargeId != null;

  /// Whether the line supplies goods, from the stock or not: its way of changing hands is asked for.
  bool get suppliesGoods => supply == 'goods';

  /// Whether the line sells goods from the stock.
  bool get isGoods => itemId != null;

  /// The same line with only [description], [quantity], [unit] (code, label and UN/ECE code together), [unitPrice],
  /// [grossPrice] or [vatRateId] changed: the base quantity it was read with, the supply kind and the goods it sells are
  /// kept ([withGoods] changes those).
  StandaloneLine copyWith({
    String? description,
    String? quantity,
    ({String code, String label, String un})? unit,
    String? unitPrice,
    bool? grossPrice,
    String? Function()? vatRateId,
  }) => _copy((c) {
    c
      ..description = description ?? c.description
      ..quantity = quantity ?? c.quantity
      ..unit = unit ?? c.unit
      ..unitPrice = unitPrice ?? c.unitPrice
      ..grossPrice = grossPrice ?? c.grossPrice;
    if (vatRateId != null) c.vatRateId = vatRateId();
  });

  /// The same line with what [change] sets in it; every other fact is kept.
  StandaloneLine _copy(void Function(_LineCopy c) change) {
    final copy = _LineCopy(this);
    change(copy);
    return copy.line;
  }

  /// The same line selling [goods] (the item, or none, and the piece tags): the supply kind follows the item, and a line
  /// given back to the free text drops its pieces.
  StandaloneLine withGoods(({String? itemId, List<String> tags}) goods) => _copy(
    (c) => c
      ..supply = goods.itemId != null ? 'goods' : (supply == 'goods' ? 'general' : supply)
      ..itemId = goods.itemId
      ..pieceTags = goods.itemId == null ? const [] : goods.tags
      ..serviceId = goods.itemId == null ? serviceId : null
      ..sells = goods.itemId == null ? sells : null
      ..variantId = goods.itemId == null || goods.itemId != itemId ? null : variantId,
  );

  /// #4544 -- the same line selling [variant] of its item (null: none).
  StandaloneLine withVariant(String? variant) => _copy((c) => c.variantId = itemId == null ? null : variant);

  /// #4817 -- the quantity as a number (the canonical dot-decimal the line keeps); null while it is not one yet.
  num? get quantityValue => num.tryParse(quantity);

  /// #4817 -- the unit price in [currency]'s minor units (the canonical "100" or "100.5" the line keeps); null while it
  /// is not one, or carries more decimals than [currency] allows (#4938: JPY none, BHD three).
  int? unitPriceMinorIn(String currency) => textToMinor(unitPrice, currency);

  /// The line as a save sends it. The day it is wanted by is not in it: only a quotation's and an order's save send it
  /// ([toDatedWire]), an invoice line has none.
  Map<String, Object?> toWire() => {
    if (lineId != null) 'line_id': lineId,
    if (reservationChargeId != null) 'reservation_charge_id': reservationChargeId,
    'description': description,
    'quantity': quantity,
    'unit': {'code': unitCode, 'label': unitLabel, 'un_ece_code': unEceCode},
    'unit_price': unitPrice,
    'basis': grossPrice ? 'gross' : 'net',
    'base_quantity': baseQuantity,
    'supply': supply,
    if (vatRateId != null) 'vat_rate_id': vatRateId,
    if (placeCountry != null) ...{'place_country': placeCountry, 'place_vat_reviewed': placeVatReviewed},
    if (itemId != null) 'item_id': itemId,
    if (itemId != null && variantId != null) 'variant_id': variantId,
    if (serviceId != null) 'service_id': serviceId,
    if (sells != null && asksWhatItSells) 'sells': sells,
    if (pieceTags.isNotEmpty) 'units': [for (final t in pieceTags) {'tag': t}],
    if (lineNo != null) 'line_no': lineNo,
    // without its key the server would read a charge as what it had stored
    if (charge case final c?) DocumentCharge.key: c.toWire(),
  };

  /// The line as a quotation's or an order's save sends it: with the day it is wanted by, said as none when it has
  /// none, so a day cleared in the editor is cleared on the server too (a line that sends no key keeps its stored day),
  /// with its policies and its own delivery address, said as none in the same way, and with where its price comes from, when that is known: the server
  /// keeps a price sent as typed and works any other out again.
  Map<String, Object?> toDatedWire() => {
    ...toWire(),
    'requested_on': switch (requestedOn) {
      final day? => isoDay(day),
      null => null,
    },
    SalesPolicies.key: policies.toWire(),
    DocumentHandover.addressFact: deliveryAddress?.toWire(),
    if (price case final p?) 'price_source': p.source.wire,
  };

  /// The same line picked from the catalogue service [id] (or from none): a service line supplies [supply], `property` or `general`.
  StandaloneLine withService(String? id, {String? supply}) => _copy(
    (c) => c
      ..supply = id == null || isGoods ? c.supply : supply ?? c.supply
      ..serviceId = isGoods ? null : id
      ..sells = isGoods || id != null ? null : c.sells,
  );

  /// The same line wanted by [day] (null: no day of its own).
  StandaloneLine withRequestedOn(DateTime? day) => _copy((c) => c.requestedOn = day);

  /// #4996 -- the same line under the line number [number] (null: none).
  StandaloneLine withLineNo(String? number) => _copy((c) => c.lineNo = number);

  /// The same line under the identity [id] the server gave it.
  StandaloneLine withLineId(String? id) => _copy((c) => c.lineId = id);

  /// The same line with where its price comes from (null: not said).
  StandaloneLine withPrice(LinePrice? price) => _copy((c) => c.price = price);

  /// The same line with [policies] as its own word on being delivered in parts.
  StandaloneLine withPolicies(SalesPolicies policies) => _copy((c) => c.policies = policies);

  /// The same line with its goods going to [address] (null: where the document's go).
  StandaloneLine withDeliveryAddress(HandoverAddress? address) => _copy((c) => c.deliveryAddress = address);

  factory StandaloneLine.fromJson(JsonReader r) {
    final u = r.objectOrNull('unit');
    return StandaloneLine(
      lineId: r.stringOrNull('line_id'),
      reservationChargeId: r.stringOrNull('reservation_charge_id'),
      charge: DocumentCharge.of(r.raw(DocumentCharge.key)),
      textFacts: r.objectOrNull('text')?.json,
      description: r.stringOr('description'),
      quantity: r.stringOr('quantity'),
      unitCode: u?.stringOr('code') ?? '',
      unitLabel: u?.stringOr('label') ?? '',
      unEceCode: u?.stringOr('un_ece_code') ?? '',
      unitPrice: r.stringOr('unit_price'),
      grossPrice: r.stringOr('basis') == 'gross',
      baseQuantity: r.stringOr('base_quantity', '1'),
      supply: r.stringOr('supply', 'general'),
      vatRateId: r.stringOrNull('vat_rate_id'),
      placeCountry: r.stringOrNull('place_country'),
      placeVatReviewed: r.raw('place_vat_reviewed') == true,
      itemId: r.stringOrNull('item_id'),
      variantId: r.stringOrNull('variant_id'),
      serviceId: r.stringOrNull('service_id'),
      sells: r.stringOrNull('sells'),
      lineNo: r.stringOrNull('line_no'),
      requestedOn: switch (r.stringOrNull('requested_on')) {
        final day? => DateTime.tryParse(day),
        null => null,
      },
      policies: SalesPolicies.fromJson(r.raw(SalesPolicies.key)),
      deliveryAddress: HandoverAddress.ofLine(r.raw(DocumentHandover.addressFact)),
      pieceTags: [
        for (final u in r.objects('units', (u) => u.stringOr('tag')))
          if (u.isNotEmpty) u,
      ],
    );
  }
}

/// A line being copied: every fact of the line it starts from, any of which may be set before [line] is read. One place
/// names all the facts, so a fact added to a line is not lost by one of its copies.
class _LineCopy {
  _LineCopy(this._from)
    : lineId = _from.lineId,
      description = _from.description,
      quantity = _from.quantity,
      unit = (code: _from.unitCode, label: _from.unitLabel, un: _from.unEceCode),
      unitPrice = _from.unitPrice,
      grossPrice = _from.grossPrice,
      supply = _from.supply,
      vatRateId = _from.vatRateId,
      placeCountry = _from.placeCountry,
      placeVatReviewed = _from.placeVatReviewed,
      itemId = _from.itemId,
      pieceTags = _from.pieceTags,
      serviceId = _from.serviceId,
      sells = _from.sells,
      charge = _from.charge,
      variantId = _from.variantId,
      lineNo = _from.lineNo,
      requestedOn = _from.requestedOn,
      price = _from.price,
      policies = _from.policies,
      deliveryAddress = _from.deliveryAddress;

  final StandaloneLine _from;
  String? lineId;
  String description;
  String quantity;
  ({String code, String label, String un}) unit;
  String unitPrice;
  bool grossPrice;
  String supply;
  String? vatRateId;
  String? placeCountry;
  bool placeVatReviewed;
  String? itemId;
  List<String> pieceTags;
  String? serviceId;
  String? sells;
  DocumentCharge? charge;
  String? variantId;
  String? lineNo;
  DateTime? requestedOn;
  LinePrice? price;
  SalesPolicies policies;
  HandoverAddress? deliveryAddress;

  /// The line as set.
  StandaloneLine get line => StandaloneLine(
    lineId: lineId,
    description: description,
    quantity: quantity,
    unitCode: unit.code,
    unitLabel: unit.label,
    unEceCode: unit.un,
    unitPrice: unitPrice,
    grossPrice: grossPrice,
    baseQuantity: _from.baseQuantity,
    supply: supply,
    vatRateId: vatRateId,
    placeCountry: placeCountry,
    placeVatReviewed: placeVatReviewed,
    itemId: itemId,
    pieceTags: pieceTags,
    serviceId: serviceId,
    sells: sells,
    variantId: variantId,
    lineNo: lineNo,
    requestedOn: requestedOn,
    price: price,
    policies: policies,
    deliveryAddress: deliveryAddress,
    reservationChargeId: _from.reservationChargeId,
    charge: charge,
    textFacts: _from.textFacts,
  );
}
