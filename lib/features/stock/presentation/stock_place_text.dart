// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4293 -- a place as a person reads it wherever it appears (the stock, the movements, a transfer's
// route, the places a goods move offers): its ADDRESS (`MAG1-SALES-A03-B02-S4`, the codes of its
// parents with the business's separator), never the bare code of its last level, which repeats
// from bay to bay. A place the lists do not know falls back to the code the answer carries.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/standalone_invoice.dart' show lineUnitPiece;
import '../../money/presentation/standalone/line_unit_text.dart' show lineUnitName;

import '../domain/stock_config.dart';
import '../domain/stock_page.dart';
import '../domain/stock_vocabularies.dart';
import '../providers/stock_providers.dart';

/// A place's own title: its address, then its name when it has one. The system's places (a
/// supplier, a customer, the in-transit place) are their code.
String stockPlaceTitle(StockPlaceConfig p, String separator) {
  final base = p.isAddressable ? stockAddress(p, separator) : p.code;
  return p.name.isEmpty ? base : '$base · ${p.name}';
}

/// #4812 -- a place as the stock's lists show it: the server's places (a supplier, a customer, a loss, the opening stock)
/// and the road by the app's word in the reader's language, never their code; a place of the business by its title.
@visibleForTesting
String stockPlaceShown(AppLocalizations l10n, StockPlaceConfig p, String separator) => switch (p.placePart) {
  StockPlacePart.supplier => l10n.purchasesSupplier,
  StockPlacePart.customer => l10n.invoicingColCustomer,
  StockPlacePart.loss => l10n.stockPlaceLoss,
  StockPlacePart.opening => l10n.stockMoveReasonOpening,
  StockPlacePart.inTransit => l10n.stockPlaceInTransit,
  StockPlacePart.unknown => stockPlaceTitle(p, separator),
};

/// #4812 -- [stockPlaceShown] of each place of [workspaceId] by its id; empty while the places load or when they could not
/// be read (the screens then show the code they were given).
Map<String, String> stockPlaceWords(WidgetRef ref, AppLocalizations l10n, String workspaceId) {
  final places = ref.watch(stockPlaceConfigsProvider(workspaceId)).value; // empty-ok: a fallback to the code
  final separator = ref.watch(stockAddressSeparatorProvider);
  return {if (places != null) for (final p in places) p.id: stockPlaceShown(l10n, p, separator)};
}

/// #5225 -- [stockPlaceShown] by the place's code, for an answer that names a place by its code alone (a transfer's from
/// and to); empty while the places load.
Map<String, String> stockPlaceWordsByCode(WidgetRef ref, AppLocalizations l10n, String workspaceId) {
  final places = ref.watch(stockPlaceConfigsProvider(workspaceId)).value; // empty-ok: a fallback to the code
  final separator = ref.watch(stockAddressSeparatorProvider);
  return {if (places != null) for (final p in places) p.code: stockPlaceShown(l10n, p, separator)};
}

/// #5061 -- where a movement went, as the lists show it: goods the business used itself say so, not the loss place the
/// ledger books them to, so a take-out for use never reads as a loss; any other movement names its place.
String stockMovementTo(AppLocalizations l10n, StockMovementRow m, Map<String, String> words) =>
    StockMoveReason.of(m.reason) == StockMoveReason.consumption ? l10n.stockTakeOutUsed : words[m.toLocationId] ?? m.toLocationCode;

/// #4812 -- a stock unit in the reader's language: a piece by the app's word, a symbol as it is.
String stockUnitWord(AppLocalizations l10n, String code) => lineUnitName(l10n, code: code);

/// #5225 -- a quantity with its unit as a sentence says it: pieces in the reader's plural ("0 pieces", "1 piece", "6
/// pieces"), any other unit by its word after the number ("2.5 kg"), the number alone where the unit could not be read.
/// [shown] is the quantity already formatted for the reader.
String stockQuantityText(AppLocalizations l10n, ExactQuantity quantity, String shown, String unit) {
  if (unit.isEmpty) return shown;
  if (unit != lineUnitPiece) return l10n.stockQuantityWithUnit(shown, stockUnitWord(l10n, unit));
  // none is a case of its own: French says "0 pièce", the other languages the plural
  final count = quantity.isZero ? 0 : (quantity == ExactQuantity.parse('1') ? 1 : 2);
  return l10n.stockQuantityPieces(count, shown);
}

/// [quantity] in [unit] as every page of the stock shows it: the number in the reader's format, then [stockQuantityText].
String stockQuantityShown(BuildContext context, ExactQuantity quantity, String unit) =>
    stockQuantityText(context.l10n, quantity, appFormatOf(context).shownQuantity(quantity), unit);

/// The address of each place of [workspaceId] by its id, with the business's separator; empty while
/// the places load or when they could not be read (the screens then show the code they were given).
final stockAddressesProvider = Provider.autoDispose.family<Map<String, String>, String>((ref, workspaceId) {
  final places = ref.watch(stockPlaceConfigsProvider(workspaceId)).value; // empty-ok: a fallback to the code
  final separator = ref.watch(stockAddressSeparatorProvider);
  return {
    if (places != null)
      for (final p in places)
        p.id: p.isAddressable ? stockAddress(p, separator) : p.code,
  };
});
