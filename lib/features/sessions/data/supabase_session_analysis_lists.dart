// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lists behind the figures on classes, read from the server.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_analysis_lists.dart';

/// Reads the two lists by their functions; what they refuse is thrown on, never an empty list.
class SupabaseSessionAnalysis implements SessionAnalysisPort {
  SupabaseSessionAnalysis(this._client);

  final SupabaseClient _client;

  Future<Object?> _read(String function, String workspaceId) => retryTransient(
    function,
    () => _client.rpc<Object?>(function, params: {'p_workspace_id': workspaceId}),
  );

  @override
  Future<ClassesAhead> classesAhead(String workspaceId) async =>
      ClassesAhead.fromJson(await _read('class_places_ahead_v1', workspaceId));

  @override
  Future<PassesEnding> passesEnding(String workspaceId) async =>
      PassesEnding.fromJson(await _read('passes_ending_v1', workspaceId));
}
