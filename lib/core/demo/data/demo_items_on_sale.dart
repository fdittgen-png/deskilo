// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's business has on sale: the switches of its stock settings and the prices of its catalogue, changed by the
// server's rules, all or none.
import '../../../features/stock/domain/items_on_sale.dart';
import '../../../features/stock/domain/stock_config.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_ledger.dart';

/// [ItemsOnSale] in memory.
class DemoItemsOnSale implements ItemsOnSale {
  DemoItemsOnSale(this._ledger, this._config, this._prices);

  final DemoStockLedger _ledger;
  final DemoStockConfigCommands _config;

  /// The price of each item, in minor units.
  final Future<Map<String, int>> Function() _prices;

  /// The requests already answered.
  final Set<String> _done = {};

  @override
  Future<List<SaleItem>> items(String workspaceId) async {
    if (!_ledger.mine(workspaceId)) return const [];
    final prices = await _prices();
    return [
      for (final i in _ledger.itemsRead)
        if (i.active)
          SaleItem(
            id: i.id,
            name: i.name,
            priceCents: prices[i.id] ?? 0,
            sellable: i.sellable,
            hasVariants: i.hasVariants,
            revision: (await _config.item(workspaceId, i.id))?.revision ?? 1,
          ),
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<void> save(String workspaceId, List<SaleChange> changes, String requestId) async {
    if (_done.contains(requestId)) return;
    final stood = {for (final i in await items(workspaceId)) i.id: i};
    for (final c in changes) {
      final item = stood[c.itemId];
      if (item == null) throw const StockConfigRefused('item_id', StockRefusal.itemForeign);
      if (item.revision != c.revision) throw const StockConfigStale();
      if (c.sellable && !item.offered) throw const StockConfigRefused('price_cents', StockRefusal.priceMissing);
    }
    for (final c in changes) {
      final config = await _config.item(workspaceId, c.itemId);
      if (config == null) continue;
      await _config.saveItem(workspaceId, config.withSellable(sellable: c.sellable), '$requestId-${c.itemId}');
    }
    _done.add(requestId);
  }
}
