// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The further VAT numbers of customers over the server's functions, which hold every rule.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/customer_vat_number.dart';

/// Reads and writes the further VAT numbers on the server.
class SupabaseCustomerVatNumberRepository implements CustomerVatNumberRepository {
  const SupabaseCustomerVatNumberRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<CustomerVatNumbers> numbers(String workspaceId, String subjectId) async => CustomerVatNumbers.of(
    await _client.rpc<Object?>('customer_vat_numbers_v1', params: {'p_workspace_id': workspaceId, 'p_subject': subjectId}),
  );

  @override
  Future<CustomerVatNumbers> save(String workspaceId, String subjectId, String vatId) async => CustomerVatNumbers.of(
    await _client.rpc<Object?>(
      'save_customer_vat_number_v1',
      params: {'p_workspace_id': workspaceId, 'p_subject': subjectId, 'p_vat_id': vatId},
    ),
  );

  @override
  Future<CustomerVatNumbers> remove(String workspaceId, String subjectId, String numberId) async => CustomerVatNumbers.of(
    await _client.rpc<Object?>(
      'remove_customer_vat_number_v1',
      params: {'p_workspace_id': workspaceId, 'p_subject': subjectId, 'p_number_id': numberId},
    ),
  );
}
