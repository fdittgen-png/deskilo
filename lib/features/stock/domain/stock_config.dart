// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (A1) -- what an operator edits of the stock configuration: an item's
// stock metadata with its package units and codes, and the business's places.
// Each save names the revision it read; the server refuses a stale one, and
// refuses a content that is not valid with the field and the reason, so the
// screen can show it under that field.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/places/plan_places.dart' show PlaceRef, PlanPlaces;
import '../../../core/scan/gs1.dart' show gtinValid;
import 'stock_refusal.dart';

export 'items_on_sale.dart';
export 'stock_refusal.dart';

/// A package unit of one item: `factorNum / factorDen` of its inventory unit.
class StockUnitDraft {
  const StockUnitDraft({
    required this.unit,
    required this.factorNum,
    required this.factorDen,
    this.defaultPurchase = false,
    this.defaultSale = false,
    this.priceCents,
  });

  final String unit;
  final int factorNum;
  final int factorDen;
  final bool defaultPurchase;
  final bool defaultSale;

  /// #4479 -- the price of ONE of this unit in the minor units of the item's price; null: the item's price times the factor.
  final int? priceCents;

  Map<String, Object?> toJson() => {
    'unit': unit,
    'factor_num': factorNum,
    'factor_den': factorDen,
    'default_purchase': defaultPurchase,
    'default_sale': defaultSale,
    'price_cents': priceCents,
  };

  factory StockUnitDraft.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'item_units');
    return StockUnitDraft(
      unit: r.string('unit'),
      factorNum: r.integer('factor_num'),
      factorDen: r.integer('factor_den'),
      defaultPurchase: r.boolOr('default_purchase', fallback: false),
      defaultSale: r.boolOr('default_sale', fallback: false),
      priceCents: r.intOrNull('price_cents'),
    );
  }
}

/// #4546 -- a unit an item states itself for one use (its sale, purchase or receive): the unit with the factor to its inventory unit and, for
/// the sale, the price of one, when it gives them (a unit that converts by the item's conversions or the general ones needs none).
class OwnUnit {
  const OwnUnit({required this.unit, this.factorNum, this.factorDen, this.priceCents});

  final String unit;
  final int? factorNum;
  final int? factorDen;
  final int? priceCents;

  /// The block as `item_units_save_v1` takes it.
  Map<String, Object?> toJson() => {
    'unit': unit,
    if (factorNum != null) 'factor_num': factorNum,
    if (factorDen != null) 'factor_den': factorDen,
    if (priceCents != null) 'price_cents': priceCents,
  };

  /// The block an item holds in [prefix] (`default_sale`, ...): its columns `<prefix>_unit`, `_factor_num`, `_factor_den` and, for the sale, `_price_cents`.
  static OwnUnit? read(JsonReader r, String prefix) {
    final unit = r.stringOrNull('${prefix}_unit');
    if (unit == null || unit.isEmpty) return null;
    return OwnUnit(unit: unit, factorNum: r.intOrNull('${prefix}_factor_num'), factorDen: r.intOrNull('${prefix}_factor_den'), priceCents: r.intOrNull('${prefix}_price_cents'));
  }
}

/// #4546 -- what a save does to one of an item's own units: leaves it ([keep]), states it, or (a null unit) gives it back to its group's.
class UnitChange {
  const UnitChange.keep() : changed = false, unit = null;
  const UnitChange.to(this.unit) : changed = true;

  final bool changed;
  final OwnUnit? unit;
}

/// #4546 -- the change to the sale, purchase and receive units of an item, as `item_units_save_v1` takes it: a unit not changed is not sent.
class ItemUnitsChange {
  const ItemUnitsChange({this.sale = const UnitChange.keep(), this.purchase = const UnitChange.keep(), this.receive = const UnitChange.keep()});

  final UnitChange sale;
  final UnitChange purchase;
  final UnitChange receive;

  bool get isEmpty => !sale.changed && !purchase.changed && !receive.changed;

  Map<String, Object?> toJson() => {
    if (sale.changed) 'sale': sale.unit?.toJson(),
    if (purchase.changed) 'purchase': purchase.unit?.toJson(),
    if (receive.changed) 'receive': receive.unit?.toJson(),
  };
}

