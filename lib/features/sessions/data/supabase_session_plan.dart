// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner reads the week's sessions from their table (1065), with their service's name; every
// member reads the business's sessions (sessions_select), the planner's route asks the right to manage the services.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_plan.dart';

/// A week holds far fewer; the cap keeps a runaway read bounded.
const _rowCap = 2000;

class SupabaseSessionPlan implements SessionPlanReader {
  SupabaseSessionPlan(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async {
    final rows = await retryTransient(
      'session_plan_week',
      () => _client
          .from('sessions')
          .select('id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, state, revision, services(name)')
          .eq('workspace_id', workspaceId)
          .neq('state', PlannedSessionState.draft.wire)
          .gte('starts_at', from.toUtc().toIso8601String())
          .lt('starts_at', to.toUtc().toIso8601String())
          .order('starts_at', ascending: true)
          .limit(_rowCap),
    );
    return [for (final row in rows) PlannedSession.fromRow(row)];
  }
}
