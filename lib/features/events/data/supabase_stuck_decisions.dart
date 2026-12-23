// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was never booked for people without an account, as one mixin composed
// into `SupabaseEventRepository`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/stuck_decisions_repository.dart';

/// Reads and settles it with the server's two commands.
mixin SupabaseStuckDecisions implements StuckDecisionsRepository {
  /// The client of the class this is mixed into.
  SupabaseClient get client;

  @override
  Future<List<StuckDecision>> fetchStuckDecisions(String workspaceId) async {
    final r = JsonReader.of(
      await client.rpc<Object?>(
        'stuck_decisions_v1',
        params: {'p_workspace_id': workspaceId},
      ),
      context: 'stuck decisions',
    );
    return r.objects(
      'people',
      (person) => StuckDecision(
        memberId: person.string('member_id'),
        charges: person.integer('charges'),
        chargesMinor: person.integer('charges_minor'),
        payments: person.integer('payments'),
        paymentsMinor: person.integer('payments_minor'),
        revision: person.string('revision'),
      ),
    );
  }

  @override
  Future<StuckSettlement> settleStuckDecision(
    String workspaceId,
    StuckDecision seen, {
    required bool book,
    required String requestId,
  }) async {
    final r = JsonReader.of(
      await client.rpc<Object?>(
        'stuck_decisions_settle_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_request_id': requestId,
          'p_member_id': seen.memberId,
          'p_revision': seen.revision,
          'p_book': book,
        },
      ),
      context: 'stuck decision',
    );
    return StuckSettlement(
      settled: r.integer('charges') + r.integer('payments'),
      stayed: r.integer('stayed'),
      waitsFor: r.strings('who'),
    );
  }
}
