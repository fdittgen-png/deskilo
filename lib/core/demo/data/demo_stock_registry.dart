// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4293 (G7, cut B) -- the Demo's product and place registry for the reference business: its
// shop items with a barcode, unit, price, last known cost, a home address and what the ONE Demo
// ledger holds. A home place is advice kept here: naming one moves nothing in the ledger. The
// rules are the server's: only a real, active place of the business is a home, the filters keep
// what is homed in a place or below it, and a page is bounded and continues from its cursor.
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'demo_stock_config_commands.dart';
import 'demo_stock_domain.dart';
import 'demo_stock_ledger.dart';
import 'till/demo_till_rules.dart' show demoTillUnstocked;

class DemoStockRegistry implements StockRegistry {
  DemoStockRegistry(this._workspaceId, this._ledger, this._config);

  final String _workspaceId;
  final DemoStockLedger _ledger;
  final DemoStockConfigCommands _config;

  /// What the services of the business cost in cents, by their ids. An item made in this session has its price there:
  /// the [catalogue] holds only the items the business starts with.
  Future<Map<String, int>> Function()? prices;

  /// Item id -> (barcode, price in cents, cost in minor units of one inventory unit).
  static const catalogue = <String, (String, int, String?)>{
    'demo-item-beans': ('3017620422003', 2400, '1650'),
    'demo-item-milk': ('3256540000032', 210, '120'),
    'demo-item-mugs': ('4006381333931', 890, null),
    'demo-item-syrup': ('5000112548167', 780, '410'),
    'demo-item-bottle': ('2000000000251', 25, '10'),
    // #4442 -- the installation cable, priced and costed per metre
    'demo-item-cable': ('2000000000268', 135, '62'),
    // the cloths are not sold and have no price to show; the postcards are free of charge
    'demo-item-cloths': ('2000000000275', 0, '45'),
    'demo-item-postcards': ('2000000000282', 0, '8'),
    // two mugs and a quarter of a kilo of beans, for a little less than they cost one by one
    DemoStockLedger.coffeeSetId: ('2000000000299', 2300, null),
  };

  Future<List<StockPlaceConfig>> _places() => _config.places(_workspaceId);

  /// The first barcode the settings of an item made in this session give its inventory unit.
  Future<String?> _barcodeOf(String itemId) async => (await _config.item(_workspaceId, itemId))?.codes
      .where((code) => code.unit == null && code.variantId == null)
      .firstOrNull
      ?.code;

  /// [place] and every place inside it.
  Set<String> _within(List<StockPlaceConfig> all, String place) {
    final out = {place};
    var grew = true;
    while (grew) {
      grew = false;
      for (final p in all) {
        if (p.parentId != null && out.contains(p.parentId) && out.add(p.id)) grew = true;
      }
    }
    return out;
  }

  @override
  Future<StockPage<StockRegistryRow>> page(
    String workspaceId, {
    String? placeId,
    bool noHome = false,
    int limit = 50,
    StockCursor? after,
  }) async {
    if (workspaceId != _workspaceId) return const StockPage(rows: [], complete: true);
    final places = await _places();
    final byId = {for (final p in places) p.id: p};
    final scope = placeId == null ? null : _within(places, placeId);
    final onHand = await _ledger.onHand();
    final made = {...?_ledger.candidates?.added.map((item) => item.id)};
    final costs = made.isEmpty ? const <String, int>{} : (await prices?.call() ?? const <String, int>{});
    final rows = <StockRegistryRow>[];
    for (final item in _ledger.itemList) {
      final entry = catalogue[item.id];
      final home = byId[_config.homePlaces[item.id]];
      if (noHome && home != null) continue;
      if (scope != null && (home == null || !scope.contains(home.id))) continue;
      var held = ExactQuantity.zero;
      for (final r in onHand) {
        if (r.itemId == item.id && r.variantId == null) held = held + r.quantity;
      }
      rows.add(
        StockRegistryRow(
          itemId: item.id,
          itemName: item.name,
          unit: item.unit,
          barcode: entry?.$1 ?? (made.contains(item.id) ? await _barcodeOf(item.id) : null),
          priceCents: entry?.$2 ?? demoTillUnstocked[item.id] ?? (made.contains(item.id) ? costs[item.id] : null),
          cost: entry?.$3,
          costVisible: true,
          homeLocationId: home?.id,
          homeCode: home?.code,
          homeAddressPath: home?.addressPath,
          onHand: held,
        ),
      );
    }
    rows.sort((a, b) => a.itemName.compareTo(b.itemName));
    final from = (after?['offset'] as int?) ?? 0;
    final shown = rows.skip(from).take(limit).toList();
    final more = from + limit < rows.length;
    return StockPage(rows: shown, complete: !more, next: more ? {'version': 1, 'offset': from + limit} : null);
  }

  @override
  Future<void> setHome(
    String workspaceId, {
    required String itemId,
    required String? variantId,
    required String? placeId,
    required String requestId,
  }) async {
    // an item of the catalogue, or a service made an item in this session (#4402)
    if (workspaceId != _workspaceId || (!catalogue.containsKey(itemId) && (await _config.item(workspaceId, itemId))?.stockable != true)) {
      throw const StockConfigRefused('item', StockRefusal.itemUnknown);
    }
    if (placeId != null) {
      final place = (await _places()).where((p) => p.id == placeId).firstOrNull;
      if (place == null || place.virtual || !place.active) {
        throw const StockConfigRefused('home_location_id', StockRefusal.homeInvalid);
      }
    }
    _config.homePlaces[itemId] = placeId;
  }
}
