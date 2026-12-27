// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4170 (B) -- the Demo's stock commands, behind the same port as the
// server's and on the Demo's ONE ledger: a transfer inside a site is one step;
// between sites goods are loaded onto the road (the in-transit place) and
// received, all or in part, onto a place of the destination site; goods are
// taken out for use or as a loss. What a command refuses, it refuses whole and
// moves nothing: less than asked on hand (named), a place of the wrong site, a
// quantity that is not above zero, more received than was loaded. A retried
// request id answers what it answered. Nothing leaves the process.
import 'package:deskilo/features/stock/domain/stock_ledger.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../text/collation.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_domain.dart';
import 'demo_stock_ledger.dart';
import 'demo_stock_tags.dart';

/// The in-memory stock commands of the reference business: the rules are the domain ledger's (#4403).
class DemoStockOperations implements StockOperations {
  DemoStockOperations(this._ledger, {required this.config, required this.tags, required this.mayOpen});

  final DemoStockLedger _ledger;

  /// The items and variants of the business, and the tags of its pieces.
  final DemoStockConfigCommands config;
  final DemoStockTags tags;

  /// Whether the person at the screen may enter the opening stock.
  final bool Function() mayOpen;

  StockLedger get _core => _ledger.core;

  /// Another business keeps no ledger here: its request is refused as malformed.
  void _check(String workspaceId) {
    if (!_ledger.mine(workspaceId)) throw const StockConfigRefused('request', StockRefusal.malformed);
  }

  @override
  Future<List<StockTransfer>> openTransfers(String workspaceId) async =>
      _ledger.mine(workspaceId) ? _ledger.openTransfers : const [];

  @override
  Future<StockCommandResult> transfer(String workspaceId, List<StockLineDraft> lines, String requestId) async =>
      _core.once(requestId, () {
        _check(workspaceId);
        final moved = _core.transferInSite(lines);
        return (requestId: requestId, movements: moved.length, transferId: null, status: null);
      });

  @override
  Future<StockCommandResult> load(String workspaceId, String toLocationId, List<StockLineDraft> lines, String requestId) async =>
      _core.once(requestId, () {
        _check(workspaceId);
        final t = _core.load(toLocationId, lines);
        return (requestId: requestId, movements: lines.length, transferId: t.id, status: t.status);
      });

  @override
  Future<StockCommandResult> receive(String workspaceId, String transferId, List<StockReceiveDraft> lines, String requestId) async =>
      _core.once(requestId, () {
        _check(workspaceId);
        final (:transfer, :movements) = _core.receive(transferId, lines);
        return (requestId: requestId, movements: movements, transferId: transfer.id, status: transfer.status);
      });

  @override
  Future<StockCommandResult> takeOut(String workspaceId, StockTakeOutReason reason, List<StockLineDraft> lines, String requestId, {StockLoss? loss}) async =>
      _core.once(requestId, () {
        _check(workspaceId);
        // the loss command's own rule (stock_loss_v2): a loss says why, and its note has a length
        if (reason == StockTakeOutReason.loss) {
          switch (checkStockLoss(loss?.cause, loss?.note ?? '')) {
            case StockLossProblem.causeMissing:
              throw const StockConfigRefused('cause', StockRefusal.required);
            case StockLossProblem.noteTooLong:
              throw const StockConfigRefused('note', StockRefusal.tooLong);
            case null:
          }
        }
        final moved = _core.takeOut(reason, lines, loss: loss);
        return (requestId: requestId, movements: moved.length, transferId: null, status: null);
      });

  /// What stock_never_moved_v1 answers: an item, or one variant of it, without a movement. An item made of others
  /// has no stock of its own and is left out.
  @override
  Future<List<StockNeverMoved>> neverMoved(String workspaceId) async {
    if (!_ledger.mine(workspaceId)) return const [];
    final items = [..._ledger.itemList]..sort((a, b) => compareNames(a.name, b.name));
    final moved = {for (final m in _ledger.movements) (m.itemId, m.variantId)};
    return [
      for (final item in items)
        if (!_ledger.isComposed(item.id) && ((await config.item(workspaceId, item.id))?.stockable ?? false))
          for (final v in await _kinds(workspaceId, item.id))
            if (!moved.any((m) => m.$1 == item.id && (v.id == null || m.$2 == null || m.$2 == v.id)))
              (itemId: item.id, variantId: v.id, variantLabel: v.label),
    ];
  }

  /// The active variants of an item, or the item itself when it has none.
  Future<List<({String? id, String? label})>> _kinds(String workspaceId, String itemId) async {
    final variants = [
      for (final v in await config.variants(workspaceId, itemId))
        if (v.active) (id: v.id, label: v.label),
    ];
    return variants.isEmpty ? const [(id: null, label: null)] : variants;
  }

