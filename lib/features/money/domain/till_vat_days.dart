// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till day by day, from the very rows the VAT return adds up: what the VAT report and the accountant's list show of it.
import 'till_in_returns.dart';
import 'till_sales_left_out.dart';

/// What a day of a till sold at one rate in one category; a correction counts below zero. An empty category is the
/// business's own for that rate.
typedef TillVatRate = ({double percent, String category, int netCents, int grossCents});

/// A receipt that keeps no lines, so that nobody can say which rate its total belongs to.
typedef TillUnsplitReceipt = ({DateTime day, String till, String number, String currency, int totalMinor});

/// One day of one till, or one correction, by the number the books give it.
class TillVatDay {
  const TillVatDay({
    required this.day,
    required this.till,
    required this.number,
    required this.currency,
    required this.rates,
    this.reverses = '',
    this.receipts = 1,
    this.open = false,
    this.leftOut = false,
  });

  final DateTime day;

  /// The name of the till; empty for a sale made without one.
  final String till;
  final String number;
  final String currency;
  final List<TillVatRate> rates;

  /// The receipt a correction takes back; empty for a day of sales.
  final String reverses;
  final int receipts;

  /// Whether nobody closed the day: it is in the return and not in the books.
  final bool open;

  /// Whether the return leaves it out: another currency, or a period declared before the till stood in returns.
  final bool leftOut;

  /// Whether this is a correction and not a day of sales.
  bool get isCorrection => reverses.isNotEmpty;

  /// What was sold on it, tax included.
  int get grossCents => rates.fold(0, (sum, r) => sum + r.grossCents);

  /// The same for every rate of this day and no other, for counting documents.
  String get key => 'till:$till:$number:${day.toIso8601String()}:$currency';
}

/// The till of a period, day by day.
class TillVatDays {
  const TillVatDays({this.days = const [], this.unsplit = const []});

  final List<TillVatDay> days;
  final List<TillUnsplitReceipt> unsplit;

  /// What the return holds.
  Iterable<TillVatDay> get inReturn => days.where((d) => !d.leftOut);

  /// The days of sales the return holds although nobody closed them.
  Iterable<TillVatDay> get notClosed => inReturn.where((d) => d.open && !d.isCorrection);

  /// What the return leaves out, summed by currency.
  List<TillSalesLeftOut> get leftOut => tillSumsOf(days.where((d) => d.leftOut));
}

/// The number and the sum of the sales and of the corrections in [days], by currency.
List<TillSalesLeftOut> tillSumsOf(Iterable<TillVatDay> days) {
  final sums = <String, TillSalesLeftOut>{};
  for (final d in days) {
    final seen = sums[d.currency] ?? (currency: d.currency, sales: 0, salesMinor: 0, corrections: 0, correctionsMinor: 0);
    sums[d.currency] = d.isCorrection
        ? (
            currency: d.currency,
            sales: seen.sales,
            salesMinor: seen.salesMinor,
            corrections: seen.corrections + d.receipts,
            correctionsMinor: seen.correctionsMinor - d.grossCents,
          )
        : (
            currency: d.currency,
            sales: seen.sales + d.receipts,
            salesMinor: seen.salesMinor + d.grossCents,
            corrections: seen.corrections,
            correctionsMinor: seen.correctionsMinor,
          );
  }
  return [for (final c in sums.keys.toList()..sort()) sums[c]!];
}

/// Reads the till day by day and receipt by receipt, and in which years it sold.
abstract interface class TillVatDaysReader {
  /// The till in [period]. Throws where it sold and the server cannot tell it by day, so that no list is made without it.
  Future<TillVatDays> read(TillReturnPeriod period);

  /// The receipts of [period] as issued. Throws as [read] does.
  Future<TillIssued> issued(TillReturnPeriod period);

  /// The years with a sale at the till, the newest first.
  Future<List<int>> years(String workspaceId);
}
