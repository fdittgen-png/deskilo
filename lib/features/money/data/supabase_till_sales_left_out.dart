// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till's sales a period leaves out, counted by the server on the business's own days.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/till_in_returns.dart';
import '../domain/till_sales_left_out.dart';
import '../domain/till_vat_days.dart';
import 'supabase_till_in_returns.dart';
import 'supabase_till_vat_days.dart';

/// Counts the sales the returns leave out: of periods declared before the till stood in returns.
const _notInReturns = 'till_sales_not_in_returns_v1';

/// The one count of a server without the three others, which has the till in neither books nor returns: every sale.
const _released = 'till_sales_left_out_v1';

/// Counts every sale at the till, which a file written from the documents alone leaves out.
const _allSales = 'till_sales_not_in_documents_v1';

/// Counts the sales the books do not hold: of days not closed, and of periods closed before the books knew the till.
const _notInBooks = 'till_sales_not_in_books_v1';

/// Reads the count from the server: for the returns, with [books] for a file or a check that reads the books, or with
/// [documents] for one written from the documents.
class SupabaseTillSalesLeftOut implements TillSalesCounts {
  const SupabaseTillSalesLeftOut(this._client, {this.books = false, this.documents = false});

  final SupabaseClient _client;

  /// Whether only what the books themselves leave out is counted.
  final bool books;

  /// Whether every sale is counted, because the documents hold none of them.
  final bool documents;

  /// The same server asked about the books.
  @override
  SupabaseTillSalesLeftOut get ofBooks => SupabaseTillSalesLeftOut(_client, books: true);

  /// The same server asked about the documents.
  @override
  SupabaseTillSalesLeftOut get ofDocuments => SupabaseTillSalesLeftOut(_client, documents: true);

  @override
  SupabaseTillInReturns get inReturns => SupabaseTillInReturns(_client);

  @override
  TillVatDaysReader get byDay => SupabaseTillVatDays(_client);

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    final function = books
        ? _notInBooks
        : documents
        ? _allSales
        : _notInReturns;
    return callOrReleased(
      _client,
      function: function,
      call: () => _read(function, period),
      released: () => _read(_released, period),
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
