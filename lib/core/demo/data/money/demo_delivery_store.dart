// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a delivery of the Demo reads of the stock and takes from it, as the server does: how an item is followed, the places
// that hold it, and the pieces and lots a person named -- refused, all of them, for the server's reasons.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_sold_parts.dart' show DemoSoldGoods, DemoSoldMovement;
import '../demo_stock_expiry.dart';
import '../demo_stock_ids.dart';
import '../demo_stock_ledger.dart';
import '../demo_stock_tags.dart';
import 'demo_deliveries_domain.dart';

/// A goods line of a document that sells an item: the item, the line's unit and variant, and the pieces it names itself.
typedef DemoDeliveryLine = ({String lineId, String itemId, String unit, String? variantId, List<String> named});

/// How an item is followed: its tracking and its tag mode; null for an item the Demo configures nowhere.
typedef DemoItemTracking = Future<({String tracking, String tagMode})?> Function(String itemId);

/// The refusal [code] of a delivery with its [facts], written as the server writes them.
PostgrestException demoDeliveryRefused(String code, [Map<String, Object?>? facts]) =>
    PostgrestException(message: 'refused', code: code, details: facts == null ? null : jsonEncode(facts));

/// The stock of one Demo business, as its deliveries see it.
class DemoDeliveryStore {
  DemoDeliveryStore(this._ledger, this._tags, this._expiry, this._tracking);

  final DemoStockLedger _ledger;
  final DemoStockTags _tags;
  final DemoStockExpiry _expiry;
  final DemoItemTracking _tracking;

  /// What left the stock on each line of a delivery, by the delivery.
  final Map<String, Map<String, DemoSoldGoods>> _gone = {};

  /// The delivery and the line the goods of [movementId] left on; null for goods that left otherwise.
  ({String deliveryId, String lineId, DemoSoldGoods goods})? saleOf(String movementId) {
    for (final MapEntry(key: delivery, value: lines) in _gone.entries) {
      for (final MapEntry(key: line, value: goods) in lines.entries) {
        if (goods.movements.any((m) => m.movementId == movementId)) {
          return (deliveryId: delivery, lineId: line, goods: goods);
        }
      }
    }
    return null;
  }

  /// The movement by which the goods of [movementId] first left the business.
  String firstLeft(String movementId) => _ledger.returns.firstLeft(movementId);

  /// The movements the goods of [deliveryId] left with.
  List<String> movementsOf(String deliveryId) => [
    for (final goods in (_gone[deliveryId] ?? const <String, DemoSoldGoods>{}).values)
      for (final m in goods.movements) m.movementId,
  ];

  /// How much of the movement [id] is back to be sent again.
  ExactQuantity againOfMovement(String id) => _ledger.againOf(id);

  /// How much of each of the [lines] of the delivery [deliveryId] came back to be sent again, in the line's unit.
  Map<String, ExactQuantity> againOf(String deliveryId, Map<String, ExactQuantity> lines) => {
    for (final MapEntry(key: line, value: goods) in (_gone[deliveryId] ?? const <String, DemoSoldGoods>{}).entries)
      if (lines[line] case final left?)
        if (_partOf(goods, left, (m) => _ledger.againOf(m.movementId)) case final again when !again.isZero) line: again,
  };

  /// How much of each of the [lines] of the delivery [deliveryId] came back since, in the line's unit: a line made of
  /// several items came back as far as each of them did. A line that moved nothing has nothing to bring back.
  Map<String, ExactQuantity> backOf(String deliveryId, Map<String, ExactQuantity> lines) => {
    for (final MapEntry(key: line, value: goods) in (_gone[deliveryId] ?? const <String, DemoSoldGoods>{}).entries)
      if (lines[line] case final left?) line: _partOf(goods, left, (m) => m.back + _ledger.reversedOf(m.movementId)),
  };

