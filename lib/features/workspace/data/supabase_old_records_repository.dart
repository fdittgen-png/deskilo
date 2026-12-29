// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question about the old records of a business that moved, on the server it left.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/business_old_records.dart';

/// Speaks to the server the business was on.
class SupabaseOldRecordsRepository implements OldRecordsRepository {
  const SupabaseOldRecordsRepository(this._client);

  final SupabaseClient _client;

  @override
  String get serverName => Uri.parse(_client.rest.url).authority;

  @override
  Future<OldRecords> read(String workspaceId) async =>
      OldRecords.fromJson(await _client.rpc<Object?>('business_old_records_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<OldRecordsFile> file(String workspaceId) async =>
      OldRecordsFile.fromJson(await _client.rpc<Object?>('business_old_records_file_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<void> fileDone(String workspaceId, int? lines) =>
      _client.rpc<Object?>('business_old_records_file_done_v1', params: {'p_workspace_id': workspaceId, 'p_lines': lines});

  @override
  Future<OldRecords> answer(String workspaceId, {required bool yes, String name = ''}) async => OldRecords.fromJson(
    await _client.rpc<Object?>('business_old_records_answer_v1', params: {'p_workspace_id': workspaceId, 'p_yes': yes, 'p_name': name}),
  );
}
