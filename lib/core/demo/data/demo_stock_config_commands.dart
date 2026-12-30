// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (B1) -- the Demo's stock configuration, behind the same port as the
// server's: the reference business edits the units, codes and places of its
// small shop stock, in memory. A save names the revision it read, a stale one
// is refused, and a content that is not valid is refused with its field and
// reason as the server does (the same local check). Nothing leaves the
// process. Another Demo business keeps no stock, so it reads nothing.
import 'package:deskilo/features/stock/domain/stock_config_check.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;

import '../../places/plan_places.dart';
import '../demo_names.dart';
import '../demo_space_ids.dart';
import '../seed/demo_party_seed.dart' show demoCustomerSupplier;
import '../seed/demo_space_seed.dart' show DemoSpace;
import '../seed/purchasing/demo_purchase_suppliers.dart';
import 'demo_stock_candidates.dart';
import 'demo_stock_domain.dart';
import 'demo_stock_ids.dart';
import 'supplier_repository.dart';

/// The in-memory configuration of the reference business.
class DemoStockConfigCommands implements StockConfigCommands, SupplierTermsReader {
  DemoStockConfigCommands(this.workspaceId, {this.candidates, this.plan});

  /// The suppliers the business buys from, as its purchases keep them: an article may be of any of them.
  FakeSupplierRepository? purchasing;

  /// The one list of suppliers: the business's own, or the reference business's where a test gives none.
  List<Supplier> get _buysFrom => purchasing?.suppliers ?? [...demoPurchaseSuppliers, demoCustomerSupplier];

  /// Whether the business still buys from [supplierId]: nothing of a supplier that was put away is offered.
  bool buysFrom(String supplierId) => _buysFrom.any((s) => s.id == supplierId && s.isActive);

  /// Who sells an article: [wanted] where the business buys from it, else the first supplier it has (the shop has its
  /// roaster only).
  String _sellerOf(String wanted) {
    final active = [for (final s in _buysFrom) if (s.isActive) s.id];
    return active.contains(wanted) ? wanted : active.firstOrNull ?? wanted;
  }

  /// #4350 -- the services that may start being kept in stock, and the ones that have.
  final DemoStockCandidates? candidates;

  final String workspaceId;

  /// #4442 -- whether an item of the business has [code] as a packaging unit (a box of 6): a unit of measure cannot take it.
  bool packages(String businessId, String code) => _mine(businessId) && _items.values.any((i) => i.units.any((u) => u.unit == code));

  /// Works out the example of an item from its draft; set by the space, which knows the groups and the rates too.
  Future<ItemExample> Function(Map<String, Object?> draft)? exampleOf;

  @override
  Future<ItemExample?> itemExample(String workspaceId, Map<String, Object?> draft) async => exampleOf?.call(draft);

  /// Told the settings of an item each time they are saved: the business's catalogue holds the switches too.
  void Function(StockItemConfig saved)? onItemSaved;

  /// Whether the item [id] is sold; one without settings of its own is.
  bool isSold(String id) => _items[id]?.sellable ?? true;

  /// Whether the item [id] is kept in sizes or colours that are in use.
  bool keepsVariants(String id) => (_variants[id] ?? const []).any((v) => v.active);

  /// The ids of the sizes and colours of the item [id], in use or not.
  Set<String> variantIds(String id) => {for (final v in _variants[id] ?? const <StockVariant>[]) ?v.id};

  /// What the size or colour [variantId] of the item [id] is called; null when it has none of that id.
  String? variantLabel(String id, String variantId) =>
      (_variants[id] ?? const []).where((v) => v.id == variantId).firstOrNull?.label;

