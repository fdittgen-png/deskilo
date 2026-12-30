// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The orders with businesses on other servers, over this server's functions. No table is read directly.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/schema_version.dart' show isMissingFunction;
import '../domain/remote_order.dart';

/// [RemoteOrderRepository] over the server's functions.
class SupabaseRemoteOrderRepository implements RemoteOrderRepository {
  const SupabaseRemoteOrderRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<RemoteOrder>> of(String workspaceId, {String? documentId}) async {
    try {
      final rows = await _client.rpc<List<Object?>>(
        'remote_orders_v1',
        params: {'p_workspace_id': workspaceId, 'p_document_id': ?documentId},
      );
      return [for (final row in rows) RemoteOrder.fromJson(row)];
    } catch (e, st) {
      // empty-ok: a server from before the exchange of orders has none; every other failure goes on to the reader
      if (e is PostgrestException && isMissingFunction(e)) return const [];
      Error.throwWithStackTrace(e, st);
    }
  }

  /// How many documents the server answers for in one call.
  static const _documentsAtOnce = 200;

  @override
  Future<List<RemoteOrder>> ofDocuments(String workspaceId, List<String> documentIds) async {
    try {
      final answers = await Future.wait([
        for (var at = 0; at < documentIds.length; at += _documentsAtOnce)
          _client.rpc<List<Object?>>(
            'remote_orders_v1',
            params: {'p_workspace_id': workspaceId, 'p_documents': documentIds.skip(at).take(_documentsAtOnce).toList()},
          ),
      ]);
      return [for (final rows in answers) for (final row in rows) RemoteOrder.fromJson(row)];
    } catch (e, st) {
      // a server from before the question about documents still has its list
      if (e is PostgrestException && isMissingFunction(e)) return of(workspaceId);
      Error.throwWithStackTrace(e, st);
    }
  }

  @override
  Future<void> send(String purchaseOrderId, String requestId) => _client.rpc<Object?>(
    'remote_order_send_v1',
    params: {'p_purchase_order_id': purchaseOrderId, 'p_request_id': requestId},
  );

  @override
  Future<void> withdraw(String purchaseOrderId) =>
      _client.rpc<Object?>('remote_order_withdraw_v1', params: {'p_purchase_order_id': purchaseOrderId});

  @override
  Future<void> choose(String salesOrderId, String lineId, {String? itemId, String? variantId}) => _client.rpc<Object?>(
    'remote_order_line_choose_v1',
    params: {
      'p_sales_order_id': salesOrderId,
      'p_line_id': lineId,
      'p_choice': itemId == null ? 'as_written' : 'item',
      'p_item_id': itemId,
      'p_variant_id': variantId,
    },
  );

  @override
  Future<void> confirm(String salesOrderId, String fingerprint, String requestId) => _client.rpc<Object?>(
    'remote_order_confirm_v1',
    params: {'p_sales_order_id': salesOrderId, 'p_fingerprint': fingerprint, 'p_request_id': requestId},
  );

  @override
  Future<void> decline(String salesOrderId, String reason, String requestId) => _client.rpc<Object?>(
    'remote_order_decline_v1',
    params: {'p_sales_order_id': salesOrderId, 'p_reason': reason, 'p_request_id': requestId},
  );

  @override
  Future<void> seen(String id) => _client.rpc<Object?>('remote_order_seen_v1', params: {'p_id': id});
}
