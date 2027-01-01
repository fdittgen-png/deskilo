// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4171 (B) -- the Demo's receiving into stock, behind the same port as the
// server's: a delivery of the Demo's order is recorded and put away in one
// call (both, or neither), or what remains of a recorded delivery is put away
// later, in parts. Nothing is put away that did not arrive, a line that is not
// a stock item is named, a tracked item needs its lot, and a retried request
// answers the same ids. Nothing leaves the process.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_ledger_rules.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../demo_replay.dart';
import 'demo_goods_cost.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_ids.dart';
import 'demo_stock_ledger.dart';
import 'demo_stock_tags.dart';
import 'purchase_order_repository.dart';

/// The in-memory put-away of the reference business.
class DemoStockReceivingCommands implements StockReceivingCommands {
  DemoStockReceivingCommands(this.workspaceId, this._orders, this._config, this._ledger, {this.tags});

  /// #4379 -- where the pieces of an item tagged piece by piece are made; null: no item is tagged.
  final DemoStockTags? tags;

  final String workspaceId;
  final FakePurchaseOrderRepository _orders;
  final DemoStockConfigCommands _config;

  /// The ONE Demo ledger: what is put away is what the Stock screen reads.
  final DemoStockLedger _ledger;

  final List<({ReceiptAllocation row, String receiptId})> _rows = [];
  final _answers = Replay<PutAwayResult>();

  /// The goods put away at the price of their order, the earliest first: only their cost follows the bills of the order.
  final List<DemoOrderGoods> atOrderPrice = [];
  int _next = 1;

  static StockConfigRefused _refused(String field, StockRefusal reason) => StockConfigRefused(field, reason);

  bool _mine(String id) => id == workspaceId;

  @override
  Future<List<ReceiptAllocation>> allocations(String workspaceId, String receiptId) async =>
      _mine(workspaceId) ? [for (final r in _rows) if (r.receiptId == receiptId) r.row] : const [];

  @override
  Future<List<ReceiptAllocation>> allocationsOfOrder(String workspaceId, String orderId) async {
    if (!_mine(workspaceId)) return const [];
    final receipts = {for (final r in _orders.receipts) if (r.orderId == orderId) r.id};
    return [for (final r in _rows) if (receipts.contains(r.receiptId)) r.row];
  }

  @override
  Future<PutAwayResult> putAway(
    String workspaceId,
    String receiptId,
    List<PutAwayAllocation> allocations,
    String requestId,
  ) async {
    if (_answers.seen(requestId) case final done?) return (receiptId: done.receiptId, replayed: true, allocations: done.allocations);
    if (!_mine(workspaceId)) throw _refused('receipt', StockRefusal.receiptUnknown);
    final written = await _apply(receiptId, allocations);
    return _answers.keep(requestId, (receiptId: receiptId, replayed: false, allocations: written));
  }

  @override
  Future<PutAwayResult> recordAndPutAway(
    String workspaceId,
    DeliveryDraft delivery,
    List<PutAwayAllocation> allocations,
    String requestId,
  ) async {
    if (_answers.seen(requestId) case final done?) return (receiptId: done.receiptId, replayed: true, allocations: done.allocations);
    if (!_mine(workspaceId)) throw _refused('receipt', StockRefusal.receiptUnknown);
    final i = _orders.orders.indexWhere((o) => o.id == delivery.orderId);
    if (i < 0) throw _refused('request', StockRefusal.malformed);
    if (delivery.namesALineTwice) throw _refused('lines', StockRefusal.malformed);
    ExactQuantity exact(String text) =>
        ExactQuantity.tryParse(text).value ?? (throw _refused('lines', StockRefusal.quantityInvalid));
    final savedOrder = _orders.orders[i];
    final savedReceipts = [..._orders.receipts];
    final order = savedOrder;
    try {
      await _orders.recordReceipt(
        workspaceId,
        'derived-$requestId',
        PurchaseOrderReceiptDraft(
          order: order,
          receivedOn: DateTime.parse(delivery.receivedOn),
          note: delivery.note,
          // #4963: read exactly, as the server reads the text; a line named twice was refused above, never merged
          quantities: {for (final l in delivery.lines) l.lineNo: exact(l.quantity)},
          rejected: {
            for (final r in delivery.rejected)
              r.lineNo: ReceiptRejection(quantity: exact(r.quantity), reason: r.reason, again: r.again),
          },
        ),
      );
      final receipt = _orders.receipts.last;
      final written = await _apply(receipt.id, allocations);
      return _answers.keep(requestId, (receiptId: receipt.id, replayed: false, allocations: written));
    } on Object {
      // both halves or neither
      _orders.orders[i] = savedOrder;
      _orders.receipts
        ..clear()
        ..addAll(savedReceipts);
      rethrow;
    }
  }

