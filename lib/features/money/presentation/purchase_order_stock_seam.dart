// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4171 (B) -- the seam between the order pane and the stock. Receiving into
// stock belongs to the stock feature; the pane (money) only asks this seam for
// what it adds -- what is in stock of each line, the put-away of what remains, and the
// "also put away" part of the delivery form -- and shows nothing when nothing
// is wired. The composition root (lib/app) wires the stock's own
// implementation, so money never imports the stock.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/purchase_order.dart';
import '../domain/purchase_order_receipt.dart';

/// What the stock adds to the order pane.
abstract interface class PurchaseOrderStockSeam {
  /// What is in stock of [order]; null for an order that brought nothing yet to say, or when the goods ledger is off or
  /// the reader may not read the stock. [canWrite]: the reader may record deliveries, so the put-away of what remains is
  /// offered to one who also manages the stock.
  OrderGoods? orderGoods(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required PurchaseOrder order,
    required bool canWrite,
  });

  /// The goods put away against a document [id] of [kind] (`order` or `bill`), for a reader of
  /// the stock; null when the goods ledger is off or the reader may not read the stock.
  Widget? goodsOfDocument(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required String kind,
    required String id,
  });

  /// The "also put away" part of the delivery form, read before the form
  /// opens; null when it is not offered or the stock side could not be read.
  Future<ReceiptPutAway?> receiptPutAway(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required PurchaseOrder order,
  });
}

/// What the stock says of an order, for the table of its lines and for the place under it.
class OrderGoods {
  const OrderGoods({required this.below, this.cells});

  /// What is in stock of each line, by its number; null while it is not read: the table then has no such column.
  final Map<int, Widget>? cells;

  /// What stands under the table: a read that runs or failed, that nothing is in stock, the put-away of what remains.
  final List<Widget> below;
}

/// A delivery being recorded: its day, what each line brought, its note and
/// the request id that makes a retry answer once.
class ReceiptDelivery {
  const ReceiptDelivery({
    required this.receivedOn,
    required this.delivered,
    required this.note,
    required this.requestId,
    this.rejected = const {},
  });

  final DateTime receivedOn;
  /// What each line accepted, exactly (#4963).
  final Map<int, ExactQuantity> delivered;

  /// What each line rejected, with why: recorded with the delivery, never put away (#4968).
  final Map<int, ReceiptRejection> rejected;
  final String note;
  final String requestId;
}

/// The put-away that travels with a delivery being recorded.
abstract interface class ReceiptPutAway {
  /// The switch "goods into stock" and what belongs to the whole delivery; [linesOpen]: the lines stand open under it,
  /// [locked]: the delivery may be saved already, so the choice can no longer be changed.
  List<Widget> buildSwitch(BuildContext context, VoidCallback refresh, {required bool linesOpen, required bool locked});

  /// What the stock adds under the delivered line [lineNo].
  List<Widget> buildLine(BuildContext context, int lineNo, VoidCallback refresh);

  /// Whether a line needs an entry before it can be put away (a lot, an expiry), so the lines are open from the start.
  bool get opensLines;

  /// What the usual delivery does with the goods, for the sentence the form opens with; null: nothing goes into stock.
  String? usual(AppLocalizations l10n);

  /// Whether the last answer was lost, so the delivery and its put-away may be saved.
  bool get mayBeSaved;

  /// Whether a delivery that brings [delivered] is recorded together with its put-away.
  bool takes(Map<int, ExactQuantity> delivered);

  /// What is wrong with the put-away against what the delivery brings.
  FieldErrors validate(AppLocalizations l10n, Map<int, ExactQuantity> delivered);

  /// Records the delivery and puts it away in one command: null when it was
  /// done, else the problem to say in the form.
  Future<String?> record(
    AppLocalizations l10n,
    String workspaceId,
    PurchaseOrder order,
    ReceiptDelivery delivery,
  );

  /// Asks again what the stock shows of the order, once a delivery of it was recorded, with its put-away or without.
  void readAgain();

  void dispose();
}

/// What the composition root wires; null without it.
final purchaseOrderStockSeamProvider = Provider<PurchaseOrderStockSeam?>((ref) => null);
