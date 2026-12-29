// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till's sales a period leaves out, counted by the server on the business's own days.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/till_sales_left_out.dart';

/// Counts every sale at the till, which the returns leave out.
const _allSales = 'till_sales_left_out_v1';

/// Counts the sales the books do not hold: of days not closed, and of periods closed before the books knew the till.
const _notInBooks = 'till_sales_not_in_books_v1';

/// Reads the count from the server: for the returns, or with [books] for a file or a check that reads the books.
class SupabaseTillSalesLeftOut implements TillSalesLeftOutReader {
  const SupabaseTillSalesLeftOut(this._client, {this.books = false});

  final SupabaseClient _client;

  /// Whether only what the books themselves leave out is counted.
  final bool books;

  /// The same server asked about the books.
  SupabaseTillSalesLeftOut get ofBooks => SupabaseTillSalesLeftOut(_client, books: true);

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    if (!books) return _read(_allSales, period);
    // A server without the count of the books has no sale of the till in them.
    return callOrReleased(
      _client,
      function: _notInBooks,
      call: () => _read(_notInBooks, period),
      released: () => _read(_allSales, period),
    );
  }

  /// What [function] counts in [period].
  Future<List<TillSalesLeftOut>> _read(String function, TillSalesPeriod period) async {
    final rows = await _client.rpc<List<Object?>>(
      function,
      params: {
        'p_workspace_id': period.workspaceId,
        'p_from': isoDay(period.from),
        'p_to': isoDay(period.to),
        'p_issuer_site_id': period.issuerSiteId,
      },
    );
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: function) case final r)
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
