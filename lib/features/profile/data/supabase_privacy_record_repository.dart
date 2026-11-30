// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4534 -- the retention policies and data stores of a business, read from their tables and kept through the four commands.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/privacy_records.dart';

class SupabasePrivacyRecordRepository implements PrivacyRecordRepository {
  SupabasePrivacyRecordRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<RetentionPolicy>> policies(String workspaceId) async {
    final rows = await fetchAllPages(
      table: 'retention_policies',
      build: () => _client
          .from('retention_policies')
          .select('id, name, period_months, basis, retired_at')
          .eq('workspace_id', workspaceId)
          .order('id', ascending: true),
    );
    return [for (final row in rows) RetentionPolicy.fromJson(row)];
  }

  @override
  Future<List<PrivacyDataStore>> stores(String workspaceId) async {
    final rows = await fetchAllPages(
      table: 'privacy_data_stores',
      build: () => _client
          .from('privacy_data_stores')
          .select('id, name, purpose, retention_policy_id, retired_at')
          .eq('workspace_id', workspaceId)
          .order('id', ascending: true),
    );
    return [for (final row in rows) PrivacyDataStore.fromJson(row)];
  }

  @override
  Future<void> savePolicy(
    String workspaceId, {
    String? id,
    required String name,
    required int? periodMonths,
    required String basis,
    required String requestId,
  }) => _client.rpc<Object?>('retention_policy_save_v1', params: {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_policy': <String, Object?>{'id': ?id, 'name': name, 'period_months': periodMonths, 'basis': basis},
  });

  @override
  Future<void> saveStore(
    String workspaceId, {
    String? id,
    required String name,
    required String purpose,
    required String? policyId,
    required String requestId,
  }) => _client.rpc<Object?>('privacy_data_store_save_v1', params: {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_store': <String, Object?>{'id': ?id, 'name': name, 'purpose': purpose, 'retention_policy_id': policyId},
  });

  @override
  Future<void> setPolicyRetired(String workspaceId, String id, {required bool retired, required String requestId}) =>
      _retire('retention_policy_retire_v1', workspaceId, id, retired, requestId);

  @override
  Future<void> setStoreRetired(String workspaceId, String id, {required bool retired, required String requestId}) =>
      _retire('privacy_data_store_retire_v1', workspaceId, id, retired, requestId);

  Future<void> _retire(String rpc, String workspaceId, String id, bool retired, String requestId) =>
      _client.rpc<Object?>(rpc, params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_id': id,
        'p_retired': retired,
      });
}
