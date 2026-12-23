// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The suppliers on the stock pages while the app is being filmed: each has the invented name of its own page, taken from
// the money feature. The ids stay, so what is ordered or saved from a page goes to the true supplier.
import '../../../core/privacy/recording_privacy.dart';
import '../domain/stock_reorder.dart';
import '../domain/stock_trace.dart';
import '../domain/stock_trace_chain.dart';
import '../domain/stock_variants.dart';

/// Gives a true name the invented one the supplier's own page shows.
typedef ShownName = String Function(String name);

/// [list] with the supplier of each group invented under its key in [keys] (supplier id → key); what to order stays.
ReplenishmentList recordingReplenishment(ReplenishmentList list, Map<String, String> keys) => ReplenishmentList(
  groups: [
    for (final g in list.groups)
      ReplenishmentGroup(
        supplierId: g.supplierId,
        supplierName: recordingName(keys[g.supplierId] ?? g.supplierId, g.supplierName),
        lines: g.lines,
      ),
  ],
  noSupplier: list.noSupplier,
  onItsWay: list.onItsWay,
);

/// The suppliers an article is chosen from, [suppliers], invented under their keys in [keys] (supplier id → key).
List<StockSupplierRef> recordingStockSuppliers(List<StockSupplierRef> suppliers, Map<String, String> keys) => [
  for (final s in suppliers) StockSupplierRef(id: s.id, name: recordingName(keys[s.id] ?? s.id, s.name)),
];

/// [answer] with the supplier of each order invented by [named]; the order, its bills and what was paid stay.
StockTraceAnswer recordingStockTrace(StockTraceAnswer answer, ShownName named) => StockTraceAnswer(
  traces: [for (final t in answer.traces) _recordedTrace(t, named)],
  truncated: answer.truncated,
);

/// [trace] with the supplier of its order invented by [named].
StockTrace _recordedTrace(StockTrace trace, ShownName named) => StockTrace(
  movementId: trace.movementId,
  quantity: trace.quantity,
  reason: trace.reason,
  lotId: trace.lotId,
  lotCode: trace.lotCode,
  cost: trace.cost,
  purchase: TracePurchase(
    state: trace.purchase.state,
    receiptId: trace.purchase.receiptId,
    receivedOn: trace.purchase.receivedOn,
    orderId: trace.purchase.orderId,
    orderReference: trace.purchase.orderReference,
    orderState: trace.purchase.orderState,
    supplierName: switch (trace.purchase.supplierName) {
      null => null,
      final name => named(name),
    },
    billsState: trace.purchase.billsState,
    bills: trace.purchase.bills,
    billsTruncated: trace.purchase.billsTruncated,
  ),
);

/// [chain] with the supplier of each delivery invented by [named]; the movements and their other documents stay.
TraceChain recordingStockChain(TraceChain chain, ShownName named) => TraceChain(
  subject: chain.subject,
  lotCode: chain.lotCode,
  pieceTag: chain.pieceTag,
  piecePlace: chain.piecePlace,
  steps: [for (final s in chain.steps) _recordedStep(s, named)],
  truncated: chain.truncated,
  took: chain.took,
);

/// [step] with the supplier of its document invented by [named].
TraceStep _recordedStep(TraceStep step, ShownName named) => TraceStep(
  movementId: step.movementId,
  at: step.at,
  reason: step.reason,
  quantity: step.quantity,
  fromCode: step.fromCode,
  toCode: step.toCode,
  pieces: step.pieces,
  document: switch (step.document) {
    null => null,
    final d => TraceDocument(
      kind: d.kind,
      id: d.id,
      label: d.label,
      supplier: switch (d.supplier) {
        null => null,
        final name => named(name),
      },
      available: d.available,
      currency: d.currency,
      stillDueMinor: d.stillDueMinor,
      payments: d.payments,
      paymentsTruncated: d.paymentsTruncated,
    ),
  },
);