  final Map<String, StockItemConfig> _items = {
    'demo-item-beans': const StockItemConfig(
      itemId: 'demo-item-beans', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'kg', tracking: 'none', shelfLifeDays: null, units: [], codes: [],
    ),
    'demo-item-milk': const StockItemConfig(
      itemId: 'demo-item-milk', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'l', tracking: 'none', shelfLifeDays: null, units: [],
      // #4523 -- its GTIN: its labels carry it as EAN-13
      codes: [StockCodeDraft(code: '4006381333931', kind: 'gtin')],
    ),
    // #4487 -- the bottle deposit of the syrup: kept in stock, untracked, so a bottle brought back is counted again
    'demo-item-bottle': const StockItemConfig(
      itemId: 'demo-item-bottle', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [], codes: [],
    ),
    'demo-item-mugs': const StockItemConfig(
      itemId: 'demo-item-mugs', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null,
      units: [
        StockUnitDraft(unit: 'box', factorNum: 6, factorDen: 1, defaultPurchase: true),
        StockUnitDraft(unit: 'carton', factorNum: 12, factorDen: 1),
      ],
      ownPurchase: OwnUnit(unit: 'box'),
      codes: [
        StockCodeDraft(code: 'MUG-001', kind: 'own'),
        StockCodeDraft(code: 'MUG-CARTON', kind: 'own', unit: 'carton'),
      ],
    ),
    'demo-item-shirt': const StockItemConfig(
      itemId: 'demo-item-shirt', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [], codes: [],
    ),
    'demo-item-basket': const StockItemConfig(
      itemId: 'demo-item-basket', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'piece', tracking: 'serial', shelfLifeDays: null, units: [], codes: [],
    ),
    'demo-item-coffee-set': const StockItemConfig(
      itemId: 'demo-item-coffee-set', revision: 1, stockable: true, purchasable: false, sellable: true,
      inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [], codes: [],
    ),
    'demo-item-apples': const StockItemConfig(
      itemId: 'demo-item-apples', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'piece', tracking: 'lot', shelfLifeDays: 21, units: [], codes: [],
    ),
    'demo-item-syrup': const StockItemConfig(
      itemId: 'demo-item-syrup', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'l', tracking: 'none', shelfLifeDays: null,
      units: [StockUnitDraft(unit: 'third', factorNum: 1, factorDen: 3)], codes: [],
    ),
    // #4442 -- counted in metres; bought by the km through the business's general km-to-m conversion, so no unit of its own
    'demo-item-cable': const StockItemConfig(
      itemId: 'demo-item-cable', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'm', tracking: 'none', shelfLifeDays: null, units: [], codes: [],
    ),
    // the shop uses the cloths up itself: they are bought and not sold
    'demo-item-cloths': const StockItemConfig(
      itemId: 'demo-item-cloths', revision: 1, stockable: true, purchasable: true, sellable: false,
      inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [], codes: [],
    ),
    // handed out with a sale: sold, free of charge
    'demo-item-postcards': const StockItemConfig(
      itemId: 'demo-item-postcards', revision: 1, stockable: true, purchasable: true, sellable: true,
      inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [], codes: [],
    ),
  };

