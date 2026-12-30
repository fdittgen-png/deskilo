// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till in the accountant's list: one line for each closed day of a till, or correction of one, at each rate and category.
// An invoice paid at the till is in the list as the invoice, and no line here holds it: the days are those of the VAT return.
import 'till_sales_left_out.dart';
import 'till_vat_days.dart';

/// The status of a line of the till, where a document says whether it was issued or voided.
const String accountantTillStatus = 'till';

/// What one closed day of a till sold, or what one correction took back, at one rate in one category.
class AccountantTillLine {
  const AccountantTillLine({
    required this.day,
    required this.number,
    required this.till,
    required this.title,
    required this.currency,
    required this.percent,
    required this.category,
    required this.netCents,
    required this.grossCents,
  });

  final DateTime day;

  /// What the books call the day or the correction; the same on the line of each rate.
  final String number;

  /// Who bought, as the list says it: the till with its name.
  final String till;

  /// What the line is, with the receipt a correction takes back.
  final String title;
  final String currency;
  final double percent;
  final String category;
  final int netCents;
  final int grossCents;

  /// The tax in [grossCents].
  int get vatCents => grossCents - netCents;

  /// Everything the line says, to see whether a second reading still says it.
  @override
  String toString() => [day.toIso8601String(), number, till, title, currency, percent, category, netCents, grossCents].join('|');
}

/// The lines of the closed days in [days]. A rate without a category is the business's own: [zeroCategory] for a zero rate.
/// [tillName] and [titleOf] say them in the language of the business.
List<AccountantTillLine> accountantTillLines(
  TillVatDays days, {
  required String zeroCategory,
  required String Function(String till) tillName,
  required String Function(TillVatDay day) titleOf,
}) => [
  for (final d in days.days)
    // a day nobody closed is not in the books either: whoever posts from this list would book it twice once it is closed
    if (!d.open)
      for (final r in d.rates)
        AccountantTillLine(
          day: d.day,
          number: d.number,
          till: tillName(d.till),
          title: titleOf(d),
          currency: d.currency,
          percent: r.percent,
          category: r.category.isNotEmpty ? r.category : (r.percent == 0 ? zeroCategory : 'S'),
          netCents: r.netCents,
          grossCents: r.grossCents,
        ),
];

/// The sales and corrections of [days] that [accountantTillLines] leaves out, by currency: those of a day nobody closed and
/// those whose receipt keeps no rate.
List<TillSalesLeftOut> accountantTillLeftOut(TillVatDays days) => tillSumsOf([
  ...days.days.where((d) => d.open),
  for (final r in days.unsplit)
    TillVatDay(
      day: r.day,
      till: r.till,
      number: r.number,
      currency: r.currency,
      reverses: r.totalMinor < 0 ? r.number : '',
      rates: [(percent: 0, category: '', netCents: r.totalMinor, grossCents: r.totalMinor)],
    ),
]);
