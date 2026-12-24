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

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../domain/line_unit.dart';
import '../../providers/item_rates_provider.dart';
import '../../providers/line_unit_offer.dart';
import '../widgets/line_unit_picker.dart';
import 'line_asks.dart';
import 'line_pricing.dart';
import 'line_unit_text.dart';
import 'standalone_line_form.dart';

/// What a goods line needs to word its unit and its price: the business, the member's number format and how a unit is named.
/// The [pricing] of the document brings the price; without one the line gets its unit and its rate only.
typedef GoodsLineWords = ({
  String workspaceId,
  String locale,
  String Function(LineUnit unit) labelOf,
  LinePricing? pricing,
});

/// Makes the line of [form] sell [itemId] in [unit] (null: the item's sale unit): the unit becomes the one chosen, the
/// rate the item's, and the price the configured one, unless either was set by hand. A read that fails is said under the
/// price field.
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
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the unit or the price of a goods line could not be read', error: e, stackTrace: st);
    if (form.itemId == itemId) {
      pricing == null ? form.priceProblem = LinePriceProblem.unread : pricing.unread(form);
    }
    done();
    return;
  }
  await pricing?.ask(form);
  done();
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
  form.takeItemRate(rate);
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

  /// The configured prices of the document's lines; null: none are asked for.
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
      errorText: form.ask(l, StandaloneLineFact.unit),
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
