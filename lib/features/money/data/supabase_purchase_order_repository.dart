// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the purchase orders over Supabase: read by RLS (managePurchases
// or viewFinances), written only through the RPCs of 0681, 0683 and 0684.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/data/server_names.dart';
import '../domain/purchase_match.dart';
import '../domain/purchase_order.dart';
import '../domain/purchase_order_receipt.dart';

class SupabasePurchaseOrderRepository implements PurchaseOrderRepository {
  SupabasePurchaseOrderRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PurchaseOrder>> fetchOrders(String workspaceId) async {
    final rows = await fetchAllPages(table: 'purchase_orders', build: () => _client.from('purchase_orders')
        .select('*, purchase_order_lines(*, variant:purchase_line_variant), suppliers(name)')
        .eq('workspace_id', workspaceId)
        .order('year', ascending: false)
        .order('number', ascending: false)
        .order('id', ascending: true));
    return [for (final row in rows) PurchaseOrder.fromJson(row)];
  }

  PurchaseOrder _order(Object? json) => PurchaseOrder.fromJson(json);

  @override
  Future<PurchaseOrder> save(
    String workspaceId,
    String requestId,
    PurchaseOrderDraft draft,
  ) async => _order(
    await _client.rpc<Object?>(
      'save_purchase_order_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_expected_revision': draft.expectedRevision,
        'p_payload': draft.toPayload(),
      },
    ),
  );

  @override
  Future<PurchaseOrder> markSent(
    String workspaceId,
    String orderId,
    int revision,
    String requestId,
  ) async => _order(
    await _client.rpc<Object?>(
      'mark_purchase_order_sent_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_order_id': orderId,
        'p_revision': revision,
        'p_request_id': requestId,
      },
    ),
  );

  @override
  Future<PurchaseOrder> cancel(
    String workspaceId,
    String orderId,
    int revision,
    String reason,
    String requestId,
  ) async => _order(
    await _client.rpc<Object?>(
      'cancel_purchase_order_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_order_id': orderId,
        'p_revision': revision,
        'p_reason': reason,
        'p_request_id': requestId,
      },
    ),
  );

  @override
  Future<PurchaseOrder> closeRest(
    String workspaceId,
    String orderId,
    int revision,
    String reason,
    String requestId,
  ) async => _order(
    await _client.rpc<Object?>(
      'close_purchase_order_rest_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_order_id': orderId,
        'p_revision': revision,
        'p_reason': reason,
        'p_request_id': requestId,
      },
    ),
  );

  @override
  Future<PurchaseOrder> goodsAgain(
    String workspaceId,
    String orderId,
    int lineNo,
    ExactQuantity quantity,
    String requestId,
  ) async => _order(
    await _client.rpc<Object?>(
      'purchase_order_goods_again_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_order_id': orderId,
        'p_line_no': lineNo,
        'p_quantity': quantity.text,
        'p_request_id': requestId,
      },
    ),
  );

  @override
  Future<List<PurchaseOrderSend>> fetchSends(String workspaceId) async {
    final rows = await fetchAllPages(table: 'purchase_order_sends', build: () => _client.from('purchase_order_sends')
        .select()
        .eq('workspace_id', workspaceId)
        .order('created_datetime', ascending: false)
        .order('id', ascending: true));
    return [for (final row in rows) PurchaseOrderSend.fromJson(row)];
  }

  @override
  Future<PurchaseOrderMailSettings?> fetchMailSettings(
    String workspaceId,
  ) async {
    // #3673 — the business's one e-mail sender (0724); never the key.
    final row = await _client.rpc<Object?>(
      'business_mail_sender_v1',
      params: {'p_workspace_id': workspaceId},
    );
    return row == null ? null : PurchaseOrderMailSettings.fromJson(row);
  }

  @override
  Future<PurchaseOrderMailSettings> saveMailSettings(
    String workspaceId,
    PurchaseOrderMailDraft draft,
  ) async => PurchaseOrderMailSettings.fromJson(
    await _client.rpc<Object?>(
      'save_business_mail_sender_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_sender_email': draft.senderEmail.trim(),
        'p_sender_name': draft.senderName.trim(),
        // Empty keeps the stored key; the answer never carries one.
        'p_api_key': draft.apiKey.trim().isEmpty ? null : draft.apiKey.trim(),
        'p_revision': draft.revision,
      },
    ),
  );

  @override
  Future<PurchaseOrderSend> sendByEmail(
    String workspaceId,
    PurchaseOrder order,
    String attemptId,
    PurchaseOrderMail mail,
  ) async {
    final FunctionResponse response;
    try {
      response = await _client.functions.invoke(
        'send-purchase-order',
        body: {
          'workspace_id': workspaceId,
          'order_id': order.id,
          'revision': order.revision,
          'attempt_id': attemptId,
          'subject': mail.subject,
          'text': mail.text,
          'pdf_base64': mail.pdfBase64,
          'file_name': mail.fileName,
        },
      );
    } on FunctionException catch (e, st) {
      Error.throwWithStackTrace(sendFailureOf(e), st);
    }
    return PurchaseOrderSend.fromJson(response.data);
  }

  /// The function's 409, where nothing was sent: the order changed meanwhile
  /// (the database's code for it), else an earlier send has no confirmed
  /// outcome. Any other failure as it came.
  @visibleForTesting
  static Object sendFailureOf(FunctionException e) => switch (e) {
    FunctionException(status: 409, details: {'code': PgCode.serializationFailure}) => const PurchaseOrderSendOvertaken(),
    FunctionException(status: 409) => const PurchaseOrderSendUndecided(),
    _ => e,
  };

  @override
  Future<PurchaseOrderSend> resolveSend(
    String workspaceId,
    String attemptId, {
    required bool delivered,
  }) async => PurchaseOrderSend.fromJson(
    await _client.rpc<Object?>(
      'resolve_purchase_order_send_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_attempt_id': attemptId,
        'p_delivered': delivered,
      },
    ),
  );

  @override
  Future<List<PurchaseOrderReceipt>> fetchReceipts(String workspaceId) => _receipts(workspaceId);

  Future<List<PurchaseOrderReceipt>> _receipts(String workspaceId, [String? orderId]) async {
    final rows = await fetchAllPages(table: 'purchase_order_receipts', build: () {
      final q = _client.from('purchase_order_receipts')
        .select(
          'id, order_id, received_on, note, '
          'purchase_order_receipt_lines(id, quantity, rejected_quantity, rejection_reason, purchase_order_lines(line_no))',
        )
        .eq('workspace_id', workspaceId);
      return (orderId == null ? q : q.eq('order_id', orderId))
        .order('received_on', ascending: false)
        .order('created_datetime', ascending: false)
        .order('id', ascending: true);
    });
    return [for (final row in rows) PurchaseOrderReceipt.fromJson(row)];
  }

  @override
  Future<PurchaseOrder> recordReceipt(
    String workspaceId,
    String requestId,
    PurchaseOrderReceiptDraft draft,
  ) async => _order(
    await _client.rpc<Object?>(
      'record_purchase_order_receipt_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_order_id': draft.order.id,
        'p_revision': draft.order.revision,
        'p_received_on': isoDay(draft.receivedOn),
        'p_lines': draft.toLines(),
        'p_note': draft.note.trim(),
        'p_request_id': requestId,
      },
    ),
  );

  @override
  Future<void> linkBill(
    String workspaceId,
    String purchaseId,
    String? orderId,
  ) async {
    await _client.rpc<Object?>(
      'link_purchase_to_order_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_purchase_id': purchaseId,
        'p_order_id': orderId,
      },
    );
  }

  @override
  Future<String?> billOrderId(String workspaceId, String purchaseId) async {
    final row = await _client
        .from(ServerTable.purchaseDocuments)
        .select('purchase_order_id')
        .eq('workspace_id', workspaceId)
        .eq('id', purchaseId)
        .maybeSingle();
    return row == null ? null : JsonReader.of(row, context: 'bill order').stringOrNull('purchase_order_id');
  }

  @override
  Future<OrderBills?> fetchOrderBills(String workspaceId, String orderId) async {
    final order = await _client
        .from('purchase_orders')
        .select('*, purchase_order_lines(*, variant:purchase_line_variant), suppliers(name)')
        .eq('workspace_id', workspaceId)
        .eq('id', orderId)
        .maybeSingle();
    if (order == null) return null;
    final bills = await fetchAllPages(table: ServerTable.purchaseDocuments, build: () => _client
        .from(ServerTable.purchaseDocuments)
        .select(
          'id, kind, state, original_reference, currency, '
          'purchase_lines(line_no, description, service_id, quantity, unit, gross_cents, net_cents, tax_cents, recognition_kind)',
        )
        .eq('workspace_id', workspaceId)
        .eq('purchase_order_id', orderId)
        .order('id', ascending: true));
    final credits = await _priceCredits(workspaceId, [for (final b in bills) b['id'] as String]);
    return OrderBills(
      order: PurchaseOrder.fromJson(order),
      receipts: await _receipts(workspaceId, orderId),
      bills: [for (final b in bills) MatchBill.fromJson(b, priceCredits: credits[b['id']] ?? const [])],
    );
  }

  /// What the applied credit notes took off the prices of [bills], by bill. A note names its bill and never the order. A
  /// server from before 1571 has no credit of a price.
  Future<Map<String, List<MatchBillLine>>> _priceCredits(String workspaceId, List<String> bills) async {
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _priceCreditRows(workspaceId, bills);
    } catch (e) {
      if (serverErrorCode(e) != PgCode.undefinedColumn) rethrow;
      return const {};
    }
    final out = <String, List<MatchBillLine>>{};
    for (final row in rows) {
      final r = JsonReader.of(row, context: 'credit note of an order');
      out.putIfAbsent(r.string('original_document_id'), () => []).addAll(r.objects('purchase_lines', MatchBillLine.fromJson));
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> _priceCreditRows(String workspaceId, List<String> bills) => fetchAllIn(
      table: ServerTable.purchaseDocuments,
      ids: bills,
      build: (chunk) => _client
          .from(ServerTable.purchaseDocuments)
          .select(
            'id, original_document_id, '
            'purchase_lines!inner(line_no, description, service_id, quantity, unit, gross_cents, net_cents, tax_cents, recognition_kind)',
          )
          .eq('workspace_id', workspaceId)
          .eq('kind', 'credit_note')
          .eq('state', 'approved')
          .eq('purchase_lines.price_only', true)
          .inFilter('original_document_id', chunk)
          .order('id', ascending: true),
    );
}
