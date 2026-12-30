// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4811 -- the goods a Demo till sale takes: the business's stock ledger, as the server's counter_receipt_finalize posts
// each goods line through the one stock path (1084). The till asks it before anything of the sale is written, so a line
// the store cannot serve refuses the whole sale, as the server rolls it back.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show LineTrack;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../codes/dk_code.dart';
import '../demo_sold_parts.dart';
import '../demo_till_lots.dart' show demoTracedLots;
import '../demo_till_parts.dart' show demoTillRefused;
import 'demo_till_domain.dart';

typedef DemoCounterGoodsLine = ({int n, String itemId, ExactQuantity quantity});

abstract interface class DemoCounterGoods {
  /// Whether the ledger is the business [workspaceId]'s own.
  bool mine(String workspaceId);

  /// Whether [itemId] is an item the ledger keeps.
  bool sells(String itemId);

  /// [quantity] counted in [unit] as the item's inventory unit, or null when no conversion is defined.
  ExactQuantity? inInventoryUnit(
    String itemId,
    String unit,
    ExactQuantity quantity,
  );

  /// The first line the selling place cannot serve, with the refusal that names a short component, or null.
  DemoShortLine? shortLine(List<({String itemId, ExactQuantity quantity})> lines, {bool atTill = false});

  /// The goods of the line numbered [line] of the receipt [receiptId] come back on the correction [correctionId]:
  /// [quantity] of it in [unit].
  void takeBackAtCounter(
    String receiptId,
    String correctionId, {
    required int line,
    required ExactQuantity quantity,
    required String unit,
  });

  /// Moves the goods of a finalized counter receipt [receiptId] out of the selling place, linked to it; answers the
  /// lots each line ([DemoCounterGoodsLine.n]) took.
  Future<Map<int, List<LineTrack>>> sellAtCounter(
    String receiptId,
    List<DemoCounterGoodsLine> lines,
  );
}

/// The goods lines of a sale in [workspaceId] the ledger [goods] serves, each in its item's inventory unit; throws DKL07
/// when the selling place cannot serve one of them, before anything of the sale is written. A returned line and a
/// deposit line (the container's charge: the Demo keeps no stock of its deposit bottles) take nothing.
List<DemoCounterGoodsLine> demoCounterGoodsLines(
  DemoCounterGoods? goods,
  String workspaceId,
  List<TillLine> lines,
) {
  if (goods == null || !goods.mine(workspaceId)) return const [];
  final out = _kept(goods, lines);
  final short = out.isEmpty
      ? null
      : goods.shortLine([for (final g in out) (itemId: g.itemId, quantity: g.quantity)], atTill: true);
  if (short != null) {
    if (short.component case final refusal?) throw refusal;
    throw demoTillRefused(
      DkCode.dkl07,
      'not enough at the selling place',
      reason: 'not_enough',
    );
  }
  return out;
}

/// The lines of [lines] the ledger [goods] keeps, each in its item's inventory unit.
List<DemoCounterGoodsLine> _kept(DemoCounterGoods goods, List<TillLine> lines) => [
    for (final (i, l) in lines.indexed)
      if (!l.returned && l.depositFor == null && goods.sells(l.itemId))
        (
          n: i + 1,
          itemId: l.itemId,
          quantity:
              goods.inInventoryUnit(
                l.itemId,
                l.unit,
                ExactQuantity.parse(l.quantity),
              ) ??
              ExactQuantity.parse(l.quantity),
        ),
];

/// The goods lines of a sale a card already paid: what is there leaves ([goods]), and the rest of each line is written
/// down to be counted ([short]). It refuses nothing.
({List<DemoCounterGoodsLine> goods, List<DemoCounterGoodsLine> short}) demoCounterGoodsPaid(
  DemoCounterGoods? goods,
  String workspaceId,
  List<TillLine> lines,
) {
  if (goods == null || !goods.mine(workspaceId)) return (goods: const [], short: const []);
  final leaves = <DemoCounterGoodsLine>[], short = <DemoCounterGoodsLine>[];
  bool serves(List<DemoCounterGoodsLine> asked) =>
      goods.shortLine([for (final g in asked) (itemId: g.itemId, quantity: g.quantity)], atTill: true) == null;
  for (final line in _kept(goods, lines)) {
    if (serves([...leaves, line])) {
      leaves.add(line);
      continue;
    }
    // the most whole units still there, found by halving
    var there = 0, beyond = (line.quantity.micro ~/ ExactQuantity.parse('1').micro).toInt() + 1;
    while (beyond - there > 1) {
      final half = (there + beyond) ~/ 2;
      final tried = (n: line.n, itemId: line.itemId, quantity: ExactQuantity.parse('$half'));
      serves([...leaves, tried]) ? there = half : beyond = half;
    }
    final held = ExactQuantity.parse('$there');
    if (there > 0) leaves.add((n: line.n, itemId: line.itemId, quantity: held));
    short.add((n: line.n, itemId: line.itemId, quantity: line.quantity - held));
  }
  return (goods: leaves, short: short);
}

/// The traced lines of a sale: a line the ledger served ([fromStock]) names the lots it took ([took]; none for loose
/// stock) and its pieces; any other names its chosen lot, or the Demo's traced lot of its item, and its pieces.
List<TillSoldLine> demoTracedSold(
  List<TillLine> lines,
  List<DemoCounterGoodsLine> fromStock,
  Map<int, List<LineTrack>> took,
) {
  final served = {for (final g in fromStock) g.n};
  return [
    for (final (i, l) in lines.indexed)
      if (served.contains(i + 1)) ...[
        if ((took[i + 1] ?? const <LineTrack>[]).isNotEmpty ||
            l.pieces.isNotEmpty)
          TillSoldLine(
            lineNo: i + 1,
            tracks: [
              for (final t in took[i + 1] ?? const <LineTrack>[])
                TillTrack(kind: 'lot', code: t.code, quantity: t.quantity),
              for (final tag in [...l.pieces]..sort())
                TillTrack(kind: 'piece', code: tag),
            ],
          ),
      ] else if (l.lot?.code ?? demoTracedLots[l.itemId] case final lot?)
        TillSoldLine(
          lineNo: i + 1,
          tracks: [
            TillTrack(kind: 'lot', code: lot, quantity: l.quantity),
            for (final tag in [...l.pieces]..sort())
              TillTrack(kind: 'piece', code: tag),
          ],
        ),
  ];
}
