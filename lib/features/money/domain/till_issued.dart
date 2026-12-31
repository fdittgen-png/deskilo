// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The receipts of a till as issued: what a register of issued documents takes of it, from the rows the VAT return adds up.
import 'till_sales_left_out.dart';
import 'till_vat_days.dart';

/// The sales of one day whose numbers follow each other, or one correction. The number is the first of them.
class TillIssuedEntry extends TillVatDay {
  const TillIssuedEntry({
    required super.day,
    required super.number,
    required this.last,
    required super.currency,
    required super.rates,
    super.reverses,
    this.reversedOn,
    super.receipts,
    super.leftOut,
  }) : super(till: '');

  /// The last number; the first one again for a single receipt.
  final String last;

  /// The day of the receipt a correction takes back; null for sales.
  final DateTime? reversedOn;
}

/// The receipts of a period as issued.
class TillIssued {
  const TillIssued({this.entries = const [], this.unsplit = const []});

  final List<TillIssuedEntry> entries;

  /// The receipts without lines, which neither a register nor the return holds.
  final List<TillUnsplitReceipt> unsplit;

  /// What the return holds, and a register with it.
  Iterable<TillIssuedEntry> get inReturn => entries.where((e) => !e.leftOut);

  /// What the return leaves out, summed by currency.
  List<TillSalesLeftOut> get leftOut => tillSumsOf(entries.where((e) => e.leftOut));
}