  /// #4819 -- named in the language the Demo was entered in.
  late final Map<String, StockPlaceConfig> _places = {
    DemoStockPlace.main: StockPlaceConfig(
      id: DemoStockPlace.main, revision: 1, kind: 'warehouse', code: 'MAIN', name: DemoNames.of(DemoName.mainStore),
      barcode: null, parentId: null, active: true, virtual: false, addressPath: 'MAIN',
    ),
    DemoStockPlace.shelf: StockPlaceConfig(
      id: DemoStockPlace.shelf, revision: 1, kind: 'shelf', code: 'SHELF-A', name: DemoNames.of(DemoName.shelfA),
      barcode: null, parentId: DemoStockPlace.main, active: true, virtual: false,
      addressPath: 'MAIN${stockAddressJoint}SHELF-A',
    ),
    // the reference business has a yoga studio, and a cupboard in it
    if (workspaceId == demoFirstSpaceId)
      DemoStockPlace.cupboard: StockPlaceConfig(
        id: DemoStockPlace.cupboard, revision: 1, kind: 'zone', code: 'CUPBOARD',
        name: DemoNames.of(DemoName.studioCupboard),
        barcode: null, parentId: DemoStockPlace.main, active: true, virtual: false,
        addressPath: 'MAIN${stockAddressJoint}CUPBOARD',
      ),
    // #4293 -- two sites: the store (MAIN, as before) and a central depot, each with a sales
    // and a back-room zone, and one full five-level address MAIN-SALES-A03-B02-S4.
    DemoStockPlace.depot: StockPlaceConfig(
      id: DemoStockPlace.depot, revision: 1, kind: 'site', code: 'DEPOT', name: DemoNames.of(DemoName.centralDepot),
      barcode: null, parentId: null, active: true, virtual: false, addressPath: 'DEPOT',
    ),
    DemoStockPlace.sales: StockPlaceConfig(
      id: DemoStockPlace.sales, revision: 1, kind: 'zone', code: 'SALES', name: DemoNames.of(DemoName.salesFloor),
      barcode: null, parentId: DemoStockPlace.main, active: true, virtual: false,
      pickRole: 'picking', addressPath: 'MAIN${stockAddressJoint}SALES',
    ),
    DemoStockPlace.back: StockPlaceConfig(
      id: DemoStockPlace.back, revision: 1, kind: 'zone', code: 'BACK', name: DemoNames.of(DemoName.backRoom),
      barcode: null, parentId: DemoStockPlace.main, active: true, virtual: false,
      pickRole: 'reserve', addressPath: 'MAIN${stockAddressJoint}BACK',
    ),
    DemoStockPlace.depotBack: StockPlaceConfig(
      id: DemoStockPlace.depotBack, revision: 1, kind: 'zone', code: 'BACK', name: DemoNames.of(DemoName.depotReserve),
      barcode: null, parentId: DemoStockPlace.depot, active: true, virtual: false,
      pickRole: 'reserve', addressPath: 'DEPOT${stockAddressJoint}BACK',
    ),
    DemoStockPlace.aisle: const StockPlaceConfig(
      id: DemoStockPlace.aisle, revision: 1, kind: 'aisle', code: 'A03', name: '',
      barcode: null, parentId: DemoStockPlace.sales, active: true, virtual: false,
      addressPath: 'MAIN${stockAddressJoint}SALES${stockAddressJoint}A03',
    ),
    DemoStockPlace.bay: const StockPlaceConfig(
      id: DemoStockPlace.bay, revision: 1, kind: 'bay', code: 'B02', name: '',
      barcode: null, parentId: DemoStockPlace.aisle, active: true, virtual: false,
      addressPath: 'MAIN${stockAddressJoint}SALES${stockAddressJoint}A03${stockAddressJoint}B02',
    ),
    DemoStockPlace.eyeShelf: StockPlaceConfig(
      id: DemoStockPlace.eyeShelf, revision: 1, kind: 'shelf', code: 'S4', name: DemoNames.of(DemoName.eyeLevel),
      barcode: null, parentId: DemoStockPlace.bay, active: true, virtual: false, pickRole: 'picking',
      addressPath: 'MAIN${stockAddressJoint}SALES${stockAddressJoint}A03${stockAddressJoint}B02${stockAddressJoint}S4',
    ),
    // #4170 -- a second site, and the places the server keeps for the goods on their way and the goods written off.
    DemoStockPlace.branch: StockPlaceConfig(
      id: DemoStockPlace.branch, revision: 1, kind: 'warehouse', code: 'BRANCH',
      name: DemoNames.of(DemoName.branchShop),
      barcode: null, parentId: null, active: true, virtual: false,
    ),
    DemoStockPlace.transit: const StockPlaceConfig(
      id: DemoStockPlace.transit, revision: 1, kind: 'in_transit', code: 'TRANSIT', name: '',
      barcode: null, parentId: null, active: true, virtual: true,
    ),
    DemoStockPlace.loss: const StockPlaceConfig(
      id: DemoStockPlace.loss, revision: 1, kind: 'loss', code: 'LOSS', name: '',
      barcode: null, parentId: null, active: true, virtual: true,
    ),
    DemoStockPlace.supplier: const StockPlaceConfig(
      id: DemoStockPlace.supplier, revision: 1, kind: 'supplier', code: 'SUPPLIER', name: '',
      barcode: null, parentId: null, active: true, virtual: true,
    ),
    DemoStockPlace.opening: const StockPlaceConfig(
      id: DemoStockPlace.opening, revision: 1, kind: 'opening', code: 'OPENING', name: '',
      barcode: null, parentId: null, active: true, virtual: true,
    ),
    // #4173 -- where a sale's goods go: the server's own customer place, which holds nothing.
    DemoStockPlace.customer: const StockPlaceConfig(
      id: DemoStockPlace.customer, revision: 1, kind: 'customer', code: 'CUSTOMER', name: '',
      barcode: null, parentId: null, active: true, virtual: true,
    ),
  };

  /// The items the Demo's movements name: their unit and tracking are fixed.
  static const _withHistory = {
    'demo-item-beans', 'demo-item-milk', 'demo-item-mugs', 'demo-item-syrup', 'demo-item-cable', 'demo-item-cloths',
    'demo-item-postcards',
  };

  int _next = 1;

  bool _mine(String id) => id == workspaceId;

  /// The settings of the item [itemId] as they stand; null for one that has none yet.
  StockItemConfig? itemNow(String itemId) => _items[itemId];

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async {
    if (!_mine(workspaceId)) return null;
    if (_items[itemId] case final known?) return known.withMovedSince(goods?.movedSince(itemId) ?? known.movedSince);
    // a service that is not an item yet: its settings as they stand, the stock one off
    final candidate = (await candidates?.unstocked() ?? const []).where((c) => c.id == itemId).firstOrNull;
    return candidate == null
        ? null
        : StockItemConfig(
            itemId: itemId, revision: 1, stockable: false, purchasable: true, sellable: true,
            inventoryUnit: candidate.unit, tracking: 'none', shelfLifeDays: null, units: const [], codes: const [],
          );
  }

  @override
  Future<List<StockPlaceConfig>> places(String workspaceId) async =>
      _mine(workspaceId)
          ? [for (final p in _places.values) p.standingAt(_standingOf(p.id))]
          : const [];

  /// The floor plan of the business, which the links of the storage places are judged by; without one nothing is linked.
  PlanPlaces Function()? plan;

