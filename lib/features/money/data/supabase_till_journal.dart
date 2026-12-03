// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/till_journal.dart';
import '../domain/till_journal_period.dart';

/// #4371 -- the French till journal's closes and archives behind the port. A refusal is thrown as the server sent it
/// (`knownRefusalText` reads its code and reason); an answer of the wrong shape throws.
class SupabaseTillJournal implements TillJournalPort {
  SupabaseTillJournal(this._client);

  final SupabaseClient _client;

  Future<Object?> _call(String fn, Map<String, Object?> params) async {
    try {
      return await _client.rpc<Object?>(fn, params: params);
    } on PostgrestException catch (e, stack) {
      TraceLogger.instance.warn(
        'money',
        'the till journal was refused: ${e.code}',
        stackTrace: stack,
      );
      rethrow;
    }
  }

  @override
  Future<List<TillPeriodClose>> closes(String workspaceId) async {
    final rows = await _client
        .from('counter_journal_entries')
        .select('id, kind, body, position, hash, signature')
        .eq('workspace_id', workspaceId)
        .eq('stream', 'business')
        .inFilter('kind', [
          TillJournalKind.monthClose.wire,
          TillJournalKind.yearClose.wire,
        ])
        .order('position', ascending: false);
    return [for (final row in rows) ?TillPeriodClose.fromRow(row)];
  }

  @override
  Future<TillPeriodClose> closePeriod(
    String workspaceId, {
    required String requestId,
    required TillPeriodKind kind,
    required String period,
  }) async => TillPeriodClose.fromAnswer(
    await _call('counter_period_close_v1', {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_kind': kind.wire,
      'p_period': period,
    }),
    kind,
  );

  @override
  Future<TillJournalArchiveData> archive(
    String workspaceId,
    String closeEntryId,
  ) async => TillJournalArchiveData.fromAnswer(
    await _call('counter_journal_archive_v1', {
      'p_workspace_id': workspaceId,
      'p_close_entry_id': closeEntryId,
    }),
  );
}
