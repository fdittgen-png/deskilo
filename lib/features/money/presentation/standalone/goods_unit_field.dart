// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4516 -- the unit is always a picker over the business's units: the ones the item converts from first, then the others (picking one asks
// "1 box = [n] pieces" and saves it as the item's conversion), then "New unit…" (the Master data units editor, and back to the draft).
// #4479 -- a goods line of a quote or an invoice is sold in any unit its item converts from (a carton of 12 where the item is counted in
// pieces), at THAT unit's price. The line starts in the item's sale unit and, while its price is empty or still the one filled in for the
// unit before, takes the price of the unit chosen. The server converts the quantity to the item's inventory unit when it issues (0942);
// the units offered and their prices are the stock's (wired by the composition root: the money feature never imports the stock).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/line_unit.dart';
import '../../providers/item_rates_provider.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/pickable_units_provider.dart';
import 'goods_conversion_dialog.dart';
import 'line_unit_text.dart';
import 'standalone_line_form.dart';

/// What a goods line needs to word its unit and its price: the business, the member's number format and how a unit is named.
typedef GoodsLineWords = ({String workspaceId, String locale, String Function(LineUnit unit) labelOf});

/// Makes the line of [form] sell [itemId] in [unit] (null: the item's sale unit): the unit becomes the one chosen, and the price the unit's
/// while the price is empty or still the one set before. [locale] is the member's number format.
Future<void> startGoodsLine(
  ProviderContainer container,
  StandaloneLineForm form,
  String itemId,
  GoodsLineWords words, {
  String? unit,
  required VoidCallback done,
}) async {
  final (:workspaceId, :locale, :labelOf) = words;
  // the line is under the sale rate its item is under (its own, else its group's), unless one was picked
  final rate = (await container.read(itemRatesInForceProvider(workspaceId).future))[itemId]?.sale;
  if (form.itemId != itemId) return;
  if (rate != null && form.rateId == null) form.rateId = rate;
  final units = await container.read(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: itemId, supplierId: null)).future);
  if (form.itemId != itemId) return;
  final chosen = unit ?? units?.saleUnit;
  if (units != null && chosen != null) {
    final u = units.units.where((x) => x.code == chosen).firstOrNull;
    // the label and the UN/ECE code of the unit are the workspace unit's own (its master data)
    if (u != null) form.goodsUnit = (code: u.code, label: labelOf(u), un: u.unEceCode ?? '');
  }
  final code = form.goodsUnit?.code;
  if (code == null) {
    done();
    return;
  }
  final cents = await container.read(itemUnitPriceProvider((workspaceId: workspaceId, itemId: itemId, unit: code)).future);
  if (form.itemId != itemId || form.goodsUnit?.code != code) return;
  final typed = form.price.text.trim();
  if (cents != null && (typed.isEmpty || typed == form.autoPrice)) {
    final text = amountInputText(cents, currency: container.read(invoicingBusinessProvider).currency, locale: locale);
    form.price.text = text;
    form.autoPrice = text;
  }
  done();
}

/// What the picker answers for the entry that opens the units editor.
const _newUnit = '#new-unit';

/// What the picker can offer for the line's item: the units it converts from, the others it could define, and what writes either.
class _Offer {
  const _Offer({required this.converts, required this.all, required this.others, required this.save, required this.open, required this.base});

  final List<LineUnit>? converts;
  final List<LineUnit> all;
  final List<LineUnit> others;
  final ItemConversionSaver? save;
  final Future<void> Function(BuildContext, String)? open;
  final String? base;

  Set<String> get convertCodes => {for (final u in converts ?? const <LineUnit>[]) u.code};

  /// Whether there is anything to pick besides the unit the line already has.
  bool offersChoice(String current) {
    final c = converts;
    return c != null && convertCodes.contains(current) && (c.length >= 2 || others.isNotEmpty || open != null);
  }
}

/// The unit of a goods line: a picker over the business's units, the ones the item converts from first.
class GoodsUnitField extends ConsumerWidget {
  const GoodsUnitField({super.key, required this.index, required this.workspaceId, required this.form, required this.enabled, required this.onChanged, required this.locale});

  final int index;
  final String workspaceId;
  final StandaloneLineForm form;
  final bool enabled;
  final VoidCallback onChanged;
  final String locale;