/// A code of one item: a GTIN (with its check digit) or the business's own.
class StockCodeDraft {
  const StockCodeDraft({required this.code, required this.kind, this.unit, this.variantId});

  /// [code] as a person typed or pasted it into one bar code field, in the place of [held]. One left alone keeps its kind; of
  /// a new one the check digit says whether it is a GTIN, because the field does not ask.
  factory StockCodeDraft.typed(String code, {StockCodeDraft? held}) => held != null && held.code == code
      ? held
      : StockCodeDraft(code: code, kind: gtinValid(code) ? 'gtin' : 'own', unit: held?.unit, variantId: held?.variantId);

  final String code;

  /// `gtin` or `own`.
  final String kind;

  /// The package unit the code names; null is the inventory unit.
  final String? unit;

  /// The variant the code names; null for a code of the item itself. A save sends it back, else the variant loses it.
  final String? variantId;

  Map<String, Object?> toJson() => {'code': code, 'kind': kind, 'unit': unit, 'variant_id': ?variantId};

  factory StockCodeDraft.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'item_codes');
    return StockCodeDraft(
      code: r.string('code'),
      kind: r.string('kind'),
      unit: r.stringOrNull('unit'),
      variantId: r.stringOrNull('variant_id'),
    );
  }
}

/// The item a code belongs to.
typedef StockCodeHolder = ({String id, String name});

/// The stock side of one item, as read and as saved.
class StockItemConfig {
  const StockItemConfig({
    required this.itemId,
    required this.revision,
    required this.stockable,
    required this.purchasable,
    required this.sellable,
    required this.inventoryUnit,
    required this.tracking,
    required this.shelfLifeDays,
    required this.units,
    required this.codes,
    this.ownSale,
    this.ownPurchase,
    this.ownReceive,
    this.movedSince,
  });

  final String itemId;
  final int revision;
  final bool stockable;
  final bool purchasable;
  final bool sellable;
  final String inventoryUnit;

  /// `none`, `lot` or `expiry`.
  final String tracking;
  final int? shelfLifeDays;
  final List<StockUnitDraft> units;
  final List<StockCodeDraft> codes;

  /// #4546 -- the unit the item is sold, bought and received in by its own choice (null: it follows its group's, else none).
  final OwnUnit? ownSale;
  final OwnUnit? ownPurchase;
  final OwnUnit? ownReceive;

  /// When the stock of the item first moved; null while it never has.
  final DateTime? movedSince;

  /// Whether the stock has moved: the inventory unit and the tracking are then fixed on the item.
  bool get hasMovements => movedSince != null;

  /// These settings with the item on sale or not.
  StockItemConfig withSellable({required bool sellable}) => StockItemConfig(
    itemId: itemId, revision: revision, stockable: stockable, purchasable: purchasable, sellable: sellable,
    inventoryUnit: inventoryUnit, tracking: tracking, shelfLifeDays: shelfLifeDays, units: units, codes: codes,
    ownSale: ownSale, ownPurchase: ownPurchase, ownReceive: ownReceive, movedSince: movedSince,
  );

  /// These settings with [since] as the first movement of the stock, as a store that keeps the two apart reads them.
  StockItemConfig withMovedSince(DateTime? since) => StockItemConfig(
    itemId: itemId,
    revision: revision,
    stockable: stockable,
    purchasable: purchasable,
    sellable: sellable,
    inventoryUnit: inventoryUnit,
    tracking: tracking,
    shelfLifeDays: shelfLifeDays,
    units: units,
    codes: codes,
    ownSale: ownSale,
    ownPurchase: ownPurchase,
    ownReceive: ownReceive,
    movedSince: since,
  );

  /// #4546 -- the units the item states itself, as conversions: those that carry a factor (the others convert by its conversions or the general ones).
  List<StockUnitDraft> get ownUnitDrafts => [
    for (final o in [ownSale, ownPurchase, ownReceive])
      if (o != null && o.factorNum != null && o.factorDen != null)
        StockUnitDraft(unit: o.unit, factorNum: o.factorNum!, factorDen: o.factorDen!, priceCents: o.priceCents),
  ];

