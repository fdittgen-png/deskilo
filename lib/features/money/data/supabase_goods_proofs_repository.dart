// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The proofs of goods invoiced without VAT, over the server's functions. Every rule is the server's.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/goods_proof.dart';

/// Reads and writes the proofs of the invoices of a business on its server.
class SupabaseGoodsProofsRepository implements GoodsProofsRepository {
  const SupabaseGoodsProofsRepository(this._client);

  final SupabaseClient _client;

  /// [day] as the server takes a day.
  static String _day(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  @override
  Future<InvoiceGoodsProofs> ofInvoice(String workspaceId, String invoiceId) async => InvoiceGoodsProofs.of(
    await _client.rpc<Object?>('invoice_goods_proofs_v1', params: {'p_workspace_id': workspaceId, 'p_invoice_id': invoiceId}),
  );

  @override
  Future<InvoiceGoodsProofs> record(String workspaceId, String invoiceId, GoodsProofEntry entry) async => InvoiceGoodsProofs.of(
    await _client.rpc<Object?>('record_goods_proof_v1', params: {
      'p_workspace_id': workspaceId,
      'p_invoice_id': invoiceId,
      'p_to': entry.to,
      'p_kind': entry.kind.wire,
      'p_issuer': entry.issuer,
      'p_reference': entry.reference,
      'p_paper_on': _day(entry.paperOn),
      'p_note': entry.note,
    }),
  );

  @override
  Future<InvoiceGoodsProofs> withdraw(String workspaceId, String proofId, String reason) async => InvoiceGoodsProofs.of(
    await _client.rpc<Object?>('withdraw_goods_proof_v1', params: {'p_workspace_id': workspaceId, 'p_proof_id': proofId, 'p_reason': reason}),
  );

  @override
  Future<List<InvoiceProofsWaiting>> missing(String workspaceId) async => [
    for (final row in (await _client.rpc<Object?>('goods_proofs_missing_v1', params: {'p_workspace_id': workspaceId}))! as List<Object?>)
      if (JsonReader.of(row, context: 'goods proofs missing') case final r)
        (
          invoiceId: r.string('invoice_id'),
          number: r.stringOr('number'),
          customer: r.stringOr('customer'),
          day: r.dateTimeOrNull('day'),
          due: r.isTrue('due'),
        ),
  ];
}
