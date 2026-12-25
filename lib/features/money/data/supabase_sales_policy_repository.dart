// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/sales_policy.dart';

/// The policies of a business, its groups and its customers, read and set by the server's functions. A refusal is thrown
/// as the server sent it.
class SupabaseSalesPolicyRepository implements SalesPolicyRepository {
  const SupabaseSalesPolicyRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<PartialDelivery> partialDelivery(String workspaceId, SalesPolicyScope scope, String? id) async =>
      PartialDelivery.fromPolicies(await _read(workspaceId, scope, id));

  @override
  Future<PartialDelivery> deliveryCharges(String workspaceId, SalesPolicyScope scope, String? id) async =>
      PartialDelivery.chargesFromPolicies(await _read(workspaceId, scope, id));

  /// Every policy of one level, as the server answers them together.
  Future<Object?> _read(String workspaceId, SalesPolicyScope scope, String? id) =>
      _client.rpc<Object?>('sales_policies_v1', params: {
        'p_workspace_id': workspaceId,
        'p_scope': scope.name,
        'p_id': id,
      });

  @override
  Future<void> setPartialDelivery(
    String workspaceId,
    SalesPolicyScope scope,
    String id, {
    required bool? allowed,
  }) async {
    await _client.rpc<Object?>('set_sales_policy_v1', params: {
      'p_workspace_id': workspaceId,
      'p_scope': scope.name,
      'p_id': id,
      'p_policy': SalesPolicies.partialDeliveryKey,
      'p_allowed': allowed,
    });
  }
}
