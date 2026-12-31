// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/small_business_threshold.dart';
import '../domain/small_business_turnover.dart';

/// The turnover as the server counts it, on the days of the business.
class SupabaseSmallBusinessTurnover implements SmallBusinessTurnoverReader {
  const SupabaseSmallBusinessTurnover(this._client);

  final SupabaseClient _client;

  @override
  Future<SmallBusinessTurnover?> read(SmallBusinessAsk ask) => callOrReleased(
    _client,
    function: 'small_business_turnover_v1',
    call: () async => _turnoverFrom(
      await _client.rpc<Object?>('small_business_turnover_v1', params: {'p_workspace_id': ask.workspaceId, 'p_year': ask.year}),
    ),
    released: () async => null,
  );

  @override
  Future<void> tellTill(SmallBusinessAsk ask, String limitKey) => _client.rpc<Object?>(
    'small_business_till_told_v1',
    params: {'p_workspace_id': ask.workspaceId, 'p_year': ask.year, 'p_limit_key': limitKey},
  );
}

/// The answer of the server as the app keeps it.
SmallBusinessTurnover _turnoverFrom(Object? answer) {
  final row = JsonReader.of(answer, context: 'small_business_turnover_v1');
  List<NotCountedDocument> named({required bool undated}) => [
    for (final n in row.objects(
      'not_counted',
      (n) => (
        undated: n.stringOr('reason') == _undatedReason,
        document: (number: n.string('number'), currency: n.string('currency'), amountMinor: n.integer('amount_minor')),
      ),
    ))
      if (n.undated == undated) n.document,
  ];
  final currency = row.string('currency');
  return SmallBusinessTurnover(
    year: row.integer('year'),
    turnoverMinor: row.integer('turnover_minor'),
    unsaidMinor: row.integer('unsaid_minor'),
    limits: row.objects(
      'limits',
      (l) => SmallBusinessLimit(
        key: l.string('key'),
        effect: l.string('effect') == 'immediate' ? ThresholdEffect.immediate : ThresholdEffect.nextYear,
        servicesOnly: l.string('measures') == 'services',
        limitMinor: l.integer('limit_minor'),
        measuredMinor: l.integer('measured_minor'),
        tillMinor: l.integer('till_minor'),
        passedOn: l.dateTimeOrNull('passed_on'),
        passedOnInvoices: l.dateTimeOrNull('passed_on_invoices'),
        tillTold: l.isTrue('till_told'),
        confirmed: l.isTrue('confirmed'),
      ),
    ),
    // a server of before says none of these where it counts by the day of issue
    countedOn: CountedOn.fromWire(row.stringOr('counts_on')),
    countedOnConfirmed: row.boolOrNull('counts_on_confirmed') ?? true,
    betweenRules: row.objects(
      'between_rules',
      (b) => (number: b.string('number'), currency: currency, amountMinor: b.integer('amount_minor')),
    ),
    unpaidMinor: row.intOrNull('unpaid_minor') ?? 0,
    unpaidCount: row.intOrNull('unpaid_count') ?? 0,
    notCounted: named(undated: false),
    undated: named(undated: true),
  );
}

/// Why an invoice is named that is paid while nobody recorded on which day.
const _undatedReason = 'payment_day';
