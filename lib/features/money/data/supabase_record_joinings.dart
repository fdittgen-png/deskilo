// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Joining two records over the commands of the server.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/app_failure_from.dart';
import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_names.dart';
import '../../../core/parties/record_joining.dart';

/// The joinings of a business as its server keeps them. A write is never sent again by itself: the page offers it.
class SupabaseRecordJoinings implements RecordJoinings {
  const SupabaseRecordJoinings(this._client);

  final SupabaseClient _client;

  @override
  Future<RecordJoinPreview> preview(String workspaceId, {required String one, required String other}) async =>
      RecordJoinPreview.fromJson(
        await _typed(
          () => _client.rpc<Object?>(
            'records_join_preview_v1',
            params: {'p_workspace': workspaceId, 'p_one': one, 'p_other': other},
          ),
        ),
      );

  @override
  Future<RecordJoined> join(
    String workspaceId, {
    required String stays,
    required String goes,
    required String revision,
    required String requestId,
  }) async => RecordJoined.fromJson(
    await _typed(
      () => _client.rpc<Object?>(
        'records_join_v1',
        params: {
          'p_workspace': workspaceId,
          'p_stays': stays,
          'p_goes': goes,
          'p_revision': revision,
          'p_request_id': requestId,
        },
      ),
    ),
  );

  @override
  Future<void> separate(String workspaceId, {required String joiningId, required String requestId}) => _typed(
    () => _client.rpc<Object?>(
      'records_separate_v1',
      params: {'p_workspace': workspaceId, 'p_joining': joiningId, 'p_request_id': requestId},
    ),
  );

  @override
  Future<List<RecordJoining>> open(String workspaceId) async {
    final joined = _joined(workspaceId, 'id, member_number');
    final rows = await fetchAllPages(
      table: 'record_joinings',
      build: () => _client
          .from('record_joinings')
          .select('id, stays_id, goes_id, joined_by, joined_at')
          .eq('workspace_id', workspaceId)
          .isFilter('separated_at', null)
          .order('joined_at', ascending: false)
          .order('id', ascending: true),
    );
    final numbers = {for (final row in await joined) row['id']: '${row['member_number'] ?? ''}'};
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: 'record_joinings') case final r)
          (
            id: r.string('id'),
            stays: r.string('stays_id'),
            goes: r.string('goes_id'),
            number: numbers[r.string('goes_id')] ?? '',
            by: r.stringOrNull('joined_by'),
            at: r.dateTime('joined_at'),
          ),
    ];
  }

  @override
  Future<Map<String, String>> joinedInto(String workspaceId) async => {
    for (final row in await _joined(workspaceId, 'id, joined_into')) row['id'] as String: row['joined_into'] as String,
  };

  /// The records that went into another one, with their [columns].
  Future<List<Map<String, Object?>>> _joined(String workspaceId, String columns) => fetchAllPages(
    table: ServerTable.members,
    build: () => _client
        .from(ServerTable.members)
        .select(columns)
        .eq('workspace_id', workspaceId)
        .not('joined_into', 'is', null)
        .order('id', ascending: true),
  );

  /// Runs [body]; what fails is thrown as the failure the app knows, with the server's code and detail.
  static Future<T> _typed<T>(Future<T> Function() body) async {
    try {
      return await body();
    } catch (e, st) {
      Error.throwWithStackTrace(appFailureFrom(e), st);
    }
  }
}
