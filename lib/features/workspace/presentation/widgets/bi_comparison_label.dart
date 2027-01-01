// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a comparison with an earlier period.
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_analysis.dart';
import '../../domain/bi_query.dart' show BiGrain;

/// The comparison with an earlier period, worded the same on a tile, on the
/// analysis page and in its report: [change] against the period before, or
/// against the same period last year ([yearAgo]), and against the same days
/// of it while the present one runs. Where nothing can be compared it names
/// the amount [past] of that period and gives no change.
String biComparisonLabel(
  String change,
  AppLocalizations l10n, {
  required BiAgainst against,
  required String past,
  required BiGrain grain,
  bool yearAgo = false,
}) => switch ((against, yearAgo)) {
  (BiAgainst.whole, false) => l10n.biChangeVsPrevious(change),
  (BiAgainst.whole, true) => l10n.biChangeVsYearAgo(change),
  (BiAgainst.sameDays, false) => l10n.biSameDaysVsPrevious(change),
  (BiAgainst.sameDays, true) => l10n.biSameDaysVsYearAgo(change),
  (BiAgainst.nothing, false) => grain == BiGrain.month ? l10n.biLastMonthWas(past) : l10n.biPreviousPeriodWas(past),
  (BiAgainst.nothing, true) => l10n.biYearAgoWas(past),
};
