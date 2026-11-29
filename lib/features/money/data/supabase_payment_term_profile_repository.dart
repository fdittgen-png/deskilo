// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4522 -- the payment-term profiles of a business, read from the table and kept through the two commands (1013); a member's own
// profile is read from its row and asked for through the validated request.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/payment_term_profile.dart';

class SupabasePaymentTermProfileRepository
    implements PaymentTermProfileRepository {
  SupabasePaymentTermProfileRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PaymentTermProfile>> profiles(String workspaceId) async {
    final rows = await fetchAllPages(
      table: 'payment_term_profiles',
      build: () => _client
          .from('payment_term_profiles')
          .select(
            'id, code, label, sort_order, built_in, is_default, retired_at, due_days, end_of_month, discount_percent, '
            'discount_days, late_penalty_rate, recovery_indemnity_minor, clauses',
          )
          .eq('workspace_id', workspaceId)
          .order('sort_order', ascending: true)
          .order('code', ascending: true),
    );
    return [for (final row in rows) PaymentTermProfile.fromJson(row)];
  }

  @override
  Future<PaymentTermProfile> save(
    String workspaceId, {
    String? id,
    required PaymentTermProfileDraft draft,
    required String requestId,
  }) async {
    final raw = await _client.rpc<Object?>(
      'payment_term_profile_save_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_profile': <String, Object?>{'id': ?id, ...draft.toJson()},
      },
    );
    return PaymentTermProfile.fromJson(raw);
  }

  @override
  Future<void> setRetired(
    String workspaceId,
    String id, {
    required bool retired,
    required String requestId,
  }) async {
    await _client.rpc<Object?>(
      'payment_term_profile_retire_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_id': id,
        'p_retired': retired,
      },
    );
  }

  @override
  Future<String?> memberProfileId(String workspaceId, String memberId) async {
    final row = await _client
        .from('members')
        .select('payment_term_profile_id')
        .eq('workspace_id', workspaceId)
        .eq('id', memberId)
        .maybeSingle();
    return row?['payment_term_profile_id'] as String?;
  }

  @override
  Future<Map<String, String>> memberProfiles(String workspaceId) async {
    final rows = await fetchAllPages(table: 'members', build: () => _client.from('members')
        .select('id, payment_term_profile_id')
        .eq('workspace_id', workspaceId)
        .not('payment_term_profile_id', 'is', null)
        .order('id', ascending: true));
    return {for (final r in rows) r['id'] as String: r['payment_term_profile_id'] as String};
  }

  @override
  Future<String> requestMemberProfile(
    String memberId, {
    required String? profileId,
    String reason = '',
  }) async {
    final id = await _client.rpc<Object?>(
      'request_payment_term_profile_change',
      params: {
        'p_member_id': memberId,
        'p_profile_id': profileId,
        'p_reason': reason,
      },
    );
    return id.toString();
  }
}
