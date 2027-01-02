// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- one itemised line of the composer: the fields a person types
// and chooses. Quantities and prices stay text; the server reads them exactly.
// #4433 -- a line may sell an item kept in stock: it is then counted in the
// item's own unit and, for an item tracked piece by piece, names its pieces.

import 'package:flutter/material.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/document_handover.dart' show HandoverAddress;
import '../../domain/invoice_goods.dart';
import '../../domain/invoice_services.dart';
import '../../domain/line_unit.dart';
import '../../domain/sales_policy.dart';
import '../../domain/standalone_invoice.dart';
import '../../providers/line_unit_offer.dart' show freeLineUnits, offeredLineUnit;
import 'line_asks.dart';
import 'line_pricing.dart';
import 'line_unit_text.dart';

/// What a new line starts from: a piece of general supply at base quantity one. The one default both the form's fields
/// and the line it saves begin with.
const _newLine = StandaloneLine(description: '', quantity: '', unitCode: lineUnitPiece, unitLabel: '', unEceCode: 'C62', unitPrice: '');

/// The state of one line: its controllers and choices, and its stable identity
/// once the server has given one.
class StandaloneLineForm {
  StandaloneLineForm({StandaloneLine? from, String locale = 'en'})
    : _from = from,
      rental = from != null && from.isRental ? from : null,
      lineId = from?.lineId,
      unit = (from ?? _newLine).unitCode,
      gross = (from ?? _newLine).grossPrice,
      rateId = from?.vatRateId,
      itemId = from?.itemId,
      variantId = from?.variantId,
      serviceId = from?.serviceId,
      serviceSupply = from?.serviceId == null ? null : from?.supply,
      sellsAnswer = from?.sells,
      placeCountry = from?.placeCountry,
      placeVatReviewed = from?.placeVatReviewed ?? false,
      goodsUnit = from != null && from.isGoods ? (code: from.unitCode, label: from.unitLabel, un: from.unEceCode) : null,
      description = TextEditingController(text: from?.description),
      quantityField = TextEditingController(text: decimalFieldText(from?.quantity ?? '', locale)),
      price = TextEditingController(text: from?.unitPrice.replaceAll('.', decimalSeparatorOf(locale))),
      tags = TextEditingController(text: from?.pieceTags.join(', ')),
      lineNo = TextEditingController(text: from?.lineNo),
      requestedOn = from?.requestedOn,
      policies = from?.policies ?? const SalesPolicies(),
      deliveryAddress = from?.deliveryAddress,
      priced = from?.price,
      pricedFor = from == null ? null : (from.itemId ?? from.serviceId, from.variantId, from.unitCode);

  /// The line this form was opened with: what it does not edit (the supply kind, the base quantity) is kept as it was.
  final StandaloneLine? _from;

  /// The line of a rental, which is shown as the server wrote it and has no field; null for a line a person writes.
  StandaloneLine? rental;

  /// #4442 -- the business's own units the line may also be sold in (kilometres, a drum of cable): set by the editor that shows them.
  List<LineUnit> offered = const [];

  /// The units the line may be sold in while it sells nothing of the stock.
  List<LineUnit> get units => freeLineUnits(business: offered, stored: storedUnit);

  /// The unit the opened line was saved with, under the label it was stored with: it stays offered although the composer no
  /// longer lists it, and is saved unchanged.
  LineUnit? get storedUnit {
    final from = _from;
    return from == null || from.unitCode.isEmpty ? null : LineUnit(code: from.unitCode, label: from.unitLabel, unEceCode: from.unEceCode);
  }

  String? lineId;

  /// What the server named as missing from this line, and the way to its fields.
  final asking = LineAsking();

  /// Whether the person opened or closed what the line has beyond its row; null while they did neither. It goes with the
  /// line when the lines move.
  final more = ValueNotifier<bool?>(null);

  /// Where the line's own day stands on the page: the field keeps what is typed in it when it moves between the row and
  /// the opened part.
  final dayPlace = GlobalKey();

  /// The quantity the unit price is for, as the line was opened with, without decimals that say nothing; one on a new
  /// line.
  String get baseQuantity => withoutEmptyDecimals((_from ?? _newLine).baseQuantity);
  String unit;
  bool gross;
  String? rateId;

  /// The rate the item or the service picked brought to the line; while the line still has it, another pick replaces it.
  String? pickedRateId;

  /// #4510 -- the catalogue service the line was picked from, and what it then supplies; null for an ad-hoc line.
  String? serviceId;
  String? serviceSupply;

  /// The service picked on this line before: while the description still holds its name, picking another replaces it.
  String? pickedName;

  /// The unit the picked service is sold in and the business does not offer, so that the line counts pieces; null when
  /// there is nothing to say about it.
  String? unitNotOffered;

