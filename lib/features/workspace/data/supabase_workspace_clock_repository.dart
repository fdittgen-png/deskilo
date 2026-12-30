// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The date of a test business on its own server.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/server_names.dart';
import '../../../core/time/real_moment.dart';
import '../domain/workspace_clock.dart';

/// Speaks to the server the business is on.
class SupabaseWorkspaceClockRepository implements WorkspaceClockRepository {
  const SupabaseWorkspaceClockRepository(this._clientOf);

  /// The client of the server a business is on.
  final SupabaseClient Function(String workspaceId) _clientOf;

  @override
  Future<WorkspaceClock> read(String workspaceId) async =>
      WorkspaceClock.fromJson(await _clientOf(workspaceId).rpc<Object?>('workspace_clock_v1', params: {'p_workspace_id': workspaceId}));

  // Read with GET: right after a new date the call may still carry the one before it, and the server refuses that for everything but a read.
  @override
  Future<ClockHistory> history(String workspaceId) async => ClockHistory.fromJson(
    await _clientOf(workspaceId).rpc<Object?>('workspace_clock_days_v1', params: {'p_workspace_id': workspaceId}, get: true),
  );

  @override
  Future<DateTime?> madeAt(String workspaceId, MadeRecord record, String id) async {
    // the rules of the table decide who reads it, as for the record itself
    // consumer-contract: invoices, customer_orders, payment_intents, reservations
    final row = await _clientOf(workspaceId).from(_tableOf(record)).select('created_datetime').eq('id', id).maybeSingle();
    return row == null ? null : JsonReader.of(row, context: 'created_datetime').dateTimeOrNull('created_datetime');
  }

  /// The table a [record] stands in.
  static String _tableOf(MadeRecord record) => switch (record) {
    MadeRecord.invoice => ServerTable.invoices,
    MadeRecord.order => ServerTable.customerOrders,
    MadeRecord.onlinePayment => ServerTable.paymentIntents,
    MadeRecord.booking => ServerTable.reservations,
  };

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
