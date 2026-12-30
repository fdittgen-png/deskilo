// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which bill takes a charge, and what stands on none, as the server says it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/charge_bills.dart';

/// Reads and moves charges through the server.
class SupabaseChargeBills implements ChargeBillPort {
  SupabaseChargeBills(this._client);

  final SupabaseClient _client;

  @override
  Future<ChargeMonth> monthOf(String workspaceId, {required String memberId, required String period}) async =>
      ChargeMonth.fromJson(await retryTransient(
        'member_charge_month_v1',
        () => _client.rpc<Object?>('member_charge_month_v1',
            params: {'p_workspace_id': workspaceId, 'p_member_id': memberId, 'p_period': period}),
      ));

  @override
  Future<List<LooseCharge>> withoutBill(String workspaceId) async {
    final answer = await retryTransient(
      'charges_without_bill_v1',
      () => _client.rpc<Object?>('charges_without_bill_v1', params: {'p_workspace_id': workspaceId}),
    );
    final rows = JsonReader.of(answer, context: 'charges_without_bill').raw('charges') as List;
    return [for (final row in rows) LooseCharge.fromJson(row)];
  }

  @override
  Future<int> toNextBill(String workspaceId, {required String requestId, required List<String> chargeIds}) async {
    final answer = await retryTransient(
      'charges_to_next_bill_v1',
      () => _client.rpc<Object?>('charges_to_next_bill_v1',
          params: {'p_workspace_id': workspaceId, 'p_request_id': requestId, 'p_charge_ids': chargeIds}),
    );
    return JsonReader.of(answer, context: 'charges_to_next_bill').integer('moved');
  }
}