  /// Whether the person chose the unit, rather than the service or the new line.
  bool _unitChosen = false;

  /// The person chose the unit [code]: it is theirs from now on.
  void chooseUnit(String code) {
    unit = code;
    unitNotOffered = null;
    _unitChosen = true;
  }

  /// Fills the line in from [service] (or frees it, for none): its name when the description is empty or still the previous
  /// service's, its price as the gross price in [locale], the unit that price is for, its VAT rate and what it supplies.
  /// Every field stays editable and is what the line saves: the catalogue is read to fill the line in, never to compute it.
  /// With [keepTyped] (a service made from this line) a price and a unit the person gave the line stay.
  void pick(InvoiceService? service, {required String priceText, bool keepTyped = false}) {
    final onBuilding = StandaloneLine.isOnProperty(service?.supply ?? (_from ?? _newLine).supply);
    if (onBuilding != onProperty) askPlaceAnew();
    final typed = description.text.trim();
    final priceOfTheirs = keepTyped && price.text.trim().isNotEmpty && price.text.trim() != autoPrice;
    unitNotOffered = null;
    // the catalogue's price stands in the field until the customer's own is read
    priced = LinePrice.none;
    priceRequest++;
    serviceId = service?.id;
    if (service != null) sellsAnswer = null;
    serviceSupply = service?.supply;
    if (service == null) {
      pickedName = null;
      return;
    }
    if (typed.isEmpty || typed == pickedName) description.text = service.name;
    pickedName = service.name;
    if (!keepTyped || !_unitChosen) _takeUnit(service.soldIn);
    if (priceOfTheirs) {
      priced = LinePrice.manual;
    } else {
      price.text = priceText;
      autoPrice = priceText;
      gross = true;
    }
    rateId = pickedRateId = service.vatRateId;
  }

  /// Counts the line in the unit [code] its service is sold in, or in pieces, with a word about it, where the business
  /// does not offer that unit.
  void _takeUnit(String code) {
    final offers = offeredLineUnit(units, code);
    unit = offers?.code ?? lineUnitPiece;
    unitNotOffered = offers == null ? code : null;
    _unitChosen = false;
  }

  /// Gives the line the [rate] its item is sold under (null: none of its own), unless the person chose one.
  void takeItemRate(String? rate) {
    if (rateId != null && rateId != pickedRateId) return;
    rateId = pickedRateId = rate;
  }

  /// #4433 -- the stock item the line sells, and the unit it is then counted in (the item's own); null for a service.
  String? itemId;

  /// #4544 -- the variant of [itemId] the line sells; reset when the item changes.
  String? variantId;
  ({String code, String label, String un})? goodsUnit;
  final TextEditingController description;
  final TextEditingController quantityField;
  final TextEditingController price;

  /// #4479 -- the price this form filled in for the unit of the goods it sells: while the field still holds it, a new unit replaces it.
  String? autoPrice;

  /// The tags of the pieces sold, for an item tracked piece by piece.
  final TextEditingController tags;

  /// #4996 -- the line number of a quotation or an order line, as typed or given; empty on an invoice line.
  final TextEditingController lineNo;

  /// The day a quotation's or an order's line is wanted by, as read or set; null: none of its own.
  DateTime? requestedOn;

  /// What a quotation's or an order's line says of being delivered in parts, as read or set.
  SalesPolicies policies;

  /// Where the line's goods go; null: where the document's go.
  HandoverAddress? deliveryAddress;

  /// Where the price in the field comes from, on a quotation's or an order's line; null when the server did not say.
  LinePrice? priced;

  /// Why the configured price is not in the field; null when nothing is wrong.
  LinePriceProblem? priceProblem;

  /// The number of the last question for the configured price: only the answer to that one counts.
  int priceRequest = 0;

  /// What the configured price in the field is for: the item or service, the variant and the unit.
  Object? pricedFor;

  /// The price the customer accepted for this line, which stays while the line sells the same; null when there is none.
  AcceptedLinePrice? accepted;

  /// What the person said a free line sells, `goods` or `service`; null while the question has no answer.
  String? sellsAnswer;

  /// Whether what the line sells is asked: an item, a catalogue service, a rental and work on a property say it themselves.
  bool get asksWhatItSells => rental == null && !sells && !(_from ?? _newLine).onProperty;

  /// The country the building of the line stands in, null for one at home, and whether the customer owes the VAT there.
  String? placeCountry;
  bool placeVatReviewed;

  /// Takes back that the customer owes the VAT abroad, which was said for another customer or kind of service. A line that
  /// was closed opens where it asks this, so that the person sees it.
  void askPlaceAnew() {
    if (!placeVatReviewed) return;
    placeVatReviewed = false;
    if (more.value == false) more.value = null;
  }

