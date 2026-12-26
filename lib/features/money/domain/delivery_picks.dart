// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lots and pieces a person names for a delivery before it is sent: which line a scanned code belongs to, and why one
// cannot leave. The server decides again; these rules say it at the field, while the goods are still in the hand.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import 'delivery_facts.dart';

/// What a scanned code names, as far as a delivery asks.
enum ScannedGoodsKind { unknown, item, lot, piece }

/// A scanned code, as the stock answers it.
class ScannedGoods {
  const ScannedGoods({
    required this.kind,
    required this.code,
    this.itemId,
    this.itemName = '',
    this.variantId,
    this.lotId,
    this.lot,
    this.expiresOn,
    this.places,
  });

  final ScannedGoodsKind kind;
  final String code;
  final String? itemId;
  final String itemName;
  final String? variantId;
  final String? lotId;
  final String? lot;
  final DateTime? expiresOn;

  /// Where it lies, code by place id; empty when it is no longer in stock, null when that is not known.
  final Map<String, String>? places;
}

/// Why a scanned code is not taken; [expired] is said by the server alone.
enum PickProblem { unknown, itemOnly, otherItem, twice, complete, needsPiece, gone, elsewhere, expired }

/// The server's words for refusing a pick that name the goods themselves; any other has the general words.
const pickProblemsOfServer = {
  'unknown': PickProblem.unknown,
  'other_item': PickProblem.otherItem,
  'twice': PickProblem.twice,
  'needs_piece': PickProblem.needsPiece,
  'gone': PickProblem.gone,
  'retired': PickProblem.gone,
  'elsewhere': PickProblem.elsewhere,
  'expired': PickProblem.expired,
};

/// A lot or a piece named for a line.
class DeliveryPick {
  const DeliveryPick({required this.lineId, required this.goods, required this.byPiece, this.quantity});

  final String lineId;
  final ScannedGoods goods;
  final bool byPiece;

  /// How much of a lot leaves; null for a piece, which is one.
  final ExactQuantity? quantity;

  /// What is the same goods whatever code named it.
  String get id => byPiece ? goods.code : goods.lotId!;

  /// This pick as deliver_goods_v1 reads it.
  Map<String, Object?> toJson() =>
      byPiece ? {'tag': goods.code} : {'lot_id': goods.lotId, 'quantity': (quantity ?? ExactQuantity.zero).text};
}

/// What a delivery says beyond its quantities; nothing said is the delivery of today from the usual place.
class DeliveryExtras {
  const DeliveryExtras({this.picks = const {}, this.day, this.placeId, this.unitCodes = const {}});

  final Map<String, List<DeliveryPick>> picks;

  /// The customer's code of each unit, by line and in their order.
  final Map<String, List<String>> unitCodes;
  final DateTime? day;
  final String? placeId;

  bool get isEmpty => picks.isEmpty && unitCodes.isEmpty && day == null && placeId == null;
}

/// What a scan did: it was taken for a line, refused, or fits several lines and the person says which.
sealed class ScanAnswer {
  const ScanAnswer();
}

final class ScanTaken extends ScanAnswer {
  const ScanTaken(this.pick);
  final DeliveryPick pick;
}

final class ScanRefused extends ScanAnswer {
  const ScanRefused(this.problem, this.goods);
  final PickProblem problem;
  final ScannedGoods goods;
}

final class ScanAsks extends ScanAnswer {
  const ScanAsks(this.goods, this.lineIds);
  final ScannedGoods goods;
  final List<String> lineIds;
}

/// The lots and pieces named so far.
class DeliveryPicks {
  final _picks = <DeliveryPick>[];

  /// Those of the line [lineId], in the order they were named.
  List<DeliveryPick> of(String lineId) => [for (final p in _picks) if (p.lineId == lineId) p];

  /// Takes [goods] for one of the tracked [lines]; [missing] is how many pieces a line still lacks (null: not limited),
  /// [placeId] the place the goods leave from, null while it is not known.
  ScanAnswer scan(
    ScannedGoods goods,
    Map<String, LineTracking> lines, {
    required int? Function(String lineId) missing,
    String? placeId,
  }) {
    ScanRefused no(PickProblem why) => ScanRefused(why, goods);
    if (goods.kind == ScannedGoodsKind.unknown || goods.itemId == null) return no(PickProblem.unknown);
    final fitting = {
      for (final MapEntry(:key, :value) in lines.entries)
        if (_fits(goods, value)) key: value,
    };
    if (fitting.isEmpty) return no(PickProblem.otherItem);
    final byPiece = fitting.values.first.byPiece;
    if (_unnamed(goods, byPiece: byPiece) case final why?) return no(why);
    if (_away(goods, placeId) case final why?) return no(why);
    final id = byPiece ? goods.code : goods.lotId;
    // a piece leaves once; a lot may serve two lines, each of them once
    final free = [
      for (final line in fitting.keys)
        if (!_picks.any((p) => p.id == id && (byPiece || p.lineId == line))) line,
    ];
    if (free.isEmpty) return no(PickProblem.twice);
    final open = [for (final line in free) if (missing(line) != 0) line];
    if (open.isEmpty) return no(PickProblem.complete);
    if (open.length > 1) return ScanAsks(goods, open);
    return ScanTaken(take(goods, open.single, byPiece: byPiece));
  }

  /// Whether [goods] may be named for a line tracked as [line]; the code of a lot does not say its variant, which the
  /// server compares.
  static bool _fits(ScannedGoods goods, LineTracking line) =>
      !line.named && line.itemId == goods.itemId && (goods.variantId == null || line.variantId == goods.variantId);

  /// Why [goods] name too little for a line kept piece by piece ([byPiece]) or by lots.
  static PickProblem? _unnamed(ScannedGoods goods, {required bool byPiece}) => switch (goods.kind) {
    ScannedGoodsKind.item => PickProblem.itemOnly,
    ScannedGoodsKind.lot when byPiece => PickProblem.needsPiece,
    _ when !byPiece && goods.lotId == null => PickProblem.itemOnly,
    _ => null,
  };

  /// Why [goods] cannot leave from the place [placeId]; nothing is said while it is not known where they lie.
  static PickProblem? _away(ScannedGoods goods, String? placeId) => switch (goods.places) {
    null => null,
    final places when places.isEmpty => PickProblem.gone,
    final places when placeId != null && !places.containsKey(placeId) => PickProblem.elsewhere,
    _ => null,
  };

  /// Names [goods] for the line [lineId]: the only one that fits, or the one the person said.
  DeliveryPick take(ScannedGoods goods, String lineId, {required bool byPiece}) {
    final pick = DeliveryPick(lineId: lineId, goods: goods, byPiece: byPiece);
    _picks.add(pick);
    return pick;
  }

  /// Takes [pick] back.
  void drop(DeliveryPick pick) => _picks.removeWhere((p) => p.lineId == pick.lineId && p.id == pick.id);

  /// Takes back, and answers, what does not lie in the place [placeId]; what lies at an unknown place stays.
  List<DeliveryPick> moveTo(String placeId) {
    return [
      for (final p in _picks)
        if (p.goods.places case final places? when !places.containsKey(placeId)) p,
    ]..forEach(drop);
  }
}