  Future<List<ReceiptAllocation>> _apply(String receiptId, List<PutAwayAllocation> allocations) async {
    final receipt = _orders.receipts.where((r) => r.id == receiptId).firstOrNull;
    if (receipt == null) throw _refused('receipt', StockRefusal.receiptUnknown);
    final order = _orders.orders.firstWhere((o) => o.id == receipt.orderId);
    final running = <int, ExactQuantity>{};
    final planned = <ReceiptAllocation>[];
    for (var i = 0; i < allocations.length; i++) {
      planned.add(await _plan(receipt, order, running, i, allocations[i]));
    }
    for (final p in planned) {
      _ledger.core.refuseComposed(p.itemId);
    }
    await _checkPieces(planned, allocations);
    // booked on the ledger the Stock screen reads: one movement per part, from the supplier
    final written = <ReceiptAllocation>[];
    for (var i = 0; i < planned.length; i++) {
      final row = planned[i];
      final part = allocations[i];
      final item = _ledger.itemOf(row.itemId)!;
      final moved = await _ledger.post(
        DemoStockPost(
          item: item,
          quantity: row.inventoryQuantity,
          from: DemoStockPlace.supplier,
          to: row.locationId,
          reason: 'receipt',
          lotId: (part.lotCode ?? '').isEmpty ? null : row.lotId,
          lotCode: (part.lotCode ?? '').isEmpty ? null : part.lotCode,
          variantId: row.variantId,
          entered: row.enteredQuantity,
          enteredUnit: row.enteredUnit,
        ),
      );
      if (part.tags.isNotEmpty) tags?.addPieces(row.itemId, part.tags, allocation: i);
      written.add(_answered(row, moved.id));
      await _keepOrderPrice(order, row, part, moved.id);
    }
    for (final row in written) {
      _rows.add((row: row, receiptId: receiptId));
    }
    return written;
  }

  /// Keeps what the goods of [row] cost at the price of [order], when that is what [part] says they cost.
  Future<void> _keepOrderPrice(
    PurchaseOrder order,
    ReceiptAllocation row,
    PutAwayAllocation part,
    String movementId,
  ) async {
    final said = part.cost;
    if (said is! OrderPriceCost) return;
    final line = order.lines.firstWhere((l) => l.lineNo == row.lineNo);
    final item = await _config.item(workspaceId, row.itemId);
    final each = item == null || line.unit.isEmpty ? null : _ledger.core.configFactor(item, line.unit);
    final counted = each == null
        ? row.inventoryQuantity
        : row.inventoryQuantity.scaled(each.den, each.num, round: true).value;
    if (counted == null) return;
    final vatInPrice = line.priceGross ? line.vatRatePercent ?? 0.0 : 0.0;
    final net = demoOrderPriceMinor(counted, line.unitPriceCents, rate: said.sourceRate, vatInPrice: vatInPrice);
    if (net == null) return;
    atOrderPrice.add((
      movementId: movementId,
      orderId: order.id,
      lineNo: row.lineNo,
      itemId: row.itemId,
      // the ledger keeps a lot only where one was named
      lotId: (part.lotCode ?? '').isEmpty ? null : row.lotId,
      quantity: counted,
      netMinor: net,
      orderMinor: demoOrderPriceMinor(counted, line.unitPriceCents, vatInPrice: vatInPrice)!,
      unit: line.unit.isEmpty ? row.enteredUnit : line.unit,
      unitPriceMinor: line.unitPriceCents,
      ratePercent: line.vatRatePercent,
    ));
  }

  /// [row] with its movement as the server answers it: read from JSON, both quantities as text.
  static ReceiptAllocation _answered(ReceiptAllocation row, String movementId) => ReceiptAllocation.fromJson({
    'id': row.id,
    'receipt_line_id': row.receiptLineId,
    'item_id': row.itemId,
    'variant_id': row.variantId,
    'lot_id': row.lotId,
    'location_id': row.locationId,
    'movement_id': movementId,
    'entered_quantity': row.enteredQuantity.text,
    'inventory_quantity': row.inventoryQuantity.text,
    'purchase_order_lines': {'line_no': row.lineNo},
    'entered_unit': row.enteredUnit,
    'order_reference': row.orderReference,
    'supplier_name': row.supplierName,
    'line_text': row.lineText,
  });

