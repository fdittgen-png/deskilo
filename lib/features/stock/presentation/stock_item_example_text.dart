// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of an example: its lines, what leaves the stock of other items, and the hints, with the names of the units and
// the money of the business.
import 'package:flutter/widgets.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/item_example.dart';
import 'stock_item_form_draft.dart';
import 'stock_item_uses_draft.dart' show StockItemUse;

/// One sentence of the example; a [hint] stands quieter than what happens.
typedef ItemExampleSaid = ({String text, bool hint});

/// What [example] says of the item in the [form], in order.
List<ItemExampleSaid> itemExampleWords(BuildContext context, StockItemFormDraft form, ItemExample example) {
  final l10n = context.l10n;
  if (example.unreadable.isNotEmpty) {
    final fields = {for (final f in example.unreadable) _fieldName(l10n, form, f)}.join(', ');
    return [(text: l10n.stockItemExampleUnreadable(fields), hint: false)];
  }
  final words = _Words(l10n, form);
  final size = form.uses?.isOn(StockItemUse.variants) ?? false;
  return [
    for (final line in example.lines) ...words.line(line),
    if (example.parts.isNotEmpty) ...[
      (text: l10n.stockItemExampleParts, hint: false),
      for (final p in example.parts) (text: l10n.labelWithValue(p.name, words.count(p.quantity, p.unit)), hint: false),
    ],
    if (size && example.lines.isNotEmpty) (text: l10n.stockItemExampleOneSize, hint: true),
    for (final hint in example.hints)
      if (words.hint(hint) case final text?) (text: text, hint: true),
  ];
}

/// The sentences about one form.
class _Words {
  _Words(this.l10n, this.form);

  final AppLocalizations l10n;
  final StockItemFormDraft form;

  /// What a person calls the unit [code].
  String unit(String code) => form.unitChoices(l10n, code).firstWhere((u) => u.$1 == code).$2;

  /// The exact number [quantity] with its unit.
  String count(String quantity, String code) => form.format.quantityText(quantity, unit: unit(code));

  /// An amount in the currency of the business.
  String shownAmount(int minor) => form.format.moneyIn(form.setup.currency).formatMinor(minor);

  /// What [line] does, and under it what is earned.
  List<ItemExampleSaid> line(ItemExampleLine line) {
    final stock = line.stock == null ? null : count(line.stock!, form.unit);
    if (line.arrives) {
      final what = line.holds == null ? unit(line.unit) : l10n.stockItemExamplePack(unit(line.unit), form.format.quantityText(line.holds!));
      return [(text: l10n.stockItemExampleArrives(int.parse(line.quantity), what, stock ?? ''), hint: false)];
    }
    final what = unit(line.unit), amount = shownAmount(line.amountMinor ?? 0);
    // the till sells single pieces only: a pack is sold there on no receipt, so its line names the invoice
    final invoice = form.setup.tillOn && line.unit != form.unit;
    return [
      (
        text: switch ((stock, invoice)) {
          (final left?, true) => l10n.stockItemExampleSoldInvoice(what, left, amount),
          (final left?, false) => l10n.stockItemExampleSold(what, left, amount),
          (null, true) => l10n.stockItemExampleSoldInvoiceMoney(what, amount),
          (null, false) => l10n.stockItemExampleSoldMoney(what, amount),
        },
        hint: false,
      ),
      if (line.earnedMinor case final earned?)
        (text: form.setup.chargesVat ? l10n.stockItemExampleEarned(shownAmount(earned)) : l10n.stockItemExampleEarnedNoVat(shownAmount(earned)), hint: true),
    ];
  }

  /// What [hint] means; null for one this version does not know.
  String? hint(ItemExampleHint hint) => switch (hint.kind) {
    ItemExampleHintKind.packDearer => l10n.stockItemExamplePackDearer(unit(hint.unit), shownAmount(hint.amountMinor), shownAmount(hint.otherMinor)),
    ItemExampleHintKind.underCost => l10n.stockItemExampleUnderCost(unit(hint.unit), shownAmount(hint.amountMinor), shownAmount(hint.otherMinor)),
    ItemExampleHintKind.remainder => l10n.stockItemExampleRemainder(unit(hint.unit), '${hint.num}/${hint.den}', unit(form.unit)),
    ItemExampleHintKind.promotion => l10n.stockItemExamplePromotion,
    ItemExampleHintKind.unknown => null,
  };
}

/// The [field] of a draft as the form calls it.
String _fieldName(AppLocalizations l10n, StockItemFormDraft form, ItemExampleField field) => switch (field) {
  ItemExampleField.price => form.setup.chargesVat ? l10n.stockItemFormPriceVat : l10n.servicesPrice,
  ItemExampleField.size => l10n.stockItemExampleFieldSize,
  ItemExampleField.cost => l10n.stockItemExampleFieldCost,
  ItemExampleField.vatRate => l10n.vatServiceRate,
  ItemExampleField.group => l10n.taxRefGroup,
  ItemExampleField.inventoryUnit => l10n.stockItemNewUnit,
  ItemExampleField.saleUnit => l10n.stockEditSaleUnit,
  ItemExampleField.purchaseUnit => l10n.stockEditPurchaseUnit,
  ItemExampleField.part => l10n.stockItemExampleFieldPart,
  ItemExampleField.pack => l10n.stockItemExampleFieldPack,
  ItemExampleField.unknown => l10n.stockItemExampleFieldOther,
};