  /// Where each storage place says that it stands.
  final Map<String, PlaceRef> _stands = {
    DemoStockPlace.cupboard: (kind: PlaceKind.office.name, id: DemoSpace.studio),
    // a shelf of the main store hangs in the open room, the depot is the garage; the main store itself says nothing
    DemoStockPlace.shelf: (kind: PlaceKind.office.name, id: DemoSpace.mainRoom),
    DemoStockPlace.depot: (kind: PlaceKind.site.name, id: 'demo-site-garage'),
  };

  /// Where the place [id] stands, as the server answers it: its own link, else that of the nearest place around it. A place
  /// that left the plan took its links along.
  StockPlaceStanding? _standingOf(String id) {
    final plan = this.plan?.call();
    if (plan == null) return null;
    for (String? at = id; at != null; at = _places[at]?.parentId) {
      if (plan[_stands[at]] case final place?) {
        return StockPlaceStanding(
          place: place.ref,
          names: [for (final up in plan.above(place).toList().reversed) up.name, place.name],
          givenBy: at,
        );
      }
    }
    return null;
  }

  /// Where the place [id] stands after a save of [place] inside [parentId]; refused in the server's words.
  PlaceRef? _standsAfter(StockPlaceDraft place, String? id, String? parentId) {
    final held = _stands[id];
    final ref = switch (place.stands) {
      (place: final chosen) => chosen,
      null => held,
    };
    if (ref == null) return null;
    if (ref != held && plan?.call()[ref] == null) {
      throw const StockConfigRefused('stands_id', StockRefusal.standsUnknown);
    }
    if (ref.kind == PlaceKind.site.name && parentId != null) {
      throw const StockConfigRefused('stands_id', StockRefusal.standsSiteInside);
    }
    return ref;
  }

  /// Keeps [ref] as where the place [id] stands; null takes it away.
  void _keepStands(String id, PlaceRef? ref) => ref == null ? _stands.remove(id) : _stands[id] = ref;

  /// #4403 -- the places and the packaging units, as the stock ledger reads them (in memory, no wait).
  Map<String, StockPlaceConfig> get placeMap => _places;
  List<StockUnitDraft> unitsOf(String itemId) => _items[itemId]?.units ?? const [];

  /// Whether goods of [itemId] moved already: how they are counted and told apart then stays.
  bool isFixed(String itemId) => _withHistory.contains(itemId);

  /// Told of each saved item as it was and as it is: the groups remember which settings became its own.
  void Function(StockItemConfig old, StockItemConfig now)? onSettingsChanged;

  @override
  Future<StockSaved> saveItem(String workspaceId, StockItemConfig config, String requestId) async {
    final old = _mine(workspaceId) ? await item(workspaceId, config.itemId) : null;
    if (old == null) throw const StockConfigRefused('item_id', StockRefusal.itemForeign);
    if (old.revision != config.revision) throw const StockConfigStale();
    // The first movement fixed the tracking of the shop's goods.
    final moved = old.hasMovements || _withHistory.contains(config.itemId);
    if (config.tracking != old.tracking && moved) throw const StockConfigInUse();
    final problems = checkStockItem(units: config.units, codes: config.codes);
    if (problems.isNotEmpty) {
      final first = problems.entries.first;
      throw StockConfigRefused(first.key, first.value);
    }
    for (final (i, c) in config.codes.indexed) {
      _refuseTaken(c.code, stockCodeField(i, 'code'), except: config.itemId);
    }
    // a code of a size is saved with the sizes: the settings leave each where it is
    final ofSizes = [for (final c in old.codes) if (c.variantId != null) c];
    final own = [for (final c in config.codes) if (c.variantId == null) c];
    for (final (i, c) in own.indexed) {
      if (ofSizes.any((s) => s.code == c.code)) {
        throw StockConfigRefused(stockCodeField(i, 'code'), StockRefusal.codeDuplicate);
      }
    }
    final revision = old.revision + 1;
    // the unit is fixed by the first movement; a service that has none yet takes the one chosen
    final turnsOn = config.stockable && !old.stockable;
    final unit = turnsOn || !moved ? config.inventoryUnit : old.inventoryUnit;
    _items[config.itemId] = StockItemConfig(
      itemId: config.itemId, revision: revision, stockable: config.stockable,
      purchasable: config.purchasable, sellable: config.sellable,
      inventoryUnit: unit, tracking: config.tracking, shelfLifeDays: config.shelfLifeDays,
      units: config.units, codes: [...own, ...ofSizes],
      ownSale: old.ownSale, ownPurchase: old.ownPurchase, ownReceive: old.ownReceive, movedSince: old.movedSince,
    );
    onSettingsChanged?.call(old, _items[config.itemId]!);
    onItemSaved?.call(_items[config.itemId]!);
    // a service turned into an item joins the goods ledger the other pages read
    final turnedOn = candidates;
    if (turnedOn != null && turnsOn && !turnedOn.added.any((a) => a.id == config.itemId)) {
      final named = (await turnedOn.unstocked()).where((c) => c.id == config.itemId).firstOrNull;
      if (named != null) turnedOn.added.add(StockItem(id: named.id, name: named.name, unit: unit));
    }
    return (id: config.itemId, revision: revision, replayed: false);
  }