  /// The part of [left], the quantity of one line, that is back of its [goods], as [backOf] says of each movement.
  ExactQuantity _partOf(DemoSoldGoods goods, ExactQuantity left, ExactQuantity Function(DemoSoldMovement m) backOf) {
    final items = <(String, String?), (ExactQuantity, ExactQuantity)>{};
    for (final m in goods.movements) {
      final (gone, back) = items[(m.itemId, m.variantId)] ?? (ExactQuantity.zero, ExactQuantity.zero);
      items[(m.itemId, m.variantId)] = (gone + m.quantity, back + backOf(m));
    }
    ExactQuantity? least;
    for (final (gone, back) in items.values) {
      final part = back >= gone ? left : ExactQuantity.fromMicro(left.micro * back.micro ~/ gone.micro);
      if (least == null || part < least) least = part;
    }
    return least ?? ExactQuantity.zero;
  }

  /// Whether the credit note [creditId] takes goods off its invoice.
  bool creditTakes(String creditId) => _ledger.credits.takes(creditId);

  /// What the delivery of [lines] needs to know beside its [today], [since] and what was [delivered].
  Future<DeliveryFacts> facts(
    List<DemoDeliveryLine> lines, {
    required DateTime today,
    required DateTime? since,
    required Map<String, List<DeliveredGoods>> delivered,
  }) async {
    Set<String> heldAt(String place) => {
      for (final l in lines)
        if (_heldAt(l.itemId, place)) l.lineId,
    };
    final places = [
      for (final p in _ledger.sellingPlaces)
        DeliveryPlace(id: p.id, code: p.code, name: p.name, lineIds: heldAt(p.id)),
    ];
    final tracked = <String, LineTracking>{};
    for (final l in lines) {
      final how = await _tracking(l.itemId);
      if (how == null || how.tracking == 'none') continue;
      tracked[l.lineId] = LineTracking(
        itemId: l.itemId,
        variantId: l.variantId,
        byPiece: _byPiece(how),
        piecesPerUnit: _ledger.inInventoryUnit(l.itemId, l.unit, ExactQuantity.parse('1')),
        named: l.named.isNotEmpty,
      );
    }
    return DeliveryFacts(
      today: today,
      since: since,
      salePlace: places.where((p) => p.id == DemoStockPlace.main).firstOrNull,
      places: [for (final p in places) if (p.lineIds.isNotEmpty) p],
      lines: tracked,
      delivered: delivered,
    );
  }

  /// Takes the quantities [asked] of [lines] out for the delivery [deliveryId], as [extras] names them, and answers what left
  /// of each line. [causes] is what the movements are linked to. A refusal moves nothing.
  Future<Map<String, List<DeliveredGoods>>> take(
    String deliveryId,
    List<DemoDeliveryLine> lines,
    Map<String, ExactQuantity> asked, {
    required DeliveryExtras extras,
    required DateTime today,
    required Map<String, String> causes,
  }) async {
    final from = extras.placeId ?? DemoStockPlace.main;
    if (!_ledger.takesGoods(from)) throw demoDeliveryRefused(DkCode.dkj13, {'place': from});
    final run = _Taking(this, from, today);
    for (final (i, line) in lines.indexed) {
      await run.line(i + 1, line, asked[line.lineId]!, extras.picks[line.lineId] ?? const []);
    }
    final gone = _ledger.leave(from, [for (final p in run.parts) p.goods], causes, [
      for (final (i, l) in lines.indexed) (n: i + 1, itemId: l.itemId, quantity: run._inventory(l, asked[l.lineId]!)),
    ]);
    _gone[deliveryId] = {for (final (i, l) in lines.indexed) l.lineId: gone[i]};
    _tags.leave(run.pieces);
    final left = <String, List<DeliveredGoods>>{};
    for (final p in run.parts) {
      if (p.goods.revision != null) continue;
      (left[p.lineId] ??= []).add(DeliveredGoods(
        deliveryId: deliveryId,
        quantity: p.goods.quantity,
        lot: p.goods.lotCode,
        expiresOn: _expiryOf(p.goods.itemId, p.goods.lotCode),
        tag: p.tag,
        unit: _ledger.itemOf(p.goods.itemId)?.unit ?? '',
      ));
    }
    // an item made of others is handed over as itself, whatever left the stock for it
    for (final l in lines) {
      if (!run.parts.any((p) => p.lineId == l.lineId && p.goods.revision != null)) continue;
      left[l.lineId] = [
        DeliveredGoods(
          deliveryId: deliveryId,
          quantity: run._inventory(l, asked[l.lineId]!),
          unit: _ledger.itemOf(l.itemId)?.unit ?? '',
        ),
      ];
    }
    return left;
  }

