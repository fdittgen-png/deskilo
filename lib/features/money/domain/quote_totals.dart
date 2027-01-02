// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a sent quote or a confirmed order comes to, VAT included.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// The totals a sent revision froze (from the real invoice issuer's dry run): the total, VAT included, and what VAT is in
/// it.
@immutable
class QuoteTotals {
  const QuoteTotals({required this.totalCents, required this.currency, this.vatTotals = const []});

  factory QuoteTotals.fromJson(JsonReader r) => QuoteTotals(
    totalCents: r.integer('total_cents'),
    currency: r.stringOr('currency'),
    vatTotals: r.objects('vat_totals', (v) => InvoiceVatTotal.fromJson(v.json)),
  );

  final int totalCents;
  final String currency;

  /// The VAT per rate and category; empty when the server named none.
  final List<InvoiceVatTotal> vatTotals;

  /// Whether there is VAT in the total: not for a business that charges none, nor where the server named none.
  bool get hasVat => vatTotals.any((t) => t.vatCents != 0);

  /// The total without its VAT.
  int get netCents => vatTotals.fold(totalCents, (left, t) => left - t.vatCents);
}