  /// One part, refused as the server refuses it, or the allocation it makes.
  /// As 0889: an item tagged piece by piece needs one tag per piece of what is put away (DKG25), each tag new
  /// (DKG22, naming the allocation and the tag); tags on any other item are refused (units_not_tracked).
  Future<void> _checkPieces(List<ReceiptAllocation> planned, List<PutAwayAllocation> allocations) async {
    for (var i = 0; i < planned.length; i++) {
      final read = allocations[i].tags;
      final store = tags;
      final mode = await store?.tagModeOf?.call(planned[i].itemId);
      if (store == null || mode != 'per_unit') {
        if (read.isNotEmpty) throw _refused('units', StockRefusal.unitsNotTracked);
        continue;
      }
      if (planned[i].inventoryQuantity != ExactQuantity.parse('${read.length}')) {
        throw StockTagRefused(DkCode.dkg25, {'allocation': i});
      }
      store.addPieces(planned[i].itemId, read, allocation: i, check: true);
    }
  }

  Future<ReceiptAllocation> _plan(
    PurchaseOrderReceipt receipt,
    PurchaseOrder order,
    Map<int, ExactQuantity> running,
    int i,
    PutAwayAllocation a,
  ) async {
    final line = order.lines.where((l) => l.lineNo == a.lineNo).firstOrNull;
    final received = receipt.lines[a.lineNo];
    if (line == null || received == null) throw _refused('allocations[$i].line', StockRefusal.lineUnknown);
    final item = line.serviceId == null ? null : await _config.item(workspaceId, line.serviceId!);
    final lineUnit = line.unit.isEmpty ? item?.inventoryUnit ?? '' : line.unit;
    // #4479 -- an allocation may be counted in another unit of the item; what is left, and what was put away, count in the line's
    final unit = (a.unit ?? '').isEmpty ? lineUnit : a.unit!;
    final lineFactor = item == null ? null : _ledger.core.configFactor(item, lineUnit);
    final unitFactor = item == null ? null : _ledger.core.configFactor(item, unit);
    ExactQuantity inLine(ExactQuantity q, String from) {
      final f = item == null ? null : _ledger.core.configFactor(item, from);
      if (from == lineUnit || f == null || lineFactor == null) return q;
      return q.scaled(f.num * lineFactor.den, f.den * lineFactor.num, round: true).value ?? q;
    }
    final already = _rows
            .where((r) => r.row.receiptLineId == '${receipt.id}:${a.lineNo}')
            .fold(ExactQuantity.zero, (s, r) => s + inLine(r.row.enteredQuantity, r.row.enteredUnit)) +
        (running[a.lineNo] ?? ExactQuantity.zero);
    final leftInLine = received - already;
    final left = unit == lineUnit || unitFactor == null || lineFactor == null
        ? leftInLine
        : leftInLine.scaled(lineFactor.num * unitFactor.den, lineFactor.den * unitFactor.num, round: true).value ?? leftInLine;
    // the variant the order names stands where the put-away names none
    final variant = a.variantId ?? line.variantId;
    final variants =
        item != null &&
        variant == null &&
        (await _config.variants(workspaceId, item.itemId)).any((v) => v.active);
    final (entered: qty, :inventory) = _ledger.core.putAwayPart(
      i,
      item: item,
      unit: unit,
      part: a,
      left: left,
      hasVariants: variants,
    );
    running[a.lineNo] = (running[a.lineNo] ?? ExactQuantity.zero) + inLine(qty, unit);
    final n = _next++;
    return ReceiptAllocation(
      id: 'demo-alloc-$n',
      receiptLineId: '${receipt.id}:${a.lineNo}',
      itemId: item!.itemId,
      variantId: variant,
      lotId: 'demo-lot-$n',
      locationId: a.locationId,
      movementId: 'demo-movement-$n',
      enteredQuantity: qty,
      inventoryQuantity: inventory,
      lineNo: a.lineNo,
      enteredUnit: unit,
      orderReference: order.reference,
      supplierName: order.supplierName,
      lineText: line.description,
    );
  }
}