  /// Whether something of [itemId] is at [place]: of an item made of others, something of each component.
  bool _heldAt(String itemId, String place) {
    final parts = _ledger.madeOf?.partsOf(itemId, ExactQuantity.parse('1'), _ledger.today);
    final items = parts == null ? [itemId] : [for (final p in parts.parts) p.itemId];
    return items.every((id) => _ledger.core.held(id, place) > ExactQuantity.zero);
  }

  /// Whether every piece is named when it leaves.
  static bool _byPiece(({String tracking, String tagMode}) how) =>
      how.tracking == 'serial' && how.tagMode == 'per_unit';

  /// The day the lot [code] of [itemId] expires; null where the Demo knows none.
  DateTime? _expiryOf(String itemId, String? code) => _expiry.expiresOn(itemId, code);
}

/// One delivery while its lines are checked, one after the other, before anything moves.
class _Taking {
  _Taking(this._store, this._from, this._today);

  final DemoDeliveryStore _store;
  final String _from;
  final DateTime _today;

  /// What leaves, with the line it leaves on and the code of its piece.
  final parts = <({String lineId, String? tag, DemoLeaving goods})>[];

  /// The pieces that leave, whichever line names them.
  final pieces = <String>{};

  /// Checks the [n]th line, [asked] of it, with what a person named for it.
  Future<void> line(int n, DemoDeliveryLine line, ExactQuantity asked, List<DeliveryPick> picks) async {
    final how = await _store._tracking(line.itemId);
    final byPiece = how != null && DemoDeliveryStore._byPiece(how);
    if (picks.isNotEmpty && (how == null || how.tracking == 'none')) throw _no(line, 1, 'untracked');
    if (picks.isNotEmpty && line.named.isNotEmpty) throw _no(line, 1, 'names_its_own');
    if (byPiece) {
      final codes = line.named.isEmpty ? [for (final p in picks) p.goods.code] : line.named;
      return _pieces(n, line, asked, codes, picks);
    }
    if (picks.isEmpty) return _byExpiry(n, line, _inventory(line, asked));
    return _lots(n, line, asked, picks);
  }

  /// The refusal of the [pick]th pick of [line], counted from one.
  static PostgrestException _no(DemoDeliveryLine line, int pick, String reason, {String? place}) =>
      demoDeliveryRefused(DkCode.dkj10, {'line_id': line.lineId, 'pick': pick, 'reason': reason, 'place': ?place});

  /// [quantity] of [line] in the unit its item is kept in.
  ExactQuantity _inventory(DemoDeliveryLine line, ExactQuantity quantity) =>
      _store._ledger.inInventoryUnit(line.itemId, line.unit, quantity) ?? quantity;

  /// Whether the lot [code] of the item of [line] is past its day.
  bool _expired(DemoDeliveryLine line, String? code) => _store._expiryOf(line.itemId, code)?.isBefore(_today) ?? false;

  /// Lets [quantity] of [line] leave, of the lot [lot] and as the piece [tag] where they are said.
  void _add(int n, DemoDeliveryLine line, ExactQuantity quantity, {({String id, String code})? lot, String? tag}) {
    parts.add((
      lineId: line.lineId,
      tag: tag,
      goods: (n: n, itemId: line.itemId, quantity: quantity, lotId: lot?.id, lotCode: lot?.code, revision: null),
    ));
  }

