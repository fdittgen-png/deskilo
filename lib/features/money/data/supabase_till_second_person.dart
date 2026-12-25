// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The server's second person at the till (counter_second_person_approvers_v1, counter_second_person_approve_v1).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_names.dart';
import '../domain/till_discount_approval.dart';
import '../domain/till_second_person.dart';

/// Asks the business's server who may approve, and for their approval.
class SupabaseTillSecondPerson implements TillSecondPersonPort {
  SupabaseTillSecondPerson(this._client);

  final SupabaseClient _client;

  @override
  Future<List<TillApprover>> secondPersons(String workspaceId, TillSecondPersonAction action) async => tillApproversOf(
    await _client.rpc<Object?>('counter_second_person_approvers_v1', params: {'p_workspace_id': workspaceId, 'p_action': action.wire}),
  );

  @override
  Future<List<TillDecidedAlone>> decidedAlone(String workspaceId, {required DateTime from, required DateTime until}) async {
    final rows = await fetchAllPages(
      table: ServerTable.events,
      build: () => _client
          .from(ServerTable.events)
          .select('id, payload, decided_at, actor_member_id')
          .eq('workspace_id', workspaceId)
          .eq('type', 'sole_decision')
          .gte('decided_at', from.toUtc().toIso8601String())
          .lt('decided_at', until.toUtc().toIso8601String())
          .order('decided_at', ascending: true)
          .order('id', ascending: true),
    );
    return [
      for (final row in rows)
        ?TillDecidedAlone.of(
          row['payload'],
          at: DateTime.parse(row['decided_at'] as String),
          memberId: row['actor_member_id'] as String? ?? '',
        ),
    ];
  }

  @override
  Future<TillApproval> approveSecond(
    String workspaceId,
    TillSecondPersonAsk ask, {
    required String approverMemberId,
    required String pin,
  }) async => tillApprovalOf(
    await _client.rpc<Object?>('counter_second_person_approve_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': ask.requestId,
      'p_action': ask.action.wire,
      'p_subject_id': ask.subjectId,
      'p_amount_minor': ask.amountMinor,
      'p_approver_member_id': approverMemberId,
      'p_pin': pin,
    }),
  );
}
