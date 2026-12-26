// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's items are made of, in memory, with the server's rules: who may read and save, one revision after the
// other, no item inside itself, no service, no component without a conversion, no composition over stock of its own. How
// many levels there may be is known to the server alone, so the Demo sets no limit. Nothing leaves the process.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/stock/domain/item_composition.dart';
import '../../../features/stock/domain/stock_variants.dart';
import '../../../features/stock/domain/unit_conversions.dart';
import '../../codes/dk_code.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_domain.dart';
import 'demo_stock_ledger.dart';
import 'demo_workspace_domain.dart';

/// An exact fraction: quantities are taken apart over several levels and only then compared with the stock.
typedef _Fraction = (BigInt num, BigInt den);

/// The millionths of a whole, in which a quantity counts.
final BigInt _million = BigInt.from(10).pow(exactQuantityScale);

/// An item, or one of its variants.
typedef _Goods = (String itemId, String? variantId);

/// The compositions of one Demo business.
class DemoItemCompositions implements ItemCompositions {
  DemoItemCompositions(this._ledger, this._config, this._conversions, {required this.permissions, required this.isOn}) {
    _saved[(DemoStockLedger.coffeeSetId, null)] = [
      ItemComposition(
        variantId: null,
        revision: 1,
        parts: [
          for (final (id, quantity, unit, waste) in const [
            ('demo-item-mugs', '2', 'piece', '0'),
            ('demo-item-beans', '0.25', 'kg', '2'),
          ])
            CompositionPart(
              itemId: id,
              itemName: '',
              quantity: ExactQuantity.parse(quantity),
              unit: unit,
              wastePercent: ExactQuantity.parse(waste),
            ),
        ],
      ),
    ];
  }

  final DemoStockLedger _ledger;
  final DemoStockConfigCommands _config;
  final List<UnitConversion> Function() _conversions;

  /// What the person looking may do now.
  final Set<WorkspacePermission> Function() permissions;

  /// Whether the function is switched on in the business.
  final bool Function() isOn;

  /// Every revision of each item and variant, the newest last.
  final Map<_Goods, List<ItemComposition>> _saved = {};
  final Map<String, (String digest, int revision)> _answers = {};

  /// Refuses whoever may not see or [write] a composition, then a function that is switched off, as the server does.
  void _actor({required bool write}) {
    final held = permissions();
    final may = held.contains(WorkspacePermission.manageServices) ||
        held.contains(WorkspacePermission.manageStock) ||
        (!write && held.contains(WorkspacePermission.viewStock));
    if (!may) throw const PostgrestException(message: 'not allowed: what an item is made of', code: DkCode.dkn01);
    if (!isOn()) throw const PostgrestException(message: 'the function is switched off', code: DkCode.dkg01);
  }

  @override
  Future<List<ItemComposition>> compositions(String workspaceId, String itemId) async {
    _actor(write: false);
    final held = permissions();
    final sees = held.contains(WorkspacePermission.viewStock) || held.contains(WorkspacePermission.manageStock);
    final mine = [for (final e in _saved.entries) if (e.key.$1 == itemId) e.value.last]
      ..sort((a, b) => (a.variantId ?? '').compareTo(b.variantId ?? ''));
    return [
      for (final c in mine)
        ItemComposition(
          variantId: c.variantId,
          revision: c.revision,
          parts: [for (final p in c.parts) await _named(workspaceId, p)],
          enoughSaid: sees && c.parts.isNotEmpty,
          enoughFor: sees && c.parts.isNotEmpty ? await _enoughFor(workspaceId, (itemId, c.variantId)) : null,
        ),
    ];
  }

