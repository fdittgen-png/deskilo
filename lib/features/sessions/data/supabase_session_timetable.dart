// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the timetable of a business: its entries read from their table, written through the server's command
// (1074, session_entry_save), which makes their sessions in the same transaction; how many weeks ahead, in its setting.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/paged_fetch.dart' show fetchAllPages;
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/trace/trace_logger.dart';
import '../domain/first_class.dart';
import '../domain/session_leaders.dart';
import '../domain/session_timetable.dart';
import 'supabase_session_booking.dart' show sessionBookingsTable, sessionsTable;

const _entries = 'session_timetable_entries';
const _settings = 'session_settings';

/// An entry with the course it gives, read in one answer.
const _entryColumns = '*, session_course_series(title, occurrences, price_minor)';

class SupabaseSessionTimetable implements SessionTimetableRepository {
  SupabaseSessionTimetable(this._client);

  final SupabaseClient _client;

  @override
  Future<List<TimetableEntry>> entries(String workspaceId) async {
    final rows = await fetchAllPages(
      table: _entries,
      build: () => _client
          .from(_entries)
          .select(_entryColumns)
          .eq('workspace_id', workspaceId)
          .order('weekday', ascending: true)
          .order('starts_local', ascending: true)
          .order('id', ascending: true),
    );
    return [for (final row in rows) TimetableEntry.fromRow(row)];
  }

  @override
  Future<TimetableSaved> saveEntry(
    String workspaceId,
    TimetableEntryDraft draft, {
    String? id,
    int? expectedRevision,
  }) async {
    final answer = await _client.rpc<Object?>(
      'session_entry_save',
      params: {
        'p_workspace_id': workspaceId,
        'p_entry_id': id,
        'p_expected_revision': expectedRevision,
        'p_entry': draft.toPayload(),
      },
    );
    return TimetableSaved.fromJson((answer as Map).cast<String, Object?>());
  }

  @override
  Future<TimetableSaved> saveFirstClass(String workspaceId, FirstClass draft, {required String requestId}) async {
    final answer = await _client.rpc<Object?>(
      'session_first_class_v1',
      params: {'p_workspace_id': workspaceId, 'p_request_id': requestId, 'p_class': draft.toPayload()},
    );
    return firstClassSaved((answer as Map).cast<String, Object?>());
  }

  @override
  Future<EntryLeaders?> leadersOf(String workspaceId, String entryId, {DateTime? on}) async {
    try {
      return EntryLeaders.fromJson(
        await _client.rpc<Object?>(
          'session_entry_leaders_v1',
          params: {
            'p_workspace_id': workspaceId,
            'p_entry_id': entryId,
            'p_recurrence_date': on == null ? null : isoDay(on),
          },
        ),
      );
    } on Object catch (e, st) {
      if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
      // a server of before the leaders: the caller goes on with the lead alone
      TraceLogger.instance.log(TraceLevel.debug, 'sessions', 'the server knows no leaders', error: e, stackTrace: st);
      return null;
    }
  }

  /// #3631 -- the sessions of the entry from [from] on, then those of them somebody holds a place in (a booking not
  /// cancelled, as session_generate counts it): both tables are read by whoever manages the services.
  @override
  Future<int> bookedAhead(String workspaceId, String entryId, DateTime from) async {
    final sessions = await fetchAllPages(
      table: sessionsTable,
      build: () => _client
          .from(sessionsTable)
          .select('id')
          .eq('workspace_id', workspaceId)
          .eq('entry_id', entryId)
          .eq('state', 'scheduled')
          .gte('starts_at', from.toUtc().toIso8601String())
          .order('id', ascending: true),
    );
    final ids = [for (final row in sessions) row['id'] as String];
    if (ids.isEmpty) return 0;
    final bookings = await fetchAllPages(
      table: sessionBookingsTable,
      build: () => _client
          .from(sessionBookingsTable)
          .select('id, session_id')
          .eq('workspace_id', workspaceId)
          .inFilter('session_id', ids)
          .neq('state', 'cancelled')
          .order('id', ascending: true),
    );
    return {for (final row in bookings) row['session_id']}.length;
  }

  @override
  Future<int> weeksAhead(String workspaceId) async {
    final answer = await _client.rpc<Object?>(
      'session_weeks_ahead',
      params: {'p_workspace_id': workspaceId},
    );
    return (answer as num).toInt();
  }

  @override
  Future<void> setWeeksAhead(String workspaceId, int weeks) => _client
      .from(_settings)
      .upsert({'workspace_id': workspaceId, 'generate_weeks_ahead': weeks});
}
