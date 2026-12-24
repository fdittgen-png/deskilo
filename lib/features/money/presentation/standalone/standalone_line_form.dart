// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- one itemised line of the composer: the fields a person types
// and chooses. Quantities and prices stay text; the server reads them exactly.
// #4433 -- a line may sell an item kept in stock: it is then counted in the
// item's own unit and, for an item tracked piece by piece, names its pieces.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../domain/document_handover.dart' show HandoverAddress;
import '../../domain/invoice_goods.dart';
import '../../domain/invoice_services.dart';
import '../../domain/line_unit.dart';
import '../../domain/sales_policy.dart';
import '../../domain/standalone_invoice.dart';
import '../../providers/line_unit_offer.dart' show freeLineUnits, offeredLineUnit;
import '../widgets/line_unit_picker.dart';
import 'goods_unit_field.dart';
import 'line_asks.dart';
import 'line_facts.dart';
import 'line_pricing.dart';
import 'line_rate_field.dart';
import 'line_service_field.dart';
import 'line_unit_text.dart';
import 'line_variant_field.dart';

/// What a new line starts from: a piece of general supply at base quantity one. The one default both the form's fields
/// and the line it saves begin with.
const _newLine = StandaloneLine(description: '', quantity: '', unitCode: lineUnitPiece, unitLabel: '', unEceCode: 'C62', unitPrice: '');

/// The state of one line: its controllers and choices, and its stable identity
/// once the server has given one.
class StandaloneLineForm {
  StandaloneLineForm({StandaloneLine? from})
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
      goodsUnit = from != null && from.isGoods ? (code: from.unitCode, label: from.unitLabel, un: from.unEceCode) : null,
      description = TextEditingController(text: from?.description),
      quantityField = TextEditingController(text: withoutEmptyDecimals(from?.quantity ?? '')),
      price = TextEditingController(text: from?.unitPrice),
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
    final typed = description.text.trim();
    final priceOfTheirs = keepTyped && price.text.trim().isNotEmpty && price.text.trim() != autoPrice;
    unitNotOffered = null;
    // the catalogue's price stands in the field until the customer's own is read
    priced = LinePrice.none;
    priceRequest++;
    serviceId = service?.id;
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
    if (item != null) serviceId = unitNotOffered = null;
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
    ).withPrice(priced).withRequestedOn(requestedOn).withPolicies(policies).withDeliveryAddress(deliveryAddress).withGoods((itemId: itemId, tags: itemId == null ? const <String>[] : pieceTagsOf(tags.text))).withVariant(variantId).withService(serviceId, supply: serviceSupply).withLineId(lineId).withLineNo(lineNo.text.trim().isEmpty ? null : lineNo.text.trim());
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

/// The editor of one line.
class StandaloneLineEditor extends StatelessWidget {
  const StandaloneLineEditor({
    super.key,
    required this.index,
    required this.form,
    required this.rates,
    required this.onChanged,
    required this.onRemove,
    this.enabled = true,
    this.goods = const [],
    this.services = const [],
    this.pieces = false,
    this.units = const [],
    this.workspaceId = '',
    this.pricing,
    this.priceFacts = const [],
    this.noVat,
    this.onNewService,
  });

  final int index;
  final StandaloneLineForm form;
  final List<VatRate> rates;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  final bool enabled;

  /// #4433 -- the items kept in stock a line may sell; none offers no choice.
  final List<InvoiceGoodsItem> goods;

  /// #4510 -- the services of the catalogue a line may be picked from; none offers no choice.
  final List<InvoiceService> services;

  /// Whether a line may name the pieces it sells (a standalone invoice; a quote names none).
  final bool pieces;

  /// #4442 -- the business's own units a free line may also be sold in; none while the feature is off.
  final List<LineUnit> units;

  /// The business the line is sold by (the units and prices of an item are its stock's).
  final String workspaceId;

  /// The configured prices of the document's lines; null: none are asked for.
  final LinePricing? pricing;

  /// Where the price comes from, said under it; none where the document says it above the line.
  final List<LineFact> priceFacts;

  /// Why the business charges no VAT, said in place of the rate; null when it charges it.
  final String? noVat;

  /// Makes a new service for the line; null for a person who may not, or while the catalogue is off.
  final NewLineService? onNewService;