  @override
  Future<int> save(
    String workspaceId, {
    required String itemId,
    required String? variantId,
    required int expectedRevision,
    required String requestId,
    required List<CompositionPartDraft> parts,
  }) async {
    _actor(write: true);
    final digest = jsonEncode([itemId, variantId, expectedRevision, [for (final p in parts) p.toJson()]]);
    if (_answers[requestId] case (final first, final revision)?) {
      if (first == digest) return revision;
      throw const PostgrestException(
        message: 'this request id was already used for a different request',
        code: DkCode.dkg07,
      );
    }
    final item = await _config.item(workspaceId, itemId);
    if (item == null) throw const PostgrestException(message: 'not an item of this business', code: DkCode.dkg04);
    if (!item.stockable) throw const StockConfigRefused('item_id', StockRefusal.itemNotStocked);
    if (variantId != null && !(await _config.variants(workspaceId, itemId)).any((v) => v.id == variantId)) {
      throw const StockConfigRefused('variant_id', StockRefusal.variantUnknown);
    }
    final key = (itemId, variantId);
    final last = _saved[key]?.last;
    if ((last?.revision ?? 0) != expectedRevision) throw const StockConfigStale();
    if (parts.isEmpty) {
      if (last == null || last.parts.isEmpty) throw const StockConfigRefused('parts', StockRefusal.malformed);
    } else {
      final seen = <_Goods>{};
      for (final (n, p) in parts.indexed) {
        await _check(workspaceId, itemId, n, p);
        if (!seen.add((p.itemId!, p.variantId))) {
          throw StockConfigRefused('parts[$n].item_id', StockRefusal.compositionTwice);
        }
      }
      final held = await _heldOf(workspaceId, itemId, variantId, everyVariant: variantId == null);
      if (held != ExactQuantity.zero) {
        final sees = permissions().any(const {WorkspacePermission.viewStock, WorkspacePermission.manageStock}.contains);
        throw StockConfigRefused(
          'item_id',
          StockRefusal.compositionHasStock,
          quantity: sees ? held : null,
          unit: item.inventoryUnit,
        );
      }
    }
    final revision = expectedRevision + 1;
    (_saved[key] ??= []).add(
      ItemComposition(
        variantId: variantId,
        revision: revision,
        parts: [
          for (final p in parts)
            CompositionPart(
              itemId: p.itemId!,
              itemName: '',
              variantId: p.variantId,
              quantity: p.quantity!,
              unit: p.unit.isEmpty ? (await _config.item(workspaceId, p.itemId!))!.inventoryUnit : p.unit,
              wastePercent: p.wastePercent ?? ExactQuantity.zero,
            ),
        ],
      ),
    );
    _answers[requestId] = (digest, revision);
    return revision;
  }

  /// Refuses the component [p], number [n] of what is saved for [itemId], unless it can be one.
  Future<void> _check(String workspaceId, String itemId, int n, CompositionPartDraft p) async {
    Never refuse(String field, StockRefusal reason) => throw StockConfigRefused('parts[$n].$field', reason);
    final id = p.itemId;
    final part = id == null ? null : await _config.item(workspaceId, id);
    if (part == null) refuse('item_id', StockRefusal.itemForeign);
    if (!part.stockable) refuse('item_id', StockRefusal.compositionService);
    if (_reaches(id!, itemId, {})) refuse('item_id', StockRefusal.compositionInsideItself);
    final variants = await _config.variants(workspaceId, id);
    if (p.variantId == null) {
      if (variants.any((v) => v.active)) refuse('variant_id', StockRefusal.variantRequired);
    } else if (!variants.any((v) => v.id == p.variantId)) {
      refuse('variant_id', StockRefusal.variantUnknown);
    }
    final quantity = p.quantity;
    if (quantity == null || quantity <= ExactQuantity.zero) refuse('quantity', StockRefusal.compositionQuantity);
    final waste = p.wastePercent ?? ExactQuantity.zero;
    if (waste < ExactQuantity.zero || waste >= ExactQuantity.parse('100')) {
      refuse('waste_percent', StockRefusal.compositionWaste);
    }
    if (_factor(part, p.unit) == null) refuse('unit', StockRefusal.compositionUnitFactor);
  }

  /// Whether [component], or anything it is made of in any of its variants, is [itemId].
  bool _reaches(String component, String itemId, Set<String> seen) {
    if (component == itemId) return true;
    if (!seen.add(component)) return false;
    return _saved.entries.any(
      (e) => e.key.$1 == component && e.value.last.parts.any((p) => _reaches(p.itemId, itemId, seen)),
    );
  }