  /// Refuses what was [named] for [line] when it does not come to what is [needed].
  static void _complete(DemoDeliveryLine line, ExactQuantity named, ExactQuantity needed) {
    if (named == needed) return;
    throw demoDeliveryRefused(DkCode.dkj11, {'line_id': line.lineId, 'named': named.text, 'needed': needed.text});
  }

  /// The pieces under [codes] leave: each in stock at the place, once, of a lot that is not past its day.
  void _pieces(int n, DemoDeliveryLine line, ExactQuantity asked, List<String> codes, List<DeliveryPick> picks) {
    final one = ExactQuantity.parse('1');
    final mine = <String>{};
    // the Demo's pieces lie in the main store, and an item kept piece by piece has one lot there
    final lot = _store._ledger.core.lotsAt(line.itemId, DemoStockPlace.main).firstOrNull;
    for (final (i, said) in codes.indexed) {
      if (picks.isNotEmpty && !picks[i].byPiece) throw _no(line, i + 1, 'needs_piece');
      final code = DemoStockTags.normalise(said);
      final piece = _store._tags.pieceOf(code);
      final reason = switch (piece) {
        null => _store._tags.ownerOf(code) == null ? 'unknown' : 'not_a_piece',
        final p when p.itemId != line.itemId => 'other_item',
        final p when mine.contains(p.pieceId) => 'twice',
        final p when _store._tags.hasLeft(p.pieceId) || pieces.contains(p.pieceId) => 'gone',
        _ when _from != DemoStockPlace.main => 'elsewhere',
        _ when _expired(line, lot?.code) => 'expired',
        _ => null,
      };
      if (reason != null) throw _no(line, i + 1, reason, place: reason == 'elsewhere' ? 'MAIN' : null);
      mine.add(piece!.pieceId);
      _add(n, line, one, lot: lot == null ? null : (id: lot.id, code: lot.code), tag: code);
    }
    _complete(line, ExactQuantity.parse('${mine.length}'), _inventory(line, asked));
    pieces.addAll(mine);
  }

  /// The lots [picks] name leave, each with the quantity said for it.
  void _lots(int n, DemoDeliveryLine line, ExactQuantity asked, List<DeliveryPick> picks) {
    final lots = _store._ledger.lots;
    final seen = <String>{};
    var named = ExactQuantity.zero;
    for (final (i, pick) in picks.indexed) {
      final quantity = pick.quantity ?? ExactQuantity.zero;
      final lot = lots.where((l) => l.lotId == pick.goods.lotId).firstOrNull;
      final reason = switch (lot) {
        _ when pick.byPiece => 'no_pieces',
        null => 'unknown',
        final l when l.itemId != line.itemId => 'other_item',
        final l when !seen.add(l.lotId) => 'twice',
        _ when quantity.isZero || quantity.isNegative => 'malformed',
        final l when _expired(line, l.lotCode) => 'expired',
        _ => null,
      };
      if (reason != null) throw _no(line, i + 1, reason);
      named = named + quantity;
      _add(n, line, _inventory(line, quantity), lot: (id: lot!.lotId, code: lot.lotCode));
    }
    _complete(line, named, asked);
  }

  /// Nobody named a lot: the ledger says what leaves, the goods the lines before took counted. A plain item the place holds
  /// too little of keeps its rest, which the ledger refuses.
  void _byExpiry(int n, DemoDeliveryLine line, ExactQuantity needed) {
    final asked = (n: n, itemId: line.itemId, quantity: needed);
    final chosen = _store._ledger.choose(_from, asked, [for (final p in parts) p.goods]);
    if (chosen.refusal case final refusal?) throw refusal;
    for (final g in chosen.goods) {
      parts.add((lineId: line.lineId, tag: null, goods: g));
    }
    if (!chosen.left.isZero) _add(n, line, chosen.left);
  }
}
