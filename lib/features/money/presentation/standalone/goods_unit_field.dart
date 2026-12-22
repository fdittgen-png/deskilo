// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4545 -- the unit of a goods line is the one picker of every line (`LineUnitPicker`): the units the item converts from, nothing else.
// #4479 -- a goods line of a quote or an invoice is sold in any unit its item converts from (a carton of 12 where the item is counted in
// pieces), at THAT unit's price. The line starts in the item's sale unit and, while its price is empty or still the one filled in for the
// unit before, takes the price of the unit chosen. The server converts the quantity to the item's inventory unit when it issues (0942);
// the units offered and their prices are the stock's (wired by the composition root: the money feature never imports the stock).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../domain/line_unit.dart';
import '../../providers/item_rates_provider.dart';
import '../../providers/line_unit_offer.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/pickable_units_provider.dart' show itemUnitPriceProvider;
import '../widgets/line_unit_picker.dart';
import 'line_pricing.dart';
import 'line_unit_text.dart';
import 'standalone_line_form.dart';

/// What a goods line needs to word its unit and its price: the business, the member's number format and how a unit is named.
/// With a pricing (a quotation or an order) the price is the configured one for the document; without, the catalogue's.
typedef GoodsLineWords = ({
  String workspaceId,
  String locale,
  String Function(LineUnit unit) labelOf,
  LinePricing? pricing,
});

/// Makes the line of [form] sell [itemId] in [unit] (null: the item's sale unit): the unit becomes the one chosen, and the price the unit's
/// while the price is empty or still the one set before. [locale] is the member's number format. A read that fails is said under the price field
/// and never replaces a typed price.
Future<void> startGoodsLine(
  ProviderContainer container,
  StandaloneLineForm form,
  String itemId,
  GoodsLineWords words, {
  String? unit,
  required VoidCallback done,
}) async {
  final pricing = words.pricing;
  try {
    if (!await _startUnitAndRate(container, form, itemId, words, unit: unit)) return;
    if (pricing == null) await _startCataloguePrice(container, form, itemId, words);
  } on Object catch (e, st) {
    if (form.itemId == itemId) {
      pricing == null ? _cataloguePriceUnread(form, e, st) : pricing.unread(form, e, st);
    }
    done();
    return;
  }
  if (pricing != null) await pricing.ask(form);
  done();
}

/// Puts the catalogue's price of [itemId] in the line's unit into an invoice line's [form], while its price is empty or
/// still the one filled in before.
Future<void> _startCataloguePrice(ProviderContainer container, StandaloneLineForm form, String itemId, GoodsLineWords words) async {
  final (:workspaceId, :locale, labelOf: _, pricing: _) = words;
  form.priceProblem = null;
  final code = form.goodsUnit?.code;
  if (code == null) return;
  final cents = await container.read(itemUnitPriceProvider((workspaceId: workspaceId, itemId: itemId, unit: code)).future);
  if (form.itemId != itemId || form.goodsUnit?.code != code) return;
  final typed = form.price.text.trim();
  if (cents != null && (typed.isEmpty || typed == form.autoPrice)) {
    final text = amountInputText(cents, currency: container.read(invoicingBusinessProvider).currency, locale: locale);
    form.price.text = text;
    form.autoPrice = text;
  }
}

/// Says under an invoice line's price that it could not be read. A price filled in for another unit leaves the field, one
/// typed by hand stays and needs no such word.
void _cataloguePriceUnread(StandaloneLineForm form, Object error, StackTrace stackTrace) {
  TraceLogger.instance.warn('money', 'the price of a goods line could not be read', error: error, stackTrace: stackTrace);
  final shown = form.price.text.trim();
  if (shown.isNotEmpty && shown != form.autoPrice) return;
  form.price.clear();
  form.priceProblem = LinePriceProblem.unread;
}

/// Puts the sale rate of [itemId] and the unit it is sold in ([unit], or null: its own sale unit) into [form]. False when
/// the line sells something else by the time they are read.
Future<bool> _startUnitAndRate(
  ProviderContainer container,
  StandaloneLineForm form,
  String itemId,
  GoodsLineWords words, {
  String? unit,
}) async {
  final workspaceId = words.workspaceId;
  // the line is under the sale rate its item is under (its own, else its group's), unless one was picked
  final rate = (await container.read(itemRatesInForceProvider(workspaceId).future))[itemId]?.sale;
  if (form.itemId != itemId) return false;
  if (rate != null && form.rateId == null) form.rateId = rate;
  final offer = await readLineUnitOffer(container, workspaceId: workspaceId, itemId: itemId, use: LineUnitUse.sell);
  if (form.itemId != itemId) return false;
  final chosen = unit ?? offer.startUnit;
  if (offer.restricted && chosen != null) {
    final u = offer.units.where((x) => x.code == chosen).firstOrNull;
    // the label and the UN/ECE code of the unit are the workspace unit's own (its master data)
    if (u != null) form.goodsUnit = (code: u.code, label: words.labelOf(u), un: u.unEceCode ?? '');
  }
  return true;
}

/// The unit of a goods line: the one picker, over the units its item converts from.
class GoodsUnitField extends ConsumerWidget {
  const GoodsUnitField({super.key, required this.index, required this.workspaceId, required this.form, required this.enabled, required this.onChanged, required this.locale, this.pricing});

  final int index;
  final String workspaceId;
  final StandaloneLineForm form;
  final bool enabled;
  final VoidCallback onChanged;
  final String locale;

  /// The configured prices of a quotation's or an order's lines; null on an invoice.
  final LinePricing? pricing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final item = form.itemId;
    return LineUnitPicker(
      key: ValueKey('standalone-line-$index-goods-unit-pick'),
      workspaceId: workspaceId,
      itemId: item,
      label: l.standaloneInvoiceLineUnit,
      value: form.goodsUnit!.code,
      required: true,
      enabled: enabled && item != null,
      onChanged: (code) {
        if (item == null || code == form.goodsUnit!.code) return;
        final words = (workspaceId: workspaceId, locale: locale, labelOf: (LineUnit u) => lineUnitName(l, code: u.code, label: u.label), pricing: pricing);
        unawaited(startGoodsLine(ProviderScope.containerOf(context), form, item, words, unit: code, done: onChanged));
      },
    );
  }
}