  /// The opening stock as stock_move_v1 books it: refused whole without the two rights, for a place that holds no
  /// goods, a cost below zero, a variant or the pieces not named.
  @override
  Future<StockCommandResult> openStock(
    String workspaceId,
    List<StockOpeningLine> lines,
    String requestId, {
    required String openingPlaceId,
  }) async {
    if (!mayOpen()) {
      throw const PostgrestException(
        message: 'an opening is made by someone who may approve adjustments',
        code: DkCode.dkn01,
      );
    }
    final modes = [for (final l in lines) await tags.tagModeOf?.call(l.itemId)];
    final kinds = [for (final l in lines) await _kinds(workspaceId, l.itemId)];
    return _core.once(requestId, () {
      _check(workspaceId);
      if (lines.isEmpty || lines.length > 200) throw const StockConfigRefused('request', StockRefusal.malformed);
      final asked = [for (final (i, l) in lines.indexed) _opening(i, l, openingPlaceId, kinds[i], modes[i])];
      for (final (i, p) in asked.indexed) {
        _core.book(p);
        _keepCost(p, lines[i].totalCostMinor);
        if (lines[i].tags.isNotEmpty) tags.addPieces(p.item.id, lines[i].tags, allocation: i);
      }
      return (requestId: requestId, movements: asked.length, transferId: null, status: null);
    });
  }

  /// Line [i] of an opening as the movement it books, or its refusal.
  StockPost _opening(int i, StockOpeningLine l, String from, List<({String? id, String? label})> kinds, String? mode) {
    final item = _core.itemOf(l.itemId);
    if (item == null) throw StockConfigRefused('lines[$i].item_id', StockRefusal.itemForeign);
    if (!_core.isReal(l.toLocationId)) throw StockConfigRefused('lines[$i]', StockRefusal.locationForeign);
    if (_core.places[from]?.kind != 'opening') throw StockConfigRefused('lines[$i]', StockRefusal.reasonPlaces);
    _core.refuseComposed(item.id);
    final entered = StockLedger.quantityOf(l.quantity, 'lines[$i].quantity');
    final quantity = _core.toInventory(item, entered, l.unit, i);
    if (!kinds.any((k) => k.id == l.variantId)) {
      throw StockConfigRefused('lines[$i].variant_id', StockRefusal.variantRequired);
    }
    if ((l.totalCostMinor ?? 0) < 0) throw StockConfigRefused('lines[$i].new_lot', StockRefusal.costInvalid);
    if (mode != 'per_unit') {
      if (l.tags.isNotEmpty) throw const StockConfigRefused('units', StockRefusal.unitsNotTracked);
    } else {
      if (quantity != ExactQuantity.parse('${l.tags.length}')) throw StockTagRefused(DkCode.dkg25, {'line': i + 1});
      tags.addPieces(item.id, l.tags, allocation: i, check: true);
    }
    final coded = (l.lotCode ?? '').isNotEmpty;
    return StockPost(
      item: item,
      quantity: quantity,
      from: from,
      to: l.toLocationId,
      reason: 'opening',
      lotId: coded ? 'demo-lot-opening-${item.id}-${l.lotCode}' : null,
      lotCode: coded ? l.lotCode : null,
      variantId: l.variantId,
      entered: entered,
      enteredUnit: l.unit,
    );
  }

  /// Books the opening [opened] back to where the goods came from, and takes [totalMinor], what it cost, off the item.
  /// The movement it answers stands beside the opening: nothing is deleted.
  StockMovementRow takeOpeningBack(StockMovementRow opened, int? totalMinor) {
    final back = _core.post(
      StockPost(
        item: _core.itemOf(opened.itemId)!,
        quantity: opened.quantity,
        from: opened.toLocationId,
        to: opened.fromLocationId,
        reason: 'opening',
        lotId: opened.lotId,
        lotCode: opened.lotCode,
        variantId: opened.variantId,
      ),
    );
    final cost = _ledger.openingCosts[opened.itemId];
    if (cost != null) {
      final left = cost.quantity - opened.quantity;
      final total = cost.totalMinor;
      if (left.isZero) {
        _ledger.openingCosts.remove(opened.itemId);
      } else {
        _ledger.openingCosts[opened.itemId] = (
          quantity: left,
          totalMinor: total == null || totalMinor == null ? null : total - totalMinor,
        );
      }
    }
    return back;
  }

  /// Keeps what [p] cost beside what its item was opened with before; one unknown part leaves the whole unknown.
  void _keepCost(StockPost p, int? totalMinor) {
    final before = _ledger.openingCosts[p.item.id];
    _ledger.openingCosts[p.item.id] = (
      quantity: (before?.quantity ?? ExactQuantity.zero) + p.quantity,
      totalMinor: before == null
          ? totalMinor
          : before.totalMinor == null || totalMinor == null
          ? null
          : before.totalMinor! + totalMinor,
    );
  }

  @override
  Future<StockProposal> proposal(
    String workspaceId, {
    required String itemId,
    required String locationId,
    required String quantity,
    String? variantId,
  }) async {
    final asked = ExactQuantity.parse(quantity);
    final held = _ledger.balance(itemId, locationId);
    final take = held < asked ? held : asked;
    return StockProposal(
      lots: held.isZero
          ? const []
          : [
              StockLotProposal(
                lotId: null,
                lotCode: null,
                expiresOn: null,
                expired: false,
                available: held,
                take: take,
              ),
            ],
      short: asked - take,
    );
  }
}