  /// The body of a save: the lists sent are the complete lists.
  Map<String, Object?> toSave() => {
    'stockable': stockable,
    'purchasable': purchasable,
    'sellable': sellable,
    'inventory_unit': inventoryUnit,
    'tracking': tracking,
    'shelf_life_days': shelfLifeDays,
    'units': [for (final u in units) u.toJson()],
    // a code of a variant is saved with the variants: here the server keeps every one of them
    'codes': [for (final c in codes) if (c.variantId == null) c.toJson()],
    'variant_codes': 'kept',
  };
}

/// #4812 -- what a place is, as the lists name it: the server's own places by their part, every other place of the
/// business ([unknown] for a kind this app does not know yet, shown by its title as a place of the business is).
enum StockPlacePart { supplier, customer, loss, opening, inTransit, unknown }

/// A place of the business, as read and as saved.
class StockPlaceConfig {
  const StockPlaceConfig({
    required this.id,
    required this.revision,
    required this.kind,
    required this.code,
    required this.name,
    required this.barcode,
    required this.parentId,
    required this.active,
    required this.virtual,
    this.receivesFromSuppliers = true,
    this.pickRole,
    this.standing,
    String? addressPath,
  }) : addressPath = addressPath ?? code;

  final String id;
  final int revision;
  final String kind;
  final String code;
  final String name;
  final String? barcode;
  final String? parentId;
  final bool active;

  /// A virtual place (supplier, customer, loss, opening) is the server's.
  final bool virtual;

  /// The place goods on their way between sites are in: a real place, but no address of a shelf.
  bool get inTransit => kind == 'in_transit';

  /// [kind] read as what the place is (#4812).
  StockPlacePart get placePart => switch (kind) {
    'supplier' => StockPlacePart.supplier,
    'customer' => StockPlacePart.customer,
    'loss' => StockPlacePart.loss,
    'opening' => StockPlacePart.opening,
    'in_transit' => StockPlacePart.inTransit,
    _ => StockPlacePart.unknown,
  };

  /// A place a person can put goods at and find them again: not the server's, not the road.
  bool get isAddressable => !virtual && !inTransit;

  /// A site only: whether goods are put away here from a supplier (false: by transfer only).
  final bool receivesFromSuppliers;

  /// A place below a site: `picking` (front of house) or `reserve` (overstock); null: not said.
  final String? pickRole;

  /// Where the place stands, as it says itself or as the nearest place around it says; null where none of them says it.
  final StockPlaceStanding? standing;

  /// Where the place itself says that it stands; null where it takes that from a place around it.
  StockPlaceStanding? get ownStanding => standing?.givenBy == id ? standing : null;

  /// This place, standing where [at] says.
  StockPlaceConfig standingAt(StockPlaceStanding? at) => StockPlaceConfig(
    id: id,
    revision: revision,
    kind: kind,
    code: code,
    name: name,
    barcode: barcode,
    parentId: parentId,
    active: active,
    virtual: virtual,
    receivesFromSuppliers: receivesFromSuppliers,
    pickRole: pickRole,
    standing: at,
    addressPath: addressPath,
  );

  /// The codes of the place and of everything above it, joined by [stockAddressJoint]: the
  /// server's composed address. The person reads it through [stockAddress].
  final String addressPath;

  factory StockPlaceConfig.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_locations');
    return StockPlaceConfig(
      id: r.string('id'),
      revision: r.integer('revision'),
      kind: r.string('kind'),
      code: r.string('code'),
      name: r.stringOr('name'),
      barcode: r.stringOrNull('barcode'),
      parentId: r.stringOrNull('parent_id'),
      active: r.boolOr('active', fallback: true),
      virtual: r.boolOr('virtual', fallback: false),
      receivesFromSuppliers: r.boolOr('receives_from_suppliers', fallback: true),
      pickRole: r.stringOrNull('pick_role'),
      standing: r.raw('standing') == null ? null : StockPlaceStanding.fromJson(r.raw('standing')),
      addressPath: r.stringOrNull('address_path'),
    );
  }
}

/// Where a storage place stands: a place of the floor plan, or a site. It moves no goods and gives no right.
class StockPlaceStanding {
  const StockPlaceStanding({required this.place, required this.names, required this.givenBy});

  /// The place of the plan or the site; null where it is not open to this member.
  final PlaceRef? place;

