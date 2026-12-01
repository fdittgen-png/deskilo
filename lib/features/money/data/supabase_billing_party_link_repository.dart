// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the billing customer's link to the business it is, over the RPCs of
// 1048. A server refusal becomes a typed [BillingPartyLinkRefusal]; a
// transport failure passes through untouched (a write is never retried here).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../domain/billing_party_link.dart';

class SupabaseBillingPartyLinkRepository implements BillingPartyLinkRepository {
  const SupabaseBillingPartyLinkRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<BillingPartyLink>> linksOf(String workspaceId) async {
    final rows = await _client
        .from('billing_party_links')
        .select(
          'id, member_id, target_workspace_id, state, requested_at, decided_at, revoked_at',
        )
        .eq('workspace_id', workspaceId)
        .order('requested_at', ascending: false);
    return [for (final row in rows) BillingPartyLink.fromJson(row)];
  }

  @override
  Future<List<AskedBillingPartyLink>> askedOf(String workspaceId) async {
    final rows = await _asRefusal(
      () => _client.rpc<Object?>(
        'billing_party_links_asked_v1',
        params: {'p_workspace_id': workspaceId},
      ),
    );
    if (rows is! List) return const [];
    return [for (final row in rows) AskedBillingPartyLink.fromJson(row)];
  }

  @override
  Future<BillingPartyLink> request(
    String workspaceId,
    String subjectId,
    String targetWorkspaceId,
    String requestId,
  ) async {
    final answer = await _asRefusal(
      () => _client.rpc<Object?>(
        'request_billing_party_link_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_member_id': subjectId,
          'p_target_workspace_id': targetWorkspaceId,
          'p_request_id': requestId,
        },
      ),
    );
    final row = Map<String, Object?>.of(answer! as Map<String, Object?>);
    return BillingPartyLink.fromJson(row..['member_id'] = subjectId);
  }

  @override
  Future<void> decide(String linkId, {required bool accept}) => _asRefusal(
    () => _client.rpc<Object?>(
      'decide_billing_party_link_v1',
      params: {'p_link_id': linkId, 'p_accept': accept},
    ),
  );

  @override
  Future<void> revoke(String linkId) => _asRefusal(
    () => _client.rpc<Object?>(
      'revoke_billing_party_link_v1',
      params: {'p_link_id': linkId},
    ),
  );

  /// The refusals of 1048, by code: the right DKN01 (DKU02 for an assistant),
  /// the business that cannot be asked DKU06, the unknown customer or link
  /// DKU04, the decided link DKD01 and the reused request id DKU07.
  Future<T> _asRefusal<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PostgrestException catch (e, st) {
      // trace-exempt: a refusal is rethrown typed with its cause and stack; a
      // failure that is not one passes through untouched.
      final kind = switch (e.code) {
        DkCode.dkn01 || DkCode.dku02 => BillingPartyLinkRefusalKind.notAllowed,
        DkCode.dku06 => BillingPartyLinkRefusalKind.unknownBusiness,
        DkCode.dku04 => BillingPartyLinkRefusalKind.unknown,
        DkCode.dkd01 => BillingPartyLinkRefusalKind.alreadyDecided,
        DkCode.dku07 => BillingPartyLinkRefusalKind.conflict,
        _ => null,
      };
      if (kind == null) rethrow;
      Error.throwWithStackTrace(BillingPartyLinkRefusal(kind, cause: e), st);
    }
  }
}
