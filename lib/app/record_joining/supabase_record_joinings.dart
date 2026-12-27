// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Joining two records over the commands of the server.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/codes/dk_code.dart';
import '../../core/data/paged_fetch.dart';
import '../../core/parties/record_joining.dart';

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
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: 'record_joinings') case final r)
          (
            id: r.string('id'),
            stays: r.string('stays_id'),
            goes: r.string('goes_id'),
            by: r.stringOrNull('joined_by'),
            at: r.dateTime('joined_at'),
          ),
    ];
  }

  @override
  Future<Map<String, String>> joinedInto(String workspaceId) async {
    final rows = await fetchAllPages(
      table: 'members',
      build: () => _client
          .from('members')
          .select('id, joined_into')
          .eq('workspace_id', workspaceId)
          .not('joined_into', 'is', null)
          .order('id', ascending: true),
    );
    return {for (final row in rows) row['id'] as String: row['joined_into'] as String};
  }

  /// Runs [body] and gives the three answers of the joining their type; any other failure passes through untouched.
  static Future<T> _typed<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PostgrestException catch (e, st) {
      // trace-exempt: a refusal is rethrown typed with its stack; a failure that is not one passes through untouched.
      final Exception? refusal = switch (e.code) {
        DkCode.dku22 => RecordJoinRefused(_named(e.details, 'reasons')),
        DkCode.dku23 => const RecordJoinStale(),
        DkCode.dku24 => RecordJoinUsed(_named(e.details, 'used')),
        _ => null,
      };
      if (refusal == null) rethrow;
      Error.throwWithStackTrace(refusal, st);
    }
  }

  /// The list [key] in the detail of a refusal; empty where the server gave none, and the page then speaks in general words.
  static List<String> _named(Object? details, String key) {
    try {
      final json = details is String ? jsonDecode(details) : details;
      return json is Map && json[key] is List ? [for (final x in json[key] as List) '$x'] : const [];
    } on FormatException {
      return const [];
    }
  }
}
