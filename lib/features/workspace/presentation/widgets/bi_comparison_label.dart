// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a comparison with an earlier period.
import '../../../../l10n/app_localizations.dart';

/// The comparison with an earlier period, worded the same on a tile, on the
/// analysis page and in its report: [change] against the period before, or
/// against the same period last year ([yearAgo]). A [provisional] one says it
/// is an estimate, because the period it judges is still running.
String biComparisonLabel(
  String change,
  AppLocalizations l10n, {
  required bool provisional,
  bool yearAgo = false,
}) => switch ((provisional, yearAgo)) {
  (true, false) => l10n.biPaceVsPrevious(change),
  (true, true) => l10n.biPaceVsYearAgo(change),
  (false, false) => l10n.biChangeVsPrevious(change),
  (false, true) => l10n.biChangeVsYearAgo(change),
};