  @override
  Future<StockSaved> saveItemUnits(
    String workspaceId, {
    required String itemId,
    required int expectedRevision,
    required String requestId,
    required ItemUnitsChange change,
  }) async {
    final old = _mine(workspaceId) ? await item(workspaceId, itemId) : null;
    if (old == null) throw const StockConfigRefused('item_id', StockRefusal.itemForeign);
    if (old.revision != expectedRevision) throw const StockConfigStale();
    final revision = old.revision + 1;
    _items[itemId] = StockItemConfig(
      itemId: itemId, revision: revision, stockable: old.stockable, purchasable: old.purchasable, sellable: old.sellable,
      inventoryUnit: old.inventoryUnit, tracking: old.tracking, shelfLifeDays: old.shelfLifeDays, units: old.units, codes: old.codes,
      ownSale: change.sale.changed ? change.sale.unit : old.ownSale,
      ownPurchase: change.purchase.changed ? change.purchase.unit : old.ownPurchase,
      ownReceive: change.receive.changed ? change.receive.unit : old.ownReceive,
      movedSince: old.movedSince,
    );
    return (id: itemId, revision: revision, replayed: false);
  }

  /// What the Demo's ledger knows of an item, wired by the Demo's kit: its name, and when its stock first moved.
  ({String? Function(String itemId) nameOf, DateTime? Function(String itemId) movedSince})? goods;

  /// Refuses [code] for [field] when another item than [except] has it, and names that item as the server does.
  void _refuseTaken(String code, String field, {String? except}) {
    final holder = _items.values.where((i) => i.itemId != except && i.codes.any((c) => c.code == code)).firstOrNull;
    if (holder == null) return;
    final name = goods?.nameOf(holder.itemId);
    throw StockConfigRefused(
      field,
      StockRefusal.codeDuplicate,
      holder: name == null ? null : (id: holder.itemId, name: name),
    );
  }

  /// #4402 -- what a new item needs beside its stock settings: a service of the Demo's catalogue and a home in its
  /// registry, wired by the Demo's kit. Without them a new item is refused as a malformed request.
  ({
    Future<String> Function(String name, int priceCents, String? vatRateId, String requestId) service,
    Future<void> Function(String itemId, String placeId, String requestId) home,
  })? newItems;

  /// The items made by request id: a retry answers the item it first made.
  final Map<String, StockSaved> _made = {};

  @override
  Future<StockSaved> createItem(String workspaceId, NewStockItemDraft draft, String requestId) async {
    final steps = newItems;
    if (!_mine(workspaceId) || steps == null) throw const StockConfigRefused('request', StockRefusal.malformed);
    if (_made[requestId] case final done?) return (id: done.id, revision: done.revision, replayed: true);
    // the server makes the three in one transaction: what it would refuse is refused before anything is made
    if (draft.sellable && draft.priceCents == null) {
      throw const StockConfigRefused('price_cents', StockRefusal.priceMissing);
    }
    if (draft.barcode case final code?) _refuseTaken(code, stockCodeField(0, 'code'));
    if (draft.homeLocationId case final home?) {
      final place = _places[home];
      if (place == null || place.virtual || !place.active) throw const StockConfigRefused('home_location_id', StockRefusal.homeInvalid);
    }
    final price = draft.sellable ? draft.priceCents! : 0;
    final id = await steps.service(draft.name, price, draft.vatRateId, '$requestId:service');
    final saved = await saveItem(
      workspaceId,
      StockItemConfig(
        itemId: id, revision: (await item(workspaceId, id))?.revision ?? 1, stockable: true,
        purchasable: draft.purchasable, sellable: draft.sellable,
        inventoryUnit: draft.inventoryUnit, tracking: 'none', shelfLifeDays: null, units: const [],
        codes: [if (draft.barcode case final code?) StockCodeDraft(code: code, kind: 'own')],
      ),
      '$requestId:settings',
    );
    if (draft.homeLocationId case final home?) await steps.home(id, home, '$requestId:home');
    return _made[requestId] = (id: id, revision: saved.revision, replayed: false);
  }

