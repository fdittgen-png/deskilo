// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4294 -- the line of the low-stock notice: which item, at which site (by its address), what is on
// hand and the reorder point, in the item's unit; "back above its point" once it ended. The quantities
// are exact text from the ledger, shown as the stock screens show them.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/i18n/app_format.dart' show AppFormat;
import '../../../l10n/app_localizations.dart';
import '../../stock/presentation/stock_place_text.dart' show stockQuantityText;
import '../domain/workspace_event.dart';

/// #5002 -- a quantity as the stock screens show it: at most [AppFormat.shownDecimals] decimals, rounded half away
/// from zero (0.999999 l reads 1 l).
String _quantity(AppLocalizations l10n, Object? text, String unit) {
  final parsed = text is String ? ExactQuantity.tryParse(text).value : null;
  if (parsed == null) return '';
  final step = BigInt.from(10).pow(6 - AppFormat.shownDecimals);
  final magnitude = (parsed.micro.abs() + step ~/ BigInt.two) ~/ step * step;
  final shown = ExactQuantity.fromMicro(parsed.micro.isNegative ? -magnitude : magnitude);
  return stockQuantityText(l10n, shown, shown.text, unit);
}

/// The line of a `stock_low` [event]; [names] carries `item:`, `unit:` and `place:` keys.
String stockLowLine(AppLocalizations l10n, WorkspaceEvent event, Map<String, String> names) {
  final item = '${event.payload['item_id'] ?? ''}';
  final site = '${event.payload['site_id'] ?? ''}';
  final unit = names['unit:$item'] ?? '';
  final line = l10n.eventStockLow(
    names['item:$item'] ?? l10n.eventStockLowItemFallback,
    names['place:$site'] ?? l10n.eventStockLowSiteFallback,
    _quantity(l10n, event.payload['on_hand'], unit),
    _quantity(l10n, event.payload['reorder_point'], unit),
  );
  return event.payload.containsKey('ended') ? '$line · ${l10n.eventStockLowEnded}' : line;
}
