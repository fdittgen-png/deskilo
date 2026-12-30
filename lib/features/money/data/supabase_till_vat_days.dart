// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/till_in_returns.dart';
import '../domain/till_vat_days.dart';
import 'supabase_till_in_returns.dart';

/// The till day by day, from the server.
class SupabaseTillVatDays implements TillVatDaysReader {
  const SupabaseTillVatDays(this._client);

  final SupabaseClient _client;

  @override
  Future<TillVatDays> read(TillReturnPeriod period) => callOrReleased(
    _client,
    function: 'till_vat_days_v1',
    call: () async => tillVatDaysOf(
      await _client.rpc<Object?>(
        'till_vat_days_v1',
        params: {'p_workspace_id': period.workspaceId, 'p_from': isoDay(period.from), 'p_to': isoDay(period.to)},
      ),
    ),
    released: () async {
      // an older server has the till in its return and cannot tell it by day: only a period without a sale needs no list of it
      final held = await SupabaseTillInReturns(_client).read(period);
      if (held != null && (held.sales > 0 || held.corrections > 0)) {
        throw StateError('the server cannot tell the sales at the till by day');
      }
      return const TillVatDays();
    },
  );

  @override
  Future<List<int>> years(String workspaceId) => callOrReleased(
    _client,
    function: 'till_sale_years_v1',
    call: () async => [
      for (final y in await _client.rpc<List<Object?>>('till_sale_years_v1', params: {'p_workspace_id': workspaceId}))
        (y! as num).toInt(),
    ],
    released: () async => {
      for (final m in await SupabaseTillInReturns(_client).months(workspaceId)) m.year,
    }.toList()..sort((a, b) => b.compareTo(a)),
  );
}

/// The answer of the server as the app keeps it.
@visibleForTesting
TillVatDays tillVatDaysOf(Object? answer) {
  final row = JsonReader.of(answer, context: 'till_vat_days_v1');
  return TillVatDays(
    days: row.objects(
      'days',
      (d) => TillVatDay(
        day: d.dateTime('day'),
        till: d.stringOr('till'),
        number: d.string('number'),
        reverses: d.stringOr('reverses'),
        receipts: d.integer('receipts'),
        currency: d.string('currency'),
        open: d.boolOr('open', fallback: false),
        leftOut: d.boolOr('left_out', fallback: false),
        rates: d.objects(
          'rates',
          (r) => (
            percent: r.number('percent'),
            category: r.string('category'),
            netCents: r.integer('net_cents'),
            grossCents: r.integer('gross_cents'),
          ),
        ),
      ),
    ),
    unsplit: row.objects(
      'unsplit',
      (r) => (
        day: r.dateTime('day'),
        till: r.stringOr('till'),
        number: r.string('number'),
        currency: r.string('currency'),
        totalMinor: r.integer('total_cents'),
      ),
    ),
  );
}
