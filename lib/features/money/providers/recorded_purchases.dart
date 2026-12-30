// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Purchases, purchase orders and what is owed for them, as the pages show them while the app is being filmed. The
// repositories keep the server's own words, because the same order is printed and mailed. The key is the one of the
// supplier's own page, so that one supplier has one invented name everywhere.
import '../../../core/failure/app_failure.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../domain/business_receivables.dart';
import '../domain/purchase.dart';
import '../domain/purchase_order.dart';
import '../domain/supplier_payables_page.dart';
import '../domain/to_pay.dart';
import '../domain/workspace_asset.dart';

/// The order [id] a page showed is gone or was changed since: what was to be printed or mailed is not made.
class PurchaseOrderNotAsShown implements TypedRefusal {
  /// Names the order by its [id] only: the text may reach a log.
  const PurchaseOrderNotAsShown(this.id);

  /// The order asked for.
  final String id;

  @override
  String toString() => 'PurchaseOrderNotAsShown($id)';
}

/// [order] with its supplier and the address it is mailed to invented, under the names of [keys] (supplier id → key).
/// Its numbers, days, lines and amounts stay; the free texts, which may name somebody, become a reference.
PurchaseOrder recordingPurchaseOrder(PurchaseOrder order, Map<String, String> keys) {
  final key = keys[order.supplierId] ?? order.supplierId;
  return PurchaseOrder(
    id: order.id,
    reference: order.reference,
    documentNumber: order.documentNumber,
    supplierId: order.supplierId,
    supplierName: recordingName(key, order.supplierName),
    state: order.state,
    stateWire: order.stateWire,
    currency: order.currency,
    revision: order.revision,
    lines: order.lines,
    expectedOn: order.expectedOn,
    sellerShipsOn: order.sellerShipsOn,
    note: recordingReference(order.note),
    recipientEmail: recordingContact(key, email: order.recipientEmail).email,
    sentAt: order.sentAt,
    sentVia: order.sentVia,
    cancelledAt: order.cancelledAt,
    cancelReason: recordingReference(order.cancelReason),
    createdAt: order.createdAt,
    projectId: order.projectId,
  );
}

/// [send] with the address it went to invented as the one of its order; [suppliers] says whose order each is (order id
/// → supplier id). An order that is not there leaves the attempt under its own key.
PurchaseOrderSend recordingPurchaseOrderSend(
  PurchaseOrderSend send,
  Map<String, String> suppliers,
  Map<String, String> keys,
) {
  final supplier = suppliers[send.orderId] ?? send.orderId;
  return PurchaseOrderSend(
    id: send.id,
    orderId: send.orderId,
    state: send.state,
    recipient: recordingContact(keys[supplier] ?? supplier, email: send.recipient).email,
    providerId: send.providerId,
    reason: send.reason,
    createdAt: send.createdAt,
  );
}

/// [detail] with its supplier invented, there and in what is owed for it; numbers, lines and amounts stay.
PurchaseDetail recordingPurchaseDetail(PurchaseDetail detail, Map<String, String> keys) {
  // a document without a known supplier has nobody to share a name with: its own id is the key
  final supplier = detail.summary.supplierId ?? detail.summary.id;
  return PurchaseDetail(
    summary: detail.summary,
    revision: detail.revision,
    lines: detail.lines,
    sources: detail.sources,
    obligations: [for (final o in detail.obligations) _recordedObligation(o, keys)],
    supplierName: switch (detail.supplierName) {
      null => null,
      final name => recordingName(keys[supplier] ?? supplier, name),
    },
    supplierNumber: detail.supplierNumber,
    dueOn: detail.dueOn,
  );
}

/// [asset] with its seller invented by [named], and why it was decided as a reference; the piece itself, its cost and its
/// document stay.
WorkspaceAsset recordingAsset(WorkspaceAsset asset, String Function(String name) named) => WorkspaceAsset(
  id: asset.id,
  revision: asset.revision,
  assetNumber: asset.assetNumber,
  description: asset.description,
  currency: asset.currency,
  acquisitionCostCents: asset.acquisitionCostCents,
  supplierName: named(asset.supplierName),
  originalReference: asset.originalReference,
  decision: asset.decision,
  decisionBasis: recordingReference(asset.decisionBasis),
  state: asset.state,
  availableForUseOn: asset.availableForUseOn,
  custodianMemberId: asset.custodianMemberId,
  externalAssetId: asset.externalAssetId,
  purchaseId: asset.purchaseId,
  lineNo: asset.lineNo,
);