  /// The unit [code] by the name the business gave it.
  String _name(BuildContext context, List<LineUnit> all, String code) {
    final u = all.where((x) => x.code == code).firstOrNull;
    return lineUnitName(context.l10n, code: code, label: u?.label);
  }

  /// Opens the units editor and, back on the draft, reads the units again.
  Future<void> _addUnit(BuildContext context, WidgetRef ref, Future<void> Function(BuildContext, String) open, String item) async {
    await open(context, workspaceId);
    ref
      ..invalidate(pickableUnitsProvider(workspaceId))
      ..invalidate(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: item, supplierId: null)));
  }

  /// Asks how many of the item's own unit one [unit] holds, saves it as the item's conversion, and gives the line the unit.
  Future<void> _define(BuildContext context, WidgetRef ref, _Offer offer, String item, String unit) async {
    final l = context.l10n;
    final save = offer.save!;
    final container = ProviderScope.containerOf(context);
    final read = await askConversion(context, unit: _name(context, offer.all, unit), base: _name(context, offer.all, offer.base!));
    if (read == null || !context.mounted) return;
    var saved = false;
    final problem = await guardSave(
      domain: 'money',
      message: 'save item conversion failed',
      action: () async => saved = await save(workspaceId: workspaceId, itemId: item, unit: unit, factorNum: read.num, factorDen: read.den),
      problem: (_) => l.standaloneInvoiceLineConversionFailed,
    );
    if (!context.mounted) return;
    if (problem != null || !saved) {
      AppSnack.error(context, problem ?? l.standaloneInvoiceLineConversionFailed);
      return;
    }
    ref.invalidate(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: item, supplierId: null)));
    unawaited(startGoodsLine(container, form, item, _words(l), unit: unit, done: onChanged));
  }

  GoodsLineWords _words(AppLocalizations l) => (workspaceId: workspaceId, locale: locale, labelOf: (LineUnit u) => lineUnitName(l, code: u.code, label: u.label));

  _Offer _offer(WidgetRef ref, String? item) {
    final order = item == null ? null : ref.watch(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: item, supplierId: null))).value;
    final converts = order?.units;
    final all = ref.watch(pickableUnitsProvider(workspaceId));
    final save = ref.watch(itemConversionSaverProvider);
    final base = order?.inventoryUnit;
    final convertCodes = {for (final u in converts ?? const <LineUnit>[]) u.code};
    // a unit the item cannot convert to is offered only where the conversion can be written and its base is known
    final others = save == null || base == null || converts == null
        ? const <LineUnit>[]
        : [
            for (final u in all)
              if (!convertCodes.contains(u.code)) u,
          ];
    return _Offer(converts: converts, all: all, others: others, save: save, open: ref.watch(newUnitOpenerProvider), base: base);
  }

  /// What choosing [v] does: opens the units editor, takes a unit the item converts from, or asks for the missing conversion.
  void _pick(BuildContext context, WidgetRef ref, _Offer offer, String item, String v) {
    if (v == _newUnit) {
      final open = offer.open;
      if (open != null) unawaited(_addUnit(context, ref, open, item));
    } else if (offer.convertCodes.contains(v)) {
      unawaited(startGoodsLine(ProviderScope.containerOf(context), form, item, _words(context.l10n), unit: v, done: onChanged));
    } else if (offer.save != null && offer.base != null) {
      unawaited(_define(context, ref, offer, item, v));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final goods = form.goodsUnit!;
    final item = form.itemId;
    final offer = _offer(ref, item);
    if (!offer.offersChoice(goods.code)) {
      return InputDecorator(
        key: ValueKey('standalone-line-$index-goods-unit'),
        decoration: InputDecoration(labelText: l.standaloneInvoiceLineUnit, enabled: false),
        child: Text(goods.label),
      );
    }
    return AppDropdownField<String>(
      key: ValueKey('standalone-line-$index-goods-unit-pick'),
      label: l.standaloneInvoiceLineUnit,
      value: goods.code,
      items: [
        for (final u in offer.converts!) (u.code, lineUnitName(l, code: u.code, label: u.label)),
        for (final u in offer.others) (u.code, l.standaloneInvoiceLineUnitDefine(lineUnitName(l, code: u.code, label: u.label))),
        if (offer.open != null) (_newUnit, l.standaloneInvoiceLineNewUnit),
      ],
      onChanged: enabled && item != null
          ? (v) {
              if (v != null && v != goods.code) _pick(context, ref, offer, item, v);
            }
          : null,
    );
  }
}
