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
}
