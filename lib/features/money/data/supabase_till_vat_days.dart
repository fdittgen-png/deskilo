// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/till_in_returns.dart';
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
      await _soldNothing(period);
      return const TillVatDays();
    },
  );

  @override
  Future<TillIssued> issued(TillReturnPeriod period) => callOrReleased(
    _client,
    function: 'till_receipts_issued_v1',
    call: () async => tillIssuedOf(
      await _client.rpc<Object?>(
        'till_receipts_issued_v1',
        params: {'p_workspace_id': period.workspaceId, 'p_from': isoDay(period.from), 'p_to': isoDay(period.to)},
      ),
    ),
    released: () async {
      await _soldNothing(period);
      return const TillIssued();
    },
  );

  /// Throws where the till sold in [period]. An older server has the till in its return and cannot tell it by day or by
  /// receipt: only a period without a sale needs no list of it.
  Future<void> _soldNothing(TillReturnPeriod period) async {
    final held = await SupabaseTillInReturns(_client).read(period);
    if (held != null && (held.sales > 0 || held.corrections > 0)) {
      throw StateError('the server cannot tell the sales at the till by day');
    }
  }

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
        rates: d.objects('rates', _rateOf),
      ),
    ),
    unsplit: row.objects('unsplit', _unsplitOf),
  );
}

/// The receipts as issued, as the app keeps the answer of the server.
@visibleForTesting
TillIssued tillIssuedOf(Object? answer) {
  final row = JsonReader.of(answer, context: 'till_receipts_issued_v1');
  return TillIssued(
    entries: row.objects(
      'entries',
      (e) => TillIssuedEntry(
        day: e.dateTime('day'),
        number: e.string('first'),
        last: e.string('last'),
        receipts: e.integer('receipts'),
        currency: e.string('currency'),
        leftOut: e.boolOr('left_out', fallback: false),
        reverses: e.stringOr('corrects'),
        reversedOn: e.dateTimeOrNull('corrected_on'),
        rates: e.objects('rates', _rateOf),
      ),
    ),
    unsplit: row.objects('unsplit', _unsplitOf),
  );
}

/// One rate of a day or an entry; an amount that is missing is refused and never read as zero.
TillVatRate _rateOf(JsonReader r) => (
  percent: r.number('percent'),
  category: r.string('category'),
  netCents: r.integer('net_cents'),
  grossCents: r.integer('gross_cents'),
);

/// One receipt that keeps no lines.
TillUnsplitReceipt _unsplitOf(JsonReader r) => (
  day: r.dateTime('day'),
  till: r.stringOr('till'),
  number: r.string('number'),
  currency: r.string('currency'),
  totalMinor: r.integer('total_cents'),
);