  /// What the line is counted in: the item's own unit on a goods line, else the units to pick from.
  Widget _unitField(BuildContext context) {
    final l = context.l10n;
    return switch (form.goodsUnit) {
      _? => GoodsUnitField(key: ValueKey('standalone-line-$index-goods-unit-field'), index: index, workspaceId: workspaceId, form: form, enabled: enabled, onChanged: onChanged, locale: appFormatOf(context).locale, pricing: pricing),
      null => LineUnitPicker(
        key: ValueKey('standalone-line-$index-unit'),
        workspaceId: workspaceId,
        label: l.standaloneInvoiceLineUnit,
        value: form.unit, errorText: form.ask(l, StandaloneLineFact.unit),
        required: true,
        enabled: enabled,
        builtIn: form.units,
        wordOf: (u) => freeLineUnitName(l, u),
        helper: switch (form.unitNotOffered) {
          final unit? => l.lineServiceUnitNotOffered(lineUnitName(l, code: unit)),
          null => null,
        },
        onChanged: (code) {
          if (code.isNotEmpty) form.chooseUnit(code);
          onChanged();
        },
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final sold = goods.where((g) => g.id == form.itemId).firstOrNull;
    form.offered = units;
    return Card(
      key: ValueKey('standalone-line-$index'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text('${l.standaloneInvoiceLines} · ${index + 1}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary))),
            if (onRemove != null)
              IconButton(
                  key: ValueKey('standalone-line-$index-remove'),
                  tooltip: l.standaloneInvoiceRemoveLine,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: enabled ? onRemove : null,
              ),
            ]),
            const FormGap.small(),
            AppTextField(
              key: ValueKey('standalone-line-$index-description'),
              controller: form.description,
              focusNode: form.asking.nodes[StandaloneLineFact.description],
              error: form.ask(l, StandaloneLineFact.description),
              label: l.standaloneInvoiceLineDescription,
              enabled: enabled,
              onChanged: (_) => onChanged(),
            ),
            if (goods.isNotEmpty || form.itemId != null) ...[
              const FormGap(),
              AppDropdownField<String?>(
                key: ValueKey('standalone-line-$index-goods'),
                value: form.itemId,
                label: l.standaloneInvoiceLineGoods,
                error: form.ask(l, StandaloneLineFact.item),
                items: [
                  (null, l.standaloneInvoiceLineNoGoods),
                  if (form.itemId != null && sold == null) (form.itemId, form.description.text),
                  for (final g in goods) (g.id, g.name),
                ],
                onChanged: enabled
                    ? (v) {
                        form.sell(goods.where((g) => g.id == v).firstOrNull);
                        onChanged();
                        if (v != null) unawaited(startGoodsLine(ProviderScope.containerOf(context), form, v, (workspaceId: workspaceId, locale: appFormatOf(context).locale, labelOf: (u) => lineUnitName(l, code: u.code, label: u.label), pricing: pricing), done: onChanged));
                      }
                    : null,
              ),
            ],
            LineVariantField(key: ValueKey('standalone-line-$index-variant-field'), index: index, workspaceId: workspaceId, form: form, enabled: enabled, onChanged: onChanged, pricing: pricing),
            if ((services.isNotEmpty || form.serviceId != null || onNewService != null) && form.itemId == null) ...[
              const FormGap(),
              LineServiceField(key: ValueKey('standalone-line-$index-service-field'), index: index, form: form, services: services, enabled: enabled, onChanged: onChanged, pricing: pricing, onNew: onNewService),
            ],
            const FormGap(),
            // one tree for every width: on a phone the price and its unit stay side by side under the quantity
            FieldPair(
              secondFlex: 2,
              first: AppTextField(
                key: ValueKey('standalone-line-$index-quantity'),
                controller: form.quantityField,
                focusNode: form.asking.nodes[StandaloneLineFact.quantity],
                error: form.ask(l, StandaloneLineFact.quantity),
                label: l.standaloneInvoiceLineQuantity,
                enabled: enabled,
                onChanged: (_) => onChanged(),
              ),
              second: FieldPair(
                labels: (l.standaloneInvoiceLinePrice, l.standaloneInvoiceLineUnit),
                first: AppTextField(
                  key: ValueKey('standalone-line-$index-price'),
                  controller: form.price,
                  focusNode: form.asking.nodes[StandaloneLineFact.unitPrice],
                  error: form.ask(l, StandaloneLineFact.unitPrice),
                  label: l.standaloneInvoiceLinePrice,
                  enabled: enabled,
                  onChanged: (_) {
                    form.priceTyped();
                    onChanged();
                  },
                ),
                second: _unitField(context),
              ),
            ),
            LineFactsArea(facts: priceFacts),
            LinePriceNote(index: index, line: form, pricing: pricing, enabled: enabled),
            if (pieces && (sold?.byPiece ?? form.tags.text.isNotEmpty)) ...[
              const FormGap(),
              AppTextField(
                key: ValueKey('standalone-line-$index-pieces'),
                controller: form.tags,
                label: l.standaloneInvoiceLinePieces,
                helper: l.standaloneInvoiceLinePiecesHint,
                enabled: enabled,
                onChanged: (_) => onChanged(),
              ),
            ],
            const FormGap(),
            SwitchListTile(
              key: ValueKey('standalone-line-$index-gross'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.standaloneInvoiceLineGross),
              value: form.gross,
              onChanged: enabled
                  ? (v) {
                      form
                        ..gross = v
                        ..priceTyped();
                      onChanged();
                    }
                  : null,
            ),
            LineRateField(
              key: ValueKey('standalone-line-$index-rate-field'),
              index: index,
              form: form,
              rates: rates,
              noVat: noVat,
              enabled: enabled,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}
