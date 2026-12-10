// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4811 -- the goods a Demo till sale takes: the business's stock ledger, as the server's counter_receipt_finalize posts
// each goods line through the one stock path (1084). The till asks it before anything of the sale is written, so a line
// the store cannot serve refuses the whole sale, as the server rolls it back.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show LineTrack;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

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

  /// The index of the first line the selling place cannot serve, or null.
  int? shortLine(List<({String itemId, ExactQuantity quantity})> lines);

  /// Moves the goods of a finalized counter receipt [receiptId] out of the selling place, linked to it; answers the
  /// lots each line ([DemoCounterGoodsLine.n]) took.
  Future<Map<int, List<LineTrack>>> sellAtCounter(
    String receiptId,
    List<DemoCounterGoodsLine> lines,
  );
}
