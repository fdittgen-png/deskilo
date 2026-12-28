// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — what a buyer asks of the purchase orders: save a draft, mark a
// printed one sent, cancel one with its reason, record a delivery, name
// the order a supplier bill charges. The server decides; the list is read
// again after each.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../domain/purchase_order.dart';
import '../domain/purchase_order_receipt.dart';
import '../providers/counterpart_providers.dart';
import '../providers/purchase_order_providers.dart';

/// What keeps a saved draft from being marked as sent and is settled on the page of the order: an e-mail of it whose
/// outcome nobody said yet, or a change made meanwhile.
enum NotSentReason {
  mailUndecided,
  changedMeanwhile;

  /// The reason the server's [refusal] states, or null when it is another one.
  static NotSentReason? of(Object refusal) => switch (serverErrorCode(refusal)) {
    PgCode.objectNotInPrerequisiteState => mailUndecided,
    PgCode.serializationFailure => changedMeanwhile,
    _ => null,
  };
}

/// What a buyer may ask of the purchase orders.
class PurchaseOrderCommands {
  PurchaseOrderCommands(this._ref);

  final Ref _ref;

  PurchaseOrderRepository get _repo =>
      _ref.read(purchaseOrderRepositoryProvider);

  Future<PurchaseOrder> save(
    String workspaceId,
    String requestId,
    PurchaseOrderDraft draft,
  ) => _refreshed(workspaceId, _repo.save(workspaceId, requestId, draft));

  Future<PurchaseOrder> markSent(
    String workspaceId,
    PurchaseOrder order,
    String requestId,
  ) => _refreshed(
    workspaceId,
    _repo.markSent(workspaceId, order.id, order.revision, requestId),
  );

  Future<PurchaseOrder> cancel(
    String workspaceId,
    PurchaseOrder order,
    String reason,
    String requestId,
  ) => _refreshed(
    workspaceId,
    _repo.cancel(workspaceId, order.id, order.revision, reason, requestId),
  );

  /// Closes the rest of [order] with [reason].
  Future<PurchaseOrder> closeRest(
    String workspaceId,
    PurchaseOrder order,
    String reason,
    String requestId,
  ) => _refreshed(
    workspaceId,
    _repo.closeRest(workspaceId, order.id, order.revision, reason, requestId),
  );

  /// Says that [quantity] of the refused goods of [line] comes again: the figure as it is to stand. The order, complete or open
  /// by it, is read again.
  Future<PurchaseOrder> goodsAgain(
    String workspaceId,
    PurchaseOrder order,
    PurchaseOrderLine line,
    ExactQuantity quantity,
    String requestId,
  ) => _refreshed(
    workspaceId,
    _repo.goodsAgain(workspaceId, order.id, line.lineNo, quantity, requestId),
  );

  /// E-mails [order] under [attemptId]; the list and the attempts are
  /// read again whatever the outcome.
  Future<PurchaseOrderSend> sendByEmail(
    String workspaceId,
    PurchaseOrder order,
    String attemptId,
    PurchaseOrderMail mail,
  ) async {
    try {
      return await _repo.sendByEmail(workspaceId, order, attemptId, mail);
    } finally {
      _ref
        ..invalidate(purchaseOrdersProvider(workspaceId))
        ..invalidate(purchaseOrderSendsProvider(workspaceId));
    }
  }

  /// A person decides an attempt nobody could confirm.
  Future<PurchaseOrderSend> resolveSend(
    String workspaceId,
    String attemptId, {
    required bool delivered,
  }) async {
    final send = await _repo.resolveSend(
      workspaceId,
      attemptId,
      delivered: delivered,
    );
    _ref
      ..invalidate(purchaseOrdersProvider(workspaceId))
      ..invalidate(purchaseOrderSendsProvider(workspaceId));
    return send;
  }

  Future<PurchaseOrderMailSettings> saveMailSettings(
    String workspaceId,
    PurchaseOrderMailDraft draft,
  ) async {
    final saved = await _repo.saveMailSettings(workspaceId, draft);
    _ref.invalidate(purchaseOrderMailSettingsProvider(workspaceId));
    return saved;
  }

  /// Records a delivery; the orders, the deliveries and what is still on its way of a shared order are read again.
  Future<PurchaseOrder> recordReceipt(
    String workspaceId,
    String requestId,
    PurchaseOrderReceiptDraft draft,
  ) async {
    final order = await _repo.recordReceipt(workspaceId, requestId, draft);
    receiptRecorded(workspaceId);
    return order;
  }

  /// Reads again what a recorded delivery changed, also one that was recorded together with its put-away.
  void receiptRecorded(String workspaceId) => _ref
    ..invalidate(purchaseOrdersProvider(workspaceId))
    ..invalidate(purchaseOrderReceiptsProvider(workspaceId))
    ..invalidate(counterpartsProvider(workspaceId));

  /// Names [orderId] as the order the draft bill [purchaseId] charges.
  Future<void> linkBill(
    String workspaceId,
    String purchaseId,
    String? orderId,
  ) => _repo.linkBill(workspaceId, purchaseId, orderId);

  Future<PurchaseOrder> _refreshed(
    String workspaceId,
    Future<PurchaseOrder> done,
  ) async {
    final order = await done;
    _ref.invalidate(purchaseOrdersProvider(workspaceId));
    return order;
  }
}

final purchaseOrderCommandsProvider = Provider<PurchaseOrderCommands>(
  PurchaseOrderCommands.new,
);
