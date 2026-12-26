// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till's sales a period leaves out, counted by the server on the business's own days.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/till_sales_left_out.dart';

/// Reads the count from `till_sales_left_out_v1`.
class SupabaseTillSalesLeftOut implements TillSalesLeftOutReader {
  const SupabaseTillSalesLeftOut(this._client);

  final SupabaseClient _client;

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    final rows = await _client.rpc<List<Object?>>(
      'till_sales_left_out_v1',
      params: {
        'p_workspace_id': period.workspaceId,
        'p_from': isoDay(period.from),
        'p_to': isoDay(period.to),
        'p_issuer_site_id': period.issuerSiteId,
      },
    );
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: 'till_sales_left_out_v1') case final r)
          (
            currency: r.string('currency'),
            sales: r.integer('sale_count'),
            salesMinor: r.integer('sale_minor'),
            corrections: r.integer('correction_count'),
            correctionsMinor: r.integer('correction_minor'),
          ),
    ];
  }
}