  /// Gives an item that was switched off the barcode and the home of [draft], as a file that brings it again does, and
  /// has it sold only with a price. A barcode or a home the file leaves empty stays as it is.
  Future<void> renewItem(String workspaceId, String itemId, NewStockItemDraft draft, String requestId) async {
    final old = await item(workspaceId, itemId);
    if (old == null) throw const StockConfigRefused('item_id', StockRefusal.itemForeign);
    final added = draft.barcode;
    final newCode = added != null && !old.codes.any((c) => c.unit == null && c.code == added);
    if (newCode || old.sellable != draft.sellable || !old.purchasable) {
      await saveItem(
        workspaceId,
        StockItemConfig(
          itemId: itemId, revision: old.revision, stockable: old.stockable,
          purchasable: true, sellable: draft.sellable,
          inventoryUnit: old.inventoryUnit, tracking: old.tracking,
          shelfLifeDays: old.shelfLifeDays, units: old.units,
          codes: [
            for (final c in old.codes)
              if (!newCode || c.unit != null) c,
            if (newCode) StockCodeDraft(code: added, kind: 'own'),
          ],
          ownSale: old.ownSale, ownPurchase: old.ownPurchase,
          ownReceive: old.ownReceive, movedSince: old.movedSince,
        ),
        '$requestId:settings',
      );
    }
    if (draft.homeLocationId case final home?) await newItems?.home(itemId, home, '$requestId:home');
  }

  @override
  Future<StockSaved> savePlace(
    String workspaceId, {
    required StockPlaceDraft place,
    required String requestId,
    String? placeId,
    int? expectedRevision,
  }) async {
    final body = place.toJson();
    if (!_mine(workspaceId)) throw const StockConfigRefused('place', StockRefusal.locationParentForeign);
    final old = placeId == null ? null : _places[placeId];
    if (placeId != null && old == null) throw const StockConfigRefused('place', StockRefusal.locationParentForeign);
    if (old != null && old.revision != expectedRevision) throw const StockConfigStale();
    final code = (body['code'] as String? ?? '').trim();
    final problems = checkStockPlace(code: code, name: body['name'] as String? ?? '', barcode: body['barcode'] as String? ?? '');
    if (problems.entries.firstOrNull case final first?) throw StockConfigRefused(first.key, first.value);
    final parentId = body.containsKey('parent_id') ? body['parent_id'] as String? : old?.parentId;
    final kind = body['kind'] as String? ?? old?.kind ?? 'shelf';
    final pick = body.containsKey('pick_role') ? body['pick_role'] as String? : old?.pickRole;
    final refused = stockPlaceSaveRefusal(_places, code: code, kind: kind, parentId: parentId, pickRole: pick, old: old);
    if (refused != null) throw refused;
    final stands = _standsAfter(place, placeId, parentId);
    final id = placeId ?? 'demo-place-new-${_next++}';
    final revision = (old?.revision ?? 0) + 1;
    _places[id] = StockPlaceConfig(
      id: id, revision: revision, kind: kind, code: code,
      name: body['name'] as String? ?? '', barcode: body['barcode'] as String?,
      parentId: parentId, active: body['active'] as bool? ?? true, virtual: false,
      receivesFromSuppliers: stockKindLevel(kind) != 1 || (body['receives_from_suppliers'] as bool? ?? true),
      pickRole: stockKindLevel(kind) == 1 ? null : pick,
      addressPath: stockAddressUnder(_places, parentId, code),
    );
    stockReaddressBelow(_places, id);
    _keepStands(id, stands);
    return (id: id, revision: revision, replayed: false);
  }

  /// #4819 -- named in the language the Demo was entered in.
  final Map<String, StockDimension> _dimensions = {
    'demo-dim-colour': StockDimension(
      id: 'demo-dim-colour', revision: 1, name: DemoNames.of(DemoName.colour), active: true,
      values: [
        StockDimensionValue(id: 'demo-val-red', label: DemoNames.of(DemoName.red), active: true),
        StockDimensionValue(id: 'demo-val-blue', label: DemoNames.of(DemoName.blue), active: true),
      ],
    ),
    'demo-dim-size': StockDimension(
      id: 'demo-dim-size', revision: 1, name: DemoNames.of(DemoName.size), active: true,
      values: [
        const StockDimensionValue(id: 'demo-val-m', label: 'M', active: true),
        const StockDimensionValue(id: 'demo-val-l', label: 'L', active: true),
      ],
    ),
  };

  final Map<String, List<StockVariant>> _variants = {};
  late final Map<String, SupplierItemMapping> _mappings = {
    'demo-map-1': SupplierItemMapping(
      id: 'demo-map-1', revision: 1, supplierId: _sellerOf(demoCustomerSupplier.id), itemId: 'demo-item-mugs',
      variantId: null, articleRef: 'MUG-BOX-6', purchaseUnit: 'box', active: true,
    ),
    // the article the reorder proposals order the beans from
    'demo-map-beans': SupplierItemMapping(
      id: 'demo-map-beans', revision: 1, supplierId: _sellerOf('demo-supplier-coffee'), itemId: 'demo-item-beans',
      variantId: null, articleRef: 'BEANS-5KG', purchaseUnit: null, active: true,
      terms: const MappingTerms(netPriceCents: 1650, priceCurrency: 'EUR', orderMultiple: 5, leadDays: 3),
    ),
  };

