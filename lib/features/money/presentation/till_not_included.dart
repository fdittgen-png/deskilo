// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/i18n/money_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/till_sales_left_out.dart';
import '../domain/till_vat_days.dart';
import 'widgets/till_sales_left_out_section.dart' show tillSalesLeftOutSentences;

/// What a list or a file made from the till does not hold, in the words of [l10n]: the sales the return leaves out ([leftOut]),
/// and the receipts without lines ([unsplit]) with their numbers; one sentence for each currency, never a sum over two.
/// [moneyIn] writes the amounts of a currency.
List<String> tillNotIncludedSentences(
  AppLocalizations l10n, {
  required List<TillSalesLeftOut> leftOut,
  required List<TillUnsplitReceipt> unsplit,
  required MoneyFormat Function(String currency) moneyIn,
}) {
  final byCurrency = <String, List<TillUnsplitReceipt>>{};
  for (final r in unsplit) {
    byCurrency.putIfAbsent(r.currency, () => []).add(r);
  }
  return [
    ...tillSalesLeftOutSentences(l10n, leftOut, moneyIn),
    for (final MapEntry(key: currency, value: receipts) in byCurrency.entries)
      l10n.vatReportTillUnsplit(
        receipts.length,
        receipts.map((r) => r.number).join(', '),
        moneyIn(currency).formatMinor(receipts.fold(0, (sum, r) => sum + r.totalMinor)),
      ),
  ];
}
