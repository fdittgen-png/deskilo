// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The contacts of a business's customers and the persons an order may name,
// read and kept through the server's functions: the list, the three commands
// and the suggestions. Every rule is the server's; this side sends and reads.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/customer_contact.dart';

/// The contacts of the customers on the server.
class SupabaseCustomerContactRepository implements CustomerContactRepository {
  SupabaseCustomerContactRepository(this._client);

  final SupabaseClient _client;

  /// The rows of a list answer, each read by [read]; none for an answer that is no list.
  static List<T> _rows<T>(Object? answer, T Function(Object? row) read) =>
      answer is List ? [for (final row in answer) read(row)] : const [];

  @override
  Future<List<CustomerContact>> contacts(String workspaceId, String subjectId) async => _rows(
    await _client.rpc<Object?>('customer_contacts_v1', params: {'p_workspace_id': workspaceId, 'p_subject': subjectId}),
    CustomerContact.fromJson,
  );

  @override
  Future<CustomerContact> save(String workspaceId, CustomerContactDraft draft, {required String requestId}) async =>
      CustomerContact.fromJson(
        await _client.rpc<Object?>('customer_contact_save_v1', params: {
          'p_workspace_id': workspaceId,
          'p_request_id': requestId,
          'p_contact': draft.toWire(),
        }),
      );

  @override
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    await _client.rpc<Object?>('customer_contact_retire_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_id': id,
      'p_retired': retired,
    });
  }

  @override
  Future<void> erase(String workspaceId, String id, {required String requestId}) async {
    await _client.rpc<Object?>('customer_contact_erase_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_id': id,
    });
  }

  @override
  Future<List<OrderContactSuggestion>> suggestions(String workspaceId, String subjectId) async => _rows(
    await _client.rpc<Object?>(
      'order_contact_suggestions_v1',
      params: {'p_workspace_id': workspaceId, 'p_subject': subjectId},
    ),
    OrderContactSuggestion.fromJson,
  );
}