  /// The names from the site down to [place]; empty where it is not open to this member.
  final List<String> names;

  /// The id of the storage place that says so: the one that stands there, or one around it.
  final String givenBy;

  /// The names as one path.
  String get path => names.join(PlanPlaces.pathMark);

  /// One row of the server's answer.
  factory StockPlaceStanding.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_places_standing');
    final hidden = r.boolOr('hidden', fallback: false);
    return StockPlaceStanding(
      place: hidden ? null : (kind: r.string('kind'), id: r.string('id')),
      names: r.strings('names'),
      givenBy: r.string('given_by'),
    );
  }
}

/// What the server joins the codes of an address with (the unit separator); never shown.
const String stockAddressJoint = '\u001f';

/// The address of [place] as the person reads it: its codes from the site down, joined with
/// [separator] (the workspace setting `stock.address_separator`).
String stockAddress(StockPlaceConfig place, String separator) =>
    place.addressPath.split(stockAddressJoint).join(separator);

/// What a save of a place says: the place and its new revision.
typedef StockSaved = ({String id, int revision, bool replayed});

/// Why a save changed nothing.
sealed class StockConfigFailure implements Exception {
  const StockConfigFailure();
}

/// The revision read is not the one the server holds: read again.
final class StockConfigStale extends StockConfigFailure {
  const StockConfigStale();
}

/// The content is not valid: [field] (`units[0].factor_den`, `code`) and the
/// [reason] (`factorInvalid`, `codeDuplicate`, `locationCycle`, ...), read from
/// the server's wire name at the data boundary (#4402).
final class StockConfigRefused extends StockConfigFailure {
  const StockConfigRefused(this.field, this.reason, {this.quantity, this.unit, this.levels, this.holder, this.at});

  final String field;

  /// The line the refusal is about, where the server names one beside a [field] that is a whole list.
  final String? at;
  final StockRefusal reason;

  /// How much is in stock and in which unit, where that is why it was refused and the person may know it.
  final ExactQuantity? quantity;
  final String? unit;

  /// How many levels of components there may be, where the server says so.
  final int? levels;

  /// The item that has the code already, where the refusal is about one and names it.
  final StockCodeHolder? holder;

  @override
  String toString() => 'StockConfigRefused($field: ${reason.wire})';
}

/// The first movement fixed the unit and the tracking of this item.
final class StockConfigInUse extends StockConfigFailure {
  const StockConfigInUse();
}

/// Less is held than was asked: nothing moved (DKG03). [detail] is what the
/// server said it held, when it said.
/// #4363 -- a tag command refused for a reason of its own: `DKG22` the tag is bound elsewhere (detail: code,
/// owner), `DKG23` it was retired lately (detail: code, days), `DKG24` it is on a piece still in stock, `DKG04`
/// it is not a tag in force here.
final class StockTagRefused extends StockConfigFailure {
  const StockTagRefused(this.code, [this.detail = const {}]);

  final String code;
  final Map<String, Object?> detail;

  static const _ownerKey = 'owner';
  static const _unitKey = 'unit';
  static const _lineKey = 'line';

  /// What the tag is bound to, when the server said it (DKG22); empty otherwise.
  String get owner => '${detail[_ownerKey] ?? ''}';

  /// The line of the request the refusal is about, counted from 1, when the server named it.
  int? get line {
    final line = detail[_lineKey];
    return line is int ? line : null;
  }

  /// The place of the piece among the line's tags, when the server named it.
  int? get piece {
    final unit = detail[_unitKey];
    return unit is int ? unit : null;
  }

  @override
  String toString() => 'StockTagRefused($code)';
}

/// #4435 -- a handling unit command refused: `DKG27` the unit changed since it was read (detail: unit_id, state, location_id,
/// revision), `DKG28` its content does not fit (detail: reason, ...), `DKG29` its code is taken (detail: code).
final class StockUnitRefused extends StockConfigFailure {
  const StockUnitRefused(this.code, [this.detail = const {}]);

  final String code;
  final Map<String, Object?> detail;

  @override
  String toString() => 'StockUnitRefused($code)';
}

final class StockNotEnough extends StockConfigFailure {
  const StockNotEnough([this.detail = '']);

  final String detail;

  @override
  String toString() => 'StockNotEnough($detail)';
}