  @override
  Future<List<StockDimension>> dimensions(String workspaceId) async =>
      _mine(workspaceId) ? _dimensions.values.toList() : const [];

  /// Item id -> the place it belongs at: the eye-level shelf of the sales floor, the back room,
  /// the store's shelf A where the mugs are kept (#5061); the syrup has none yet.
  final Map<String, String?> homePlaces = {
    'demo-item-beans': DemoStockPlace.eyeShelf,
    'demo-item-milk': DemoStockPlace.back,
    'demo-item-mugs': DemoStockPlace.shelf,
    'demo-item-cloths': DemoStockPlace.depotBack,
    'demo-item-postcards': DemoStockPlace.depotBack,
  };

  @override
  Future<StockHomes> homes(String workspaceId, List<String> itemIds) async => (
    items: {
      if (_mine(workspaceId))
        for (final id in itemIds) id: ?homePlaces[id],
    },
    variants: const <String, String>{},
  );

  @override
  Future<List<StockVariant>> variants(String workspaceId, String itemId) async =>
      _mine(workspaceId)
          ? [for (final v in _variants[itemId] ?? const <StockVariant>[]) v.withCodes(_codesOf(itemId, v.id))]
          : const [];

  /// The codes that name the variant [variantId] of the item [itemId].
  List<StockCodeDraft> _codesOf(String itemId, String? variantId) => [
    for (final c in _items[itemId]?.codes ?? const <StockCodeDraft>[])
      if (c.variantId != null && c.variantId == variantId) c,
  ];

  /// Refuses a code of [variants] that is not readable or that something else has, at its line, as the server does.
  void _checkVariantCodes(StockItemConfig item, List<StockVariant> variants) {
    final recoded = {for (final v in variants) if (v.codes != null) ?v.id};
    final seen = {
      for (final c in item.codes)
        if (c.variantId == null || !recoded.contains(c.variantId)) c.code,
    };
    for (final (i, v) in variants.indexed) {
      for (final (n, c) in (v.codes ?? const <StockCodeDraft>[]).indexed) {
        final field = 'variants[$i].codes[$n].code';
        final code = StockCodeDraft(code: c.code, kind: c.kind);
        final wrong = checkStockItem(units: const [], codes: [code]).values.firstOrNull;
        if (wrong != null) throw StockConfigRefused(field, wrong);
        _refuseTaken(c.code, field, except: item.itemId);
        if (!seen.add(c.code)) throw StockConfigRefused(field, StockRefusal.codeDuplicate);
      }
    }
  }

  @override
  Future<List<StockSupplierRef>> suppliers(String workspaceId) async => _mine(workspaceId)
      ? [
          for (final s in _buysFrom)
            StockSupplierRef(id: s.id, name: s.name),
        ]
      : const [];

  @override
  Future<List<SupplierItemMapping>> mappings(String workspaceId) async =>
      _mine(workspaceId) ? _mappings.values.toList() : const [];

  @override
  Future<StockSaved> saveDimension(
    String workspaceId, {
    required StockDimension dimension,
    required String requestId,
    String? dimensionId,
    int? expectedRevision,
  }) async {
    final body = dimension.toSave();
    final old = dimensionId == null ? null : _dimensions[dimensionId];
    if (dimensionId != null && old == null) throw const StockConfigRefused('request', StockRefusal.malformed);
    if (old != null && old.revision != expectedRevision) throw const StockConfigStale();
    final name = (body['name'] as String? ?? old?.name ?? '').trim();
    final raw = [for (final v in (body['values'] as List?) ?? const []) StockDimensionValue.fromJson(v)];
    final others = [for (final d in _dimensions.values) if (d.id != dimensionId) d.name];
    final refused = stockDimensionRefusal(name, others, [for (final v in raw) v.label]);
    if (refused != null) throw refused;
    final values = [for (final v in raw) StockDimensionValue(id: v.id ?? 'demo-val-${_next++}', label: v.label.trim(), active: v.active)];
    final id = dimensionId ?? 'demo-dim-${_next++}';
    final revision = (old?.revision ?? 0) + 1;
    _dimensions[id] = StockDimension(
      id: id, revision: revision, name: name, active: body['active'] as bool? ?? true, values: values,
    );
    return (id: id, revision: revision, replayed: false);
  }

