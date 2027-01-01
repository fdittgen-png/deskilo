// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3673 — the customer statement read from the server: one call, one
// snapshot with its cutoff (customer_statement_v1, 0731); #3839 — a period
// (customer_statement_period_v1, 0751).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/time/business_day.dart';
import '../domain/customer_statement.dart';
import 'workspace_timezone_read.dart';

class SupabaseCustomerStatementReader implements CustomerStatementReader {
  SupabaseCustomerStatementReader(this._client);

  final SupabaseClient _client;

  @override
  Future<CustomerStatement> read(
    String workspaceId,
    String memberId,
    DateTime asOf,
  ) async {
    final raw = await _client.rpc<Object?>(
      'customer_statement_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_member_id': memberId,
        'p_as_of': isoDay(asOf),
      },
    );
    final timezone = await workspaceTimezone(_client, workspaceId);
    return CustomerStatement.fromJson(raw, clock: (moment) => onBusinessClock(moment, timezone));
  }

  @override
  Future<CustomerStatementPeriod> period(
    String workspaceId,
    String memberId,
    DateTime from,
    DateTime to,
  ) async => CustomerStatementPeriod.fromJson(
    await _client.rpc<Object?>(
      'customer_statement_period_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_member_id': memberId,
        'p_from': isoDay(from),
        'p_to': isoDay(to),
      },
    ),
  );
}
