// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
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
    call: () async => smallBusinessTurnoverFrom(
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
@visibleForTesting
SmallBusinessTurnover smallBusinessTurnoverFrom(Object? answer) {
  final row = JsonReader.of(answer, context: 'small_business_turnover_v1');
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
    notCounted: row.objects(
      'not_counted',
      (n) => (number: n.string('number'), currency: n.string('currency'), amountMinor: n.integer('amount_minor')),
    ),
  );
}
