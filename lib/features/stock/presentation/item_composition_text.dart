// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/widgets.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/stock_quantity_text.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/item_composition.dart';
import '../domain/stock_config.dart';
import 'stock_config_text.dart';
import 'stock_place_text.dart';

/// A component's name, with its variant where it has one.
String compositionPartName(CompositionPart part) => [part.itemName, ?part.variantLabel].join(' · ');

/// How much of a component goes in, with its unit, and what is lost on top.
String compositionPartAmount(BuildContext context, CompositionPart part) {
  final quantity = stockQuantityShown(context, part.quantity, part.unit);
  return part.wastePercent == ExactQuantity.zero
      ? quantity
      : context.l10n.itemCompositionWasteOnTop(quantity, appFormatOf(context).ratePercent(part.wastePercent.micro / BigInt.from(10).pow(exactQuantityScale)));
}

/// Why a composition was refused, with the stock or the number of levels the server told.
String compositionRefusalText(AppLocalizations l10n, AppFormat format, StockConfigRefused refused) => switch (refused) {
  StockConfigRefused(reason: StockRefusal.compositionHasStock, :final quantity?, :final unit?) =>
    l10n.stockReasonCompositionHeld(stockQuantityText(l10n, quantity, format.shownQuantity(quantity), unit, word: stockUnitWord(l10n, unit))),
  StockConfigRefused(reason: StockRefusal.compositionDepth, :final levels?) =>
    l10n.stockReasonCompositionLevels(format.shownQuantity(ExactQuantity.parse('$levels'))),
  _ => compositionReasonText(l10n, refused.reason),
};

/// The sentence of [reason] at a component.
String compositionReasonText(AppLocalizations l10n, StockRefusal reason) => switch (reason) {
  StockRefusal.required => l10n.stockReasonCompositionChoose,
  StockRefusal.variantRequired => l10n.stockReasonCompositionVariant,
  _ => stockRefusalText(l10n, reason),
};
