// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the billing customer's link to the business it is, over the RPCs of
// 1048 and the link codes of 1059 (#4565). A refusal reaches the caller as the server raised it: the command door
// (runCommand) reads its code, and nothing is retried here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/billing_party_link.dart';
import '../domain/link_auto_accept.dart';

class SupabaseBillingPartyLinkRepository implements BillingPartyLinkRepository {
  const SupabaseBillingPartyLinkRepository(this._client);

  final SupabaseClient _client;

  /// A link as the seller reads it: its row, or the answer of a request.
  static BillingPartyLink _linkOf(JsonReader r, {String? subjectId}) =>
      BillingPartyLink(
        id: r.stringOrNull('link_id') ?? r.string('id'),
        subjectId: subjectId ?? r.string('member_id'),
        targetWorkspaceId: r.string('target_workspace_id'),
        state: BillingPartyLinkState.fromWire(r.stringOrNull('state')),
        requestedAt: r.dateTime('requested_at'),
        decidedAt: r.dateTimeOrNull('decided_at'),
        revokedAt: r.dateTimeOrNull('revoked_at'),
        business: r.stringOr('business'),
        autoAccept: LinkAutoAccept.of(r),
      );

  static AskedBillingPartyLink _askedOf(JsonReader r) => AskedBillingPartyLink(
    id: r.string('link_id'),
    seller: r.stringOr('seller'),
    match: linkMatchOf(r),
    customer: r.stringOr('customer'),
    state: BillingPartyLinkState.fromWire(r.stringOrNull('state')),
    requestedAt: r.dateTime('requested_at'),
    decidedAt: r.dateTimeOrNull('decided_at'),
    revokedAt: r.dateTimeOrNull('revoked_at'),
  );

  @override
  Future<List<BillingPartyLink>> linksOf(String workspaceId) async {
    // #4640 -- through its reader (1101): each link with the name of the
    // business that confirmed it, which the table does not let a seller read
    final rows = await _client.rpc<Object?>(
      'billing_party_links_v1',
      params: {'p_workspace_id': workspaceId},
    );
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        _linkOf(JsonReader.of(row, context: 'billing_party_links_v1')),
    ];
  }

  @override
  Future<List<AskedBillingPartyLink>> askedOf(String workspaceId) async {
    final rows = await _client.rpc<Object?>(
      'billing_party_links_asked_v1',
      params: {'p_workspace_id': workspaceId},
    );
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        _askedOf(
          JsonReader(
            Map<String, Object?>.from(row as Map),
            context: 'billing_party_links_asked_v1',
          ),
        ),
    ];
  }

  static BillingPartyLinkCode _codeOf(JsonReader r) => BillingPartyLinkCode(
    id: r.stringOrNull('code_id') ?? r.string('id'),
    createdAt: r.dateTime('created_at'),
    expiresAt: r.dateTime('expires_at'),
    revokedAt: r.dateTimeOrNull('revoked_at'),
    usedAt: r.dateTimeOrNull('used_at'),
  );

  @override
  Future<BillingPartyLink> request(
    String workspaceId,
    String subjectId,
    String code,
    String requestId,
  ) async {
    final answer = await _client.rpc<Object?>(
      'request_billing_party_link_by_code_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_member_id': subjectId,
        'p_code': code,
        'p_request_id': requestId,
      },
    );
    return _linkOf(
      JsonReader.of(answer, context: 'request_billing_party_link_by_code_v1'),
      subjectId: subjectId,
    );
  }

  @override
  Future<List<BillingPartyLinkCode>> codesOf(String workspaceId) async {
    final rows = await fetchAllPages(
      table: 'billing_party_link_codes',
      build: () => _client
          .from('billing_party_link_codes')
          .select('id, created_at, expires_at, revoked_at, used_at')
          .eq('workspace_id', workspaceId)
          .order('created_at', ascending: false)
          .order('id', ascending: true),
    );
    return [
      for (final row in rows)
        _codeOf(JsonReader(row, context: 'billing_party_link_codes')),
    ];
  }

  @override
  Future<MadeBillingPartyLinkCode> makeCode(
    String workspaceId,
    String requestId,
  ) async {
    final answer = await _client.rpc<Object?>(
      'make_billing_party_link_code_v1',
      params: {'p_workspace_id': workspaceId, 'p_request_id': requestId},
    );
    final r = JsonReader.of(answer, context: 'make_billing_party_link_code_v1');
    return (code: _codeOf(r), text: r.stringOrNull('code'));
  }

  @override
  Future<void> revokeCode(String codeId) => _client.rpc<Object?>(
    'revoke_billing_party_link_code_v1',
    params: {'p_code_id': codeId},
  );

  @override
  Future<MirrorOutcome> decide(
    String linkId, {
    required bool accept,
    MirrorChoice mirror = const MirrorChoice.none(),
  }) async {
    const fn = 'decide_billing_party_link_v1';
    final answer = await _client.rpc<Object?>(
      fn,
      params: {'p_link_id': linkId, 'p_accept': accept, 'p_mirror': mirror.wire},
    );
    return mirrorOutcomeOf(JsonReader.of(answer, context: fn));
  }

  @override
  Future<void> revoke(String linkId) => _client.rpc<Object?>(
    'revoke_billing_party_link_v1',
    params: {'p_link_id': linkId},
  );
}