  /// What one [unit] of [item] is in its inventory unit; null without a conversion.
  ({int num, int den})? _factor(StockItemConfig item, String unit) => unitFactor(
    from: unit.isEmpty ? item.inventoryUnit : unit,
    to: item.inventoryUnit,
    inventoryUnit: item.inventoryUnit,
    itemUnits: [...item.units, ...item.ownUnitDrafts],
    general: _conversions(),
  );

  /// The component with the names it has today.
  Future<CompositionPart> _named(String workspaceId, CompositionPart p) async {
    final variants = p.variantId == null ? const <StockVariant>[] : await _config.variants(workspaceId, p.itemId);
    return CompositionPart(
      itemId: p.itemId,
      itemName: _ledger.itemList.where((i) => i.id == p.itemId).firstOrNull?.name ?? p.itemId,
      variantId: p.variantId,
      variantLabel: variants.where((v) => v.id == p.variantId).firstOrNull?.label,
      quantity: p.quantity,
      unit: p.unit,
      wastePercent: p.wastePercent,
    );
  }

  /// What is in the real places of an item: of [variantId], or of [everyVariant].
  Future<ExactQuantity> _heldOf(
    String workspaceId,
    String itemId,
    String? variantId, {
    bool everyVariant = false,
  }) async {
    final places = await _ledger.placeConfigs();
    var held = ExactQuantity.zero;
    for (final row in await _ledger.onHand(itemId: itemId)) {
      if (places[row.locationId]?.virtual ?? false) continue;
      if (everyVariant || row.variantId == variantId) held += row.quantity;
    }
    return held;
  }

  /// The parts [goods] is made of now: the variant's own, else the item's; none for an ordinary item.
  List<CompositionPart> _inUse(_Goods goods) {
    final own = _saved[goods]?.last.parts ?? const []; // empty-ok: nothing was saved for it
    return own.isNotEmpty ? own : _saved[(goods.$1, null)]?.last.parts ?? const []; // empty-ok: an ordinary item
  }

  /// Adds to [out] the goods with stock in [quantity] of [goods]; false when a unit has no conversion any more.
  Future<bool> _takeApart(String workspaceId, _Goods goods, _Fraction quantity, Map<_Goods, _Fraction> out) async {
    final parts = _inUse(goods);
    if (parts.isEmpty) {
      final (n, d) = out[goods] ?? (BigInt.zero, BigInt.one);
      out[goods] = (n * quantity.$2 + quantity.$1 * d, d * quantity.$2);
      return true;
    }
    for (final p in parts) {
      final item = await _config.item(workspaceId, p.itemId);
      final factor = item == null ? null : _factor(item, p.unit);
      if (factor == null) return false;
      final each = (
        quantity.$1 * p.quantity.micro * BigInt.from(factor.num) * (BigInt.from(100) * _million + p.wastePercent.micro),
        quantity.$2 * _million * BigInt.from(factor.den) * BigInt.from(100) * _million,
      );
      if (!await _takeApart(workspaceId, (p.itemId, p.variantId), each, out)) return false;
    }
    return true;
  }

  /// The largest number of [goods] whose parts, each rounded to six decimals, are in stock.
  Future<int?> _enoughFor(String workspaceId, _Goods goods) async {
    final needs = <_Goods, _Fraction>{};
    if (!await _takeApart(workspaceId, goods, (BigInt.one, BigInt.one), needs)) return null;
    BigInt? enough;
    for (final MapEntry(key: (item, variant), value: (num, den)) in needs.entries) {
      final held = (await _heldOf(workspaceId, item, variant)).micro;
      final whole = held.isNegative ? BigInt.zero : held * den ~/ (num * _million);
      final next = ((whole + BigInt.one) * num * _million * BigInt.two + den) ~/ (den * BigInt.two);
      final possible = next <= held ? whole + BigInt.one : whole;
      if (enough == null || possible < enough) enough = possible;
    }
    return enough?.toInt() ?? 0;
  }
}
