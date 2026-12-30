// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The date of a test business on its own server.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/workspace_clock.dart';

/// Speaks to the server the business is on.
class SupabaseWorkspaceClockRepository implements WorkspaceClockRepository {
  const SupabaseWorkspaceClockRepository(this._clientOf);

  /// The client of the server a business is on.
  final SupabaseClient Function(String workspaceId) _clientOf;

  @override
  Future<WorkspaceClock> read(String workspaceId) async =>
      WorkspaceClock.fromJson(await _clientOf(workspaceId).rpc<Object?>('workspace_clock_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<ClockHistory> history(String workspaceId) async =>
      ClockHistory.fromJson(await _clientOf(workspaceId).rpc<Object?>('workspace_clock_days_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<WorkspaceClock> choose(String workspaceId, DateTime local, {required int revision, bool runs = false, ClockHour? hour}) async =>
      WorkspaceClock.fromJson(await _clientOf(workspaceId).rpc<Object?>('set_workspace_clock_v1', params: {
        'p_workspace_id': workspaceId,
        // a local time without a zone: the server reads it in the zone of the business
        'p_local': DateTime.utc(local.year, local.month, local.day, local.hour, local.minute).toIso8601String().replaceFirst('Z', ''),
        'p_revision': revision,
        'p_runs': runs,
        'p_which': hour?.name,
      }));

  @override
  Future<WorkspaceClock> runDay(String workspaceId) async =>
      WorkspaceClock.fromJson(await _clientOf(workspaceId).rpc<Object?>('workspace_day_run_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<WorkspaceClock> reset(String workspaceId, {required int revision}) async => WorkspaceClock.fromJson(
    await _clientOf(workspaceId).rpc<Object?>('reset_workspace_clock_v1', params: {'p_workspace_id': workspaceId, 'p_revision': revision}),
  );
}
