// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4523 -- the Demo's label read: what the labels of its items print, from its own items (their stock unit and
// codes), its groups (the format in force and the unit an item sells by) and its catalogue (the price). Nothing
// leaves the device.
import '../../../features/stock/domain/item_groups.dart';
import '../../../features/stock/domain/item_labels.dart';
import '../../../features/stock/domain/stock_config_commands.dart';

class DemoStockLabels implements StockLabels {
  DemoStockLabels(this._workspaceId, this._config, this._groups, this._prices);

  final String _workspaceId;
  final StockConfigCommands _config;
  final ItemGroups _groups;

  /// The catalogue's items of the business: their name and price.
  final Future<Map<String, ({String name, int priceCents})>> Function() _prices;

  @override
  Future<List<ItemLabelFacts>> items(String workspaceId, List<String> itemIds) async {
    if (workspaceId != _workspaceId) return const [];
    final catalogue = await _prices();
    final out = <ItemLabelFacts>[];
    for (final id in itemIds) {
      final item = await _config.item(workspaceId, id);
      final listed = catalogue[id];
      if (item == null || listed == null) continue;
      final effective = (await _groups.effective(workspaceId, id)).params;
      final saleUnit = effective[groupParamSaleUnit]?.value as String?;
      out.add(
        ItemLabelFacts(
          itemId: id,
          name: listed.name,
          priceMinor: (effective[groupParamSalePrice]?.value as num?)?.toInt() ?? listed.priceCents,
          inventoryUnit: item.inventoryUnit,
          saleUnit: saleUnit,
          saleFactorNum: saleUnit == null ? null : (effective[groupParamSaleFactorNum]?.value as num?)?.toInt(),
          saleFactorDen: saleUnit == null ? null : (effective[groupParamSaleFactorDen]?.value as num?)?.toInt(),
          format: effective['label_template']?.value as String?,
          codes: [
            for (final c in item.codes.where((c) => c.kind == 'gtin')) ItemLabelCode(kind: c.kind, code: c.code),
            for (final c in item.codes.where((c) => c.kind == 'own' && c.unit == null)) ItemLabelCode(kind: c.kind, code: c.code),
          ],
        ),
      );
    }
    out.sort((a, b) => a.name.compareTo(b.name));
    return out;
  }
}
