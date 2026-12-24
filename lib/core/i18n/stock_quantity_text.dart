// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a quantity of goods reads with its unit. It stands in the core because the pages of the stock and the low-stock
// notice both say one, and neither feature may lean on the other for it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../l10n/app_localizations.dart';

/// The code of the unit "piece", the one unit with a plural of the reader's own.
const _piece = 'piece';

/// A quantity with its unit as a sentence says it: pieces in the reader's plural ("0 pieces", "1 piece", "6 pieces"), any
/// other unit after the number ("2.5 kg"), the number alone where the unit could not be read. [shown] is the quantity
/// already formatted for the reader, [word] how the unit reads where that is not its code.
String stockQuantityText(AppLocalizations l10n, ExactQuantity quantity, String shown, String unit, {String? word}) {
  if (unit.isEmpty) return shown;
  if (unit != _piece) return l10n.stockQuantityWithUnit(shown, word ?? unit);
  // none is a case of its own: French says "0 pièce", the other languages the plural
  final count = quantity.isZero ? 0 : (quantity == ExactQuantity.parse('1') ? 1 : 2);
  return l10n.stockQuantityPieces(count, shown);
}