  /// Whether the line is work on a building or land, as its service says it, else as it was opened.
  bool get onProperty =>
      rental == null &&
      itemId == null &&
      (serviceId == null ? (_from ?? _newLine).onProperty : StandaloneLine.isOnProperty(serviceSupply ?? _from?.supply));

  /// Whether the line sells something of the catalogue, which may have a configured price.
  bool get sells => itemId != null || serviceId != null;

  /// Whether nobody wrote anything in the line: the empty one a document starts with.
  bool get isUntouched =>
      rental == null && !sells && [description, quantityField, price].every((field) => field.text.trim().isEmpty);

  /// The price in the field as decimal text, typed in [locale]; what was typed when it is no number.
  String priceText(String locale) => decimalTextFromInput(price.text, locale: locale) ?? price.text.trim();

  /// The person typed the price, or whether it includes the tax: it is theirs from now on, whatever is configured.
  void priceTyped() {
    priceRequest++;
    priceProblem = null;
    priced = sells ? LinePrice.manual : LinePrice.none;
  }

  /// Makes the line sell [item] (or nothing from the stock): its unit becomes the item's, and an empty description
  /// takes the item's name. The unit is first the item's code alone; its label and UN/ECE code are the workspace unit's, set once the
  /// units of the business are read (`startGoodsLine`), never a table of this file.
  void sell(InvoiceGoodsItem? item) {
    if (item != null) askPlaceAnew();
    if (item?.id != itemId) {
      variantId = null;
      // the rate of what the line sold before is not the new item's
      takeItemRate(null);
    }
    // a price typed before the item was chosen is kept, as a typed one
    final typed = price.text.trim().isNotEmpty && price.text.trim() != autoPrice && !(priced?.source.configured ?? false);
    priceRequest++;
    priced = item == null ? LinePrice.none : (typed ? LinePrice.manual : priced ?? LinePrice.none);
    itemId = item?.id;
    if (item != null) serviceId = unitNotOffered = sellsAnswer = null;
    goodsUnit = item == null ? null : (code: item.unit, label: item.unit, un: '');
    if (item != null && description.text.trim().isEmpty) description.text = item.name;
    if (item == null) tags.clear();
  }

  void dispose() {
    // an answer still to come finds no field to write to
    priceRequest++;
    description.dispose();
    quantityField.dispose();
    price.dispose();
    tags.dispose();
    lineNo.dispose();
    more.dispose();
    asking.dispose();
  }

  /// The line as the fields say it; the line of a rental as it was read, under the identity it has now.
  StandaloneLine toLine(BuildContext context) {
    if (rental case final read?) return read.withLineId(lineId);
    final locale = appFormatOf(context).locale;
    final from = _from;
    final chosen = units.where((u) => u.code == unit).firstOrNull ?? LineUnit(code: unit);
    // The unit the line was opened with, if it is still the chosen one, is saved as it was stored (its label in the
    // language it was written in, its UN/ECE code): only a unit the person changes is read from the table.
    final keep = from != null && from.unitCode == unit;
    final base = from ?? _newLine;
    return base.copyWith(
      description: description.text.trim(),
      quantity: decimalTextFromInput(quantityField.text, locale: locale, grouping: false) ?? quantityField.text.trim(),
      unit: goodsUnit ??
          (
            code: unit,
            label: keep ? from.unitLabel : freeLineUnitName(context.l10n, chosen),
            un: keep ? from.unEceCode : (chosen.unEceCode ?? ''),
          ),
      unitPrice: priceText(locale),
      grossPrice: gross,
      vatRateId: () => rateId,
    ).withPrice(priced).withSells(sellsAnswer).withRequestedOn(requestedOn).withPolicies(policies).withDeliveryAddress(deliveryAddress).withGoods((itemId: itemId, tags: itemId == null ? const <String>[] : pieceTagsOf(tags.text))).withVariant(variantId).withService(serviceId, supply: serviceSupply).withPlace(placeCountry, owes: placeVatReviewed).withLineId(lineId).withLineNo(lineNo.text.trim().isEmpty ? null : lineNo.text.trim());
  }
}

/// Gives the forms the identities the server gave the lines it kept. The server answers the lines in the order they were
/// sent (the save functions return them by ordinality), so an answer that has as many lines as there are forms is attached
/// by position; any other answer is not guessed at, and the forms keep what they had. Returns whether it attached.
bool attachLineIds(List<StandaloneLineForm> forms, List<StandaloneLine> answered) {
  if (answered.length != forms.length) return false;
  for (final (i, line) in answered.indexed) {
    forms[i].lineId = line.lineId;
    // the server wrote the line of a rental anew: what it says now is what is shown
    if (forms[i].rental != null && line.isRental) forms[i].rental = line;
  }
  return true;
}
