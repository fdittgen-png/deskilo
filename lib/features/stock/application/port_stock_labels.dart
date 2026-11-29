// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4523 -- the label read composed from the other ports, for an installation that answers from memory (the Demo):
// the item's stock unit and codes from its stock settings, the format in force and the unit it sells by from its
// group's settings, its name and price from the catalogue. The server answers the same in one read
// (`stock_label_items_v1`); this one never leaves the device.
import '../../../core/text/collation.dart';
import '../domain/item_groups.dart';
import '../domain/item_labels.dart';
import '../domain/stock_config_commands.dart';

/// The catalogue's items of a business, by id: their name and price.
typedef CataloguePrices = Future<Map<String, ({String name, int priceCents})>> Function(String workspaceId);

class PortStockLabels implements StockLabels {
  PortStockLabels(this._groups, this._config, this._prices);

  final ItemGroups _groups;
  final StockConfigCommands _config;
  final CataloguePrices _prices;

  @override
  Future<List<ItemLabelFacts>> items(String workspaceId, List<String> itemIds) async {
    final catalogue = await _prices(workspaceId);
    final out = <ItemLabelFacts>[];
    for (final id in itemIds) {
      final item = await _config.item(workspaceId, id);
      final listed = catalogue[id];
      if (item == null || listed == null) continue;
      final effective = (await _groups.effective(workspaceId, id)).params;
      final saleUnit = effective[groupParamSaleUnit]?.value as String?;
      int? factor(String key) => saleUnit == null ? null : (effective[key]?.value as num?)?.toInt();
      out.add(
        ItemLabelFacts(
          itemId: id,
          name: listed.name,
          priceMinor: (effective[groupParamSalePrice]?.value as num?)?.toInt() ?? listed.priceCents,
          inventoryUnit: item.inventoryUnit,
          saleUnit: saleUnit,
          saleFactorNum: factor(groupParamSaleFactorNum),
          saleFactorDen: factor(groupParamSaleFactorDen),
          format: effective['label_template']?.value as String?,
          codes: [
            for (final c in item.codes.where((c) => c.kind == 'gtin')) ItemLabelCode(kind: c.kind, code: c.code),
            for (final c in item.codes.where((c) => c.kind == 'own' && c.unit == null)) ItemLabelCode(kind: c.kind, code: c.code),
          ],
        ),
      );
    }
    return out..sort((a, b) => compareNames(a.name, b.name));
  }
}
