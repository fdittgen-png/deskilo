// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/till_in_returns.dart';

/// The till in the returns, from the server. A server from before the till stood in returns has nothing to tell.
class SupabaseTillInReturns implements TillInReturnsReader {
  const SupabaseTillInReturns(this._client);

  final SupabaseClient _client;

  @override
  Future<TillInReturns?> read(TillReturnPeriod period) => callOrReleased(
    _client,
    function: 'till_in_returns_v1',
    call: () async => tillInReturnsOf(
      await _client.rpc<Object?>(
        'till_in_returns_v1',
        params: {'p_workspace_id': period.workspaceId, 'p_from': isoDay(period.from), 'p_to': isoDay(period.to)},
      ),
    ),
    released: () async => null,
  );

  @override
  Future<List<DateTime>> months(String workspaceId) => callOrReleased(
    _client,
    function: 'till_report_months_v1',
    call: () async => [
      for (final m in await _client.rpc<List<Object?>>('till_report_months_v1', params: {'p_workspace_id': workspaceId}))
        DateTime.parse('$m'),
    ],
    released: () async => const [],
  );

  @override
  Future<void> takeIn(String declarationId) =>
      _client.rpc<Object?>('vat_declaration_take_till_v1', params: {'p_declaration_id': declarationId});
}

/// The answer of the server as the app keeps it.
@visibleForTesting
TillInReturns tillInReturnsOf(Object? answer) {
  final row = JsonReader.of(answer, context: 'till_in_returns_v1');
  return TillInReturns(
    currency: row.string('currency'),
    sales: row.integer('sales'),
    salesMinor: row.integer('sales_cents'),
    corrections: row.integer('corrections'),
    correctionsMinor: row.integer('corrections_cents'),
    notClosed: row.objects(
      'not_closed',
      (d) => (day: d.dateTime('day'), till: d.stringOr('till'), totalMinor: d.integer('total_cents')),
    ),
    days: row.objects(
      'days',
      (d) => (
        day: d.dateTime('day'),
        goods: d.isTrue('goods'),
        percent: d.number('percent'),
        netCents: d.integer('net_cents'),
        taxCents: d.integer('tax_cents'),
        receipts: d.integer('receipts'),
      ),
    ),
    money: row.objects(
      'money',
      (d) => (
        day: d.dateTime('day'),
        percent: d.number('percent'),
        grossCents: d.integer('gross_cents'),
        taxCents: d.integer('tax_cents'),
      ),
    ),
    open: row.objects(
      'open',
      (d) => (receiptId: d.string('receipt_id'), number: d.stringOr('number'), day: d.dateTime('day'), reason: d.string('reason')),
    ),
  );
}