  @override
  Future<StockSaved> saveVariants(
    String workspaceId,
    String itemId, {
    required List<StockVariant> variants,
    required int expectedRevision,
    required String requestId,
  }) async {
    final item = _mine(workspaceId) ? _items[itemId] : null;
    if (item == null) throw const StockConfigRefused('item_id', StockRefusal.itemForeign);
    if (item.revision != expectedRevision) throw const StockConfigStale();
    final refused = stockVariantsRefusal(
      [for (final v in variants) (values: v.values, priceCents: v.priceCents)],
      (d) => _dimensions[d]?.values.map((x) => x.id).whereType<String>().toSet(),
    );
    if (refused != null) throw refused;
    _checkVariantCodes(item, variants);
    final saved = [
      for (final v in variants)
        StockVariant(
          id: v.id ?? 'demo-variant-${_next++}', values: v.values, priceCents: v.priceCents,
          active: v.active, label: _labelOf(v.values),
          codes: v.codes ?? _codesOf(itemId, v.id),
        ),
    ];
    _variants[itemId] = saved;
    final revision = item.revision + 1;
    _items[itemId] = StockItemConfig(
      itemId: itemId, revision: revision, stockable: item.stockable, purchasable: item.purchasable,
      sellable: item.sellable, inventoryUnit: item.inventoryUnit, tracking: item.tracking,
      shelfLifeDays: item.shelfLifeDays, units: item.units,
      codes: [
        for (final c in item.codes) if (c.variantId == null || !saved.any((v) => v.id == c.variantId)) c,
        for (final v in saved)
          for (final c in v.codes!)
            StockCodeDraft(code: c.code, kind: c.kind, unit: c.unit, variantId: v.id),
      ],
      ownSale: item.ownSale, ownPurchase: item.ownPurchase, ownReceive: item.ownReceive, movedSince: item.movedSince,
    );
    return (id: itemId, revision: revision, replayed: false);
  }

  String _labelOf(Map<String, String> values) {
    final parts = <(String, String)>[
      for (final d in _dimensions.values)
        if (values[d.id] case final valueId?)
          (d.name, d.values.where((v) => v.id == valueId).map((v) => v.label).firstOrNull ?? ''),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return parts.map((p) => '${p.$1}: ${p.$2}').join(' · ');
  }

  /// #4521 -- as the server's reader: the variant's own active mapping before the item's.
  @override
  Future<MappedTerms?> termsFor(String workspaceId, {required String supplierId, required String itemId, String? variantId}) async {
    if (!_mine(workspaceId)) return null;
    final own = _mappings.values.where((m) => m.active && m.supplierId == supplierId && m.itemId == itemId);
    final found = own.where((m) => variantId != null && m.variantId == variantId).firstOrNull ?? own.where((m) => m.variantId == null).firstOrNull;
    return found == null
        ? null
        : MappedTerms(mappingId: found.id, articleRef: found.articleRef, purchaseUnit: found.purchaseUnit, terms: found.terms);
  }

  @override
  Future<StockSaved> saveMapping(
    String workspaceId, {
    required SupplierMappingDraft mapping,
    required String requestId,
    String? mappingId,
    int? expectedRevision,
  }) async {
    final body = mapping.toJson();
    final old = mappingId == null ? null : _mappings[mappingId];
    if (mappingId != null && old == null) throw const StockConfigRefused('request', StockRefusal.malformed);
    if (old != null && old.revision != expectedRevision) throw const StockConfigStale();
    final supplier = body['supplier_id'] as String? ?? old?.supplierId;
    final itemId = body['item_id'] as String? ?? old?.itemId;
    final ref = (body['article_ref'] as String? ?? old?.articleRef ?? '').trim();
    final unit = body.containsKey('purchase_unit') ? body['purchase_unit'] as String? : old?.purchaseUnit;
    // as the server: what is left out keeps its stored value
    final terms = mapping.onlyUse ? old?.terms ?? const MappingTerms() : mapping.terms;
    final refused = supplierMappingRefusal(
      supplierKnown: supplier != null && (await suppliers(workspaceId)).any((s) => s.id == supplier),
      item: itemId == null ? null : _items[itemId],
      articleRef: ref,
      purchaseUnit: unit,
      refTaken: _mappings.values.any((m) => m.supplierId == supplier && m.articleRef == ref && m.id != mappingId),
      terms: terms,
    );
    if (refused != null) throw refused;
    final id = mappingId ?? 'demo-map-new-${_next++}'; // the seeded articles have numbers of their own
    final revision = (old?.revision ?? 0) + 1;
    _mappings[id] = SupplierItemMapping(
      id: id, revision: revision, supplierId: supplier!, itemId: itemId!,
      variantId: body.containsKey('variant_id') ? body['variant_id'] as String? : old?.variantId,
      articleRef: ref, purchaseUnit: unit, active: body['active'] as bool? ?? old?.active ?? true, terms: terms,
    );
    return (id: id, revision: revision, replayed: false);
  }
}