/// [line], bought and not registered yet, with its seller invented by [named].
AssetCandidateLine recordingCandidateLine(AssetCandidateLine line, String Function(String name) named) => AssetCandidateLine(
  purchaseId: line.purchaseId,
  lineNo: line.lineNo,
  description: line.description,
  grossCents: line.grossCents,
  currency: line.currency,
  supplierName: named(line.supplierName),
  originalReference: line.originalReference,
);

/// [row] with whom the amount is owed to invented.
PayableRow recordingPayable(PayableRow row, Map<String, String> keys) =>
    PayableRow(obligation: _recordedObligation(row.obligation, keys), purchase: row.purchase, paidOn: row.paidOn);

/// [credit] with the supplier who owes it invented; its numbers and amounts stay.
SupplierCredit recordingSupplierCredit(SupplierCredit credit, Map<String, String> keys) => SupplierCredit(
  purchaseId: credit.purchaseId,
  reference: credit.reference,
  billId: credit.billId,
  currency: credit.currency,
  appliedCents: credit.appliedCents,
  creditId: credit.creditId,
  owedCents: credit.owedCents,
  leftCents: credit.leftCents,
  uses: credit.uses,
  supplierId: credit.supplierId,
  supplierName: switch (credit.supplierName) {
    null => null,
    final name => recordingName(keys[credit.supplierId] ?? credit.supplierId ?? credit.purchaseId, name),
  },
);

/// [page] with everybody an amount is owed to invented; where it continues stays.
SupplierPayablesPage recordingPayablesPage(SupplierPayablesPage page, Map<String, String> keys) =>
    SupplierPayablesPage(rows: [for (final r in page.rows) recordingPayable(r, keys)], next: page.next);

/// [page] of what is owed or paid with every creditor invented; its totals and where it continues stay.
ToPayPage recordingToPay(ToPayPage page, Map<String, String> keys) =>
    ToPayPage(rows: [for (final r in page.rows) recordingPayable(r, keys)], next: page.next, totals: page.totals);

/// [row] with its customer invented under the name of their own page; a row that says no customer is known by the
/// name alone, so that they keep one invented name all the same.
ReceivableInvoiceRow recordingReceivable(ReceivableInvoiceRow row) => ReceivableInvoiceRow(
  invoiceId: row.invoiceId,
  number: row.number,
  issuedAt: row.issuedAt,
  dueOn: row.dueOn,
  memberId: row.memberId,
  memberName: recordingName(row.memberId.isEmpty ? row.memberName : row.memberId, row.memberName),
  currency: row.currency,
  totalCents: row.totalCents,
  stillDueCents: row.stillDueCents,
  awaitingCents: row.awaitingCents,
  refundWaitingCents: row.refundWaitingCents,
  state: row.state,
);

/// [o] with its creditor invented: a supplier under the key of [keys], a member under their own id.
PurchaseObligation _recordedObligation(PurchaseObligation o, Map<String, String> keys) => PurchaseObligation(
  id: o.id,
  purchaseId: o.purchaseId,
  creditorKind: o.creditorKind,
  creditorId: o.creditorId,
  creditorName: switch (o.creditorName) {
    null => null,
    final name => recordingName(keys[o.creditorId] ?? o.creditorId, name),
  },
  amountCents: o.amountCents,
  currency: o.currency,
  appliedCents: o.appliedCents,
  remainingCents: o.remainingCents,
  paidCents: o.paidCents,
  revision: o.revision,
  mine: o.mine,
  own: o.own,
  allocations: o.allocations,
  state: o.state,
  dueOn: o.dueOn,
  appliedInvoice: o.appliedInvoice,
  hold: o.hold,
);
