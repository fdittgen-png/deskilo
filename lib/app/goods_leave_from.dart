// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place the goods of a delivery leave from, as the delivery sheet names it: the money feature reads neither the settings
// nor the places of the workspace itself.
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncValue, AsyncValueExtensions, Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/domain/all_at_once.dart' show PlaceStock;
import '../features/money/providers/goods_delivery_providers.dart'
    show goodsInStockProvider, goodsLeaveFromProvider, goodsPlaceReadingProvider;
import '../features/stock/domain/stock_page.dart' show StockCursor;
import '../features/stock/providers/stock_providers.dart' show stockQueriesProvider;
import '../features/workspace/domain/setting_place.dart';
import '../features/workspace/providers/setting_places_provider.dart';
import '../features/workspace/providers/settings_providers.dart' show currentSettingsProvider;
import '../features/workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;

/// The one place the open business sells from. Null while it is not read, and when the setting names no one place in use: a
/// delivery would be refused then, so none is guessed.
SettingPlace? _salePlace(Ref ref) {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  final settings = ref.watch(currentSettingsProvider).value;
  if (workspaceId == null || settings == null) return null;
  final places = ref.watch(settingPlacesProvider(workspaceId)).value;
  if (places == null) return null;
  return placeOfSetting('${settings.effective[settingKeyInvoiceSalePlace] ?? ''}', places).place;
}

/// Names that place as the delivery names the places to choose from: by its code and its name.
final Override goodsLeaveFromApp = goodsLeaveFromProvider.overrideWith((ref) => _salePlace(ref)?.title);

/// Whether that place is not known because the business, its settings or its places are still being read.
final Override goodsPlaceReadingApp = goodsPlaceReadingProvider.overrideWith((ref) {
  // #4414 kept: a place that cannot be read offers the single steps, and the page says the failure where it reads it
  bool unread(AsyncValue<Object?> read) => read.value == null && read.isLoading && !read.hasError;
  final workspace = ref.watch(currentWorkspaceProvider);
  if (unread(workspace) || unread(ref.watch(currentSettingsProvider))) return true;
  final id = workspace.value?.id;
  return id != null && unread(ref.watch(settingPlacesProvider(id)));
});

/// How many rows of the stock one read asks for: the most the server gives, so that an item takes one read.
const _stockRowsAsked = 200;

/// What the stock says lies of one item at that place, every page of it: the figures its own pages show.
final Override goodsInStockApp = goodsInStockProvider.overrideWith((ref, itemId) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  final place = _salePlace(ref);
  if (workspaceId == null || place == null) return null;
  final stock = ref.watch(stockQueriesProvider);
  final rows = <PlaceStock>[];
  StockCursor? after;
  do {
    final page = await stock.onHandPage(workspaceId, itemId: itemId, locationId: place.id, limit: _stockRowsAsked, after: after);
    rows.addAll([
      for (final r in page.rows) (itemId: r.itemId, variantId: r.variantId, quantity: r.quantity, unit: r.unit),
    ]);
    after = page.complete ? null : page.next;
  } while (after != null);
  return rows;
});
