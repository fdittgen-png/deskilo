// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4359 (G10) -- the Demo resolves a scanned code through the same port as the server: a place by its barcode or
// code, an item by its barcode (what the registry shows) or one of its own codes, a package-unit code as the item
// with the unit's exact factor. It reads the Demo's own registry and configuration, so what a person adds there
// is what a scan finds; a code that names nothing is `unknown`, never an error.
import '../../../features/stock/domain/stock_code_resolver.dart';
import '../../../features/stock/domain/stock_config.dart';
import '../../../features/stock/domain/stock_config_commands.dart';
import '../../../features/stock/domain/stock_page.dart';
import '../../../features/stock/domain/stock_registry.dart';
import '../../../features/stock/domain/stock_tags.dart';
import '../../data/page_sizes.dart';
import '../../scan/gs1.dart' show gtinValid;
import '../../scan/sgtin.dart';
import 'demo_stock_ledger.dart';
import 'demo_stock_tags.dart';

class DemoStockCodeResolver implements StockCodeResolver {
  DemoStockCodeResolver(this._workspaceId, this._config, this._registry, [this._tags, this._ledger]);

  final String _workspaceId;
  final StockConfigCommands _config;
  final StockRegistry _registry;
  final DemoStockTags? _tags;

  /// The ledger whose lots a code may name; without it none does.
  final DemoStockLedger? _ledger;

  @override
  Future<StockCodeResolution> resolve(String workspaceId, String code) async {
    final typed = code.trim();
    if (workspaceId != _workspaceId || typed.isEmpty) return StockCodeResolution.unknown(typed);
    final held = _tags?.ownerOf(DemoStockTags.normalise(typed));
    final places = await _config.places(_workspaceId);
    return await _place(places, typed, held) ??
        await _item(typed, held) ??
        _lot(typed) ??
        StockCodeResolution.unknown(typed);
  }

  /// What [code] means on a document: one of the business's own codes, the same trade number in another length, a tag of
  /// an article, then a tag that carries the number of our barcode. Places are passed over; null for nothing.
  Future<StockCodeResolution?> article(String code) async {
    final typed = code.trim();
    if (typed.isEmpty) return null;
    if (await _item(typed, null) ?? await _sameNumber(typed) case final own?) return own;
    final tag = DemoStockTags.normalise(typed);
    if (_tags?.ownerOf(tag) case final held? when held.itemId != null) {
      if (await _item(typed, held) case final tagged?) return tagged;
    }
    final carried = gtinOfSgtin96(tag);
    final ours = carried == null ? null : await _sameNumber(carried);
    return ours == null
        ? null
        : StockCodeResolution(
            kind: ScannedKind.item,
            code: typed,
            matchedBy: 'sgtin',
            item: ours.item,
            unit: ours.unit,
          );
  }

  /// The item whose trade number is [typed], whatever the length either is written in.
  Future<StockCodeResolution?> _sameNumber(String typed) async {
    if (!RegExp(r'^[0-9]{8,14}$').hasMatch(typed) || !gtinValid(typed)) return null;
    final digits = typed.replaceFirst(RegExp('^0+'), '');
    for (final length in const [8, 12, 13, 14]) {
      if (digits.length > length) continue;
      if (await _item(digits.padLeft(length, '0'), null) case final found?) return found;
    }
    return null;
  }

  /// A place by its tag, barcode or code.
  Future<StockCodeResolution?> _place(List<StockPlaceConfig> places, String typed, TagOwner? held) async {
    // #4495 -- a code several places carry names them all, as the server answers: the app asks which
    final byCode = [for (final p in places) if (p.active && p.isAddressable && p.code == typed && held?.locationId != p.id && p.barcode != typed) p];
    if (byCode.length > 1 && places.every((p) => p.barcode != typed)) {
      return StockCodeResolution(
        kind: ScannedKind.place,
        code: typed,
        matchedBy: 'place_code',
        placeChoices: [
          for (final p in byCode)
            ScannedPlace(id: p.id, code: p.code, name: p.name, kind: p.kind, path: p.addressPath.split(stockAddressJoint).join(' › ')),
        ],
      );
    }
    for (final p in places) {
      if (!p.active) continue;
      final byTag = held?.locationId == p.id;
      final byBarcode = p.barcode != null && p.barcode == typed;
      if (!byTag && !byBarcode && p.code != typed) continue;
      return StockCodeResolution(
        kind: byTag ? ScannedKind.tag : ScannedKind.place,
        code: byTag ? DemoStockTags.normalise(typed) : typed,
        matchedBy: byTag ? 'tag' : (byBarcode ? 'place_barcode' : 'place_code'),
        place: ScannedPlace(id: p.id, code: p.code, name: p.name, kind: p.kind),
        tagBound: byTag,
      );
    }
    return null;
  }

  /// A lot by the code on its label, with the item it is of.
  StockCodeResolution? _lot(String typed) {
    final lot = _ledger?.lots.where((l) => l.lotCode == typed).firstOrNull;
    final item = lot == null ? null : _ledger?.itemOf(lot.itemId);
    if (lot == null || item == null) return null;
    return StockCodeResolution(
      kind: ScannedKind.lot,
      code: typed,
      matchedBy: 'lot_label',
      item: ScannedItem(id: item.id, name: item.name, unit: item.unit),
      lotId: lot.lotId,
      lotCode: lot.lotCode,
    );
  }

  /// An item by its tag, barcode or one of its own codes (a package-unit code carries its factor).
  Future<StockCodeResolution?> _item(String typed, TagOwner? held) async {
    StockCursor? after;
    var complete = false;
    while (!complete) {
      final page = await _registry.page(_workspaceId, limit: PageSizes.stockPageMax, after: after);
      final found = await _inPage(page.rows, typed, held);
      if (found != null) return found;
      complete = page.complete || page.next == null;
      after = page.next;
    }
    return null;
  }

  /// The row of [rows] that [typed] names, if any.
  Future<StockCodeResolution?> _inPage(List<StockRegistryRow> rows, String typed, TagOwner? held) async {
    for (final row in rows) {
      final item = ScannedItem(id: row.itemId, name: row.itemName, unit: row.unit);
      if (held?.itemId == row.itemId) {
        final norm = DemoStockTags.normalise(typed);
        return StockCodeResolution(
          kind: ScannedKind.tag,
          code: norm,
          matchedBy: 'tag',
          item: item,
          tagBound: true,
          tagOwnerKind: _tags?.pieceItemOf(norm) != null ? 'piece' : held?.kind,
        );
      }
      if (row.barcode == typed) return StockCodeResolution(kind: ScannedKind.item, code: typed, matchedBy: 'gtin', item: item);
      final config = await _config.item(_workspaceId, row.itemId);
      final named = config?.codes.where((c) => c.code == typed).firstOrNull;
      if (config == null || named == null) continue;
      final unit = named.unit == null ? null : config.units.where((u) => u.unit == named.unit).firstOrNull;
      return StockCodeResolution(
        kind: ScannedKind.item,
        code: typed,
        matchedBy: unit == null ? 'own_code' : 'unit_code',
        item: item,
        unit: unit == null ? null : _scanned(unit),
      );
    }
    return null;
  }

  static ScannedUnit _scanned(StockUnitDraft u) => ScannedUnit(unit: u.unit, factorNum: u.factorNum, factorDen: u.factorDen);
}
