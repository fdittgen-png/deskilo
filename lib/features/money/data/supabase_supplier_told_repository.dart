// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/supplier_told.dart';

/// What suppliers are told, asked of the server.
class SupabaseSupplierToldRepository implements SupplierToldRepository {
  /// Asks through [_client], the client of the open business.
  const SupabaseSupplierToldRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<bool?> readsRefusal(String documentId) async {
    const fn = 'einvoice_inbox_entry_v1';
    final answer = await _client.rpc<Object?>(fn, params: {'p_inbox_id': documentId});
    return switch (JsonReader.of(answer, context: fn).raw('supplier_reads_refusal')) {
      final bool reads => reads,
      _ => null,
    };
  }

  @override
  Future<bool> refuse(String documentId, String reason, {required bool supplierReads}) async {
    try {
      await _client.rpc<Object?>(
        'refuse_einvoice_v1',
        params: {'p_inbox_id': documentId, 'p_reason': reason, 'p_supplier_reads': supplierReads},
      );
      return true;
    } on Object catch (e, st) {
      if (serverErrorCode(e) != DkCode.dk409) rethrow;
      TraceLogger.instance.warn('money', 'what the supplier reads has changed', error: e, stackTrace: st);
      return false;
    }
  }

  @override
  Future<void> setTold(String workspaceId, String linkId, String requestId, {required bool on}) => _client.rpc<Object?>(
    'set_supplier_told_of_refusals_v1',
    params: {'p_workspace_id': workspaceId, 'p_link_id': linkId, 'p_on': on, 'p_request_id': requestId},
  );
}
