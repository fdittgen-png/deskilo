// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person supplies about goods that cross a border, over the server's functions. Every rule is the server's.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/goods_abroad.dart';

/// Sends the confirmation of the home VAT and a missing country to the server.
class SupabaseGoodsAbroadRepository implements GoodsAbroadRepository {
  const SupabaseGoodsAbroadRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<GoodsAbroad?> ofFreeInvoice(String workspaceId, String subjectId) async => GoodsAbroad.ofFreeInvoice(
    await _client.rpc<Object?>('goods_abroad_facts_v1', params: {'p_workspace_id': workspaceId, 'p_subject': subjectId}),
  );

  @override
  Future<List<GoodsHomeVatSaid>> saidOnInvoice(String workspaceId, String invoiceId) async => GoodsAbroad.saidOf(
    await _client.rpc<Object?>(
      'invoice_goods_home_vat_v1',
      params: {'p_workspace_id': workspaceId, 'p_invoice_id': invoiceId},
    ),
  );

  @override
  Future<void> sayHomeVat(
    GoodsDocument document, {
    required String from,
    required String to,
    required GoodsSender? sender,
    required String reason,
  }) => _client.rpc<Object?>('record_goods_home_vat_v1', params: {
    'p_workspace_id': document.workspaceId,
    'p_kind': document.isOrder ? 'order' : 'quote',
    'p_document_id': document.id,
    'p_from': from,
    'p_to': to,
    'p_sender': sender?.wire,
    'p_reason': reason,
  });

  @override
  Future<void> giveCountry(GoodsDocument document, String country, {String? addressId}) =>
      _client.rpc<Object?>('supply_customer_country_v1', params: {
        'p_workspace_id': document.workspaceId,
        'p_subject': document.subjectId,
        'p_country': country,
        'p_address_id': addressId,
      });
}
