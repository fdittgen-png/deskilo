// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The addresses of the billing customers over the server's functions. Every rule
// is the server's; this side sends and reads.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/customer_address.dart';

/// The customers' addresses on the server.
class SupabaseCustomerAddressRepository implements CustomerAddressRepository {
  const SupabaseCustomerAddressRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<CustomerAddress>> addresses(String workspaceId, String subjectId) async {
    final rows = await _client.rpc<Object?>(
      'customer_addresses_v1',
      params: {'p_workspace_id': workspaceId, 'p_subject': subjectId},
    );
    return rows is List ? [for (final row in rows) CustomerAddress.fromJson(row)] : const [];
  }

  @override
  Future<CustomerAddress> save(
    String workspaceId,
    String subjectId,
    CustomerAddressDraft draft, {
    CustomerAddress? existing,
    required String requestId,
  }) async => CustomerAddress.fromJson(
    await _client.rpc<Object?>('save_customer_address_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_subject': subjectId,
      'p_address': {
        if (existing != null) ...{'id': existing.id, 'revision': existing.revision},
        ...draft.toWire(),
      },
    }),
  );

  @override
  Future<void> setArchived(
    String workspaceId,
    CustomerAddress address, {
    required bool archived,
    required String requestId,
  }) async {
    await _client.rpc<Object?>('archive_customer_address_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_id': address.id,
      'p_archived': archived,
      'p_expected_revision': address.revision,
    });
  }
}
