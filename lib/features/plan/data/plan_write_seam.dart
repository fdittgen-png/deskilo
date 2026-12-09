// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What every write of the plan's server side shares: the client it writes
// through, and the cache it drops after a write so the next read is
// network-true. The writes are mixins on it, one per concern; the repository
// supplies both.
import 'package:supabase_flutter/supabase_flutter.dart';

mixin PlanWriteSeam {
  SupabaseClient get planClient;

  /// Drops the cached plan and levels after a write.
  Future<void> bustPlanCache();

  /// #587 — a level, office, desk or seat deleted through the owner-only RPC,
  /// which snapshots the reservations naming it into their audit text before
  /// the delete cascades.
  Future<void> deletePlanObject(String kind, String id) async {
    await planClient.rpc<void>(
      'delete_plan_object',
      params: {'p_kind': kind, 'p_id': id},
    );
    await bustPlanCache();
  }
}
