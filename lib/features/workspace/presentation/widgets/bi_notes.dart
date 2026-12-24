// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two sorts of note a figure of the analysis has: the one line that stays under it because the figure would be read
// wrongly without it, and how it is counted, which the page says once for all its figures.
import 'package:intl/intl.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_contract.dart';
import 'bi_module_section.dart';
import 'bi_toolbar.dart' show biPeriodLabel;

/// What changes the meaning of [m], the weightiest first: why there is no figure (the reasons every figure shares, then
/// [dash]), what it does not cover ([partly], a period that is not over), and what it leaves out ([leftOut]).
/// [currencies] is false for a count, which two currencies do not disturb.
///
/// The first stays under the figure; a view puts the others under how it is counted, so that none is lost.
List<String> biMeaning(
  BiMeasure m,
  AppLocalizations l10n, {
  bool currencies = true,
  List<String> dash = const [],
  List<String> partly = const [],
  List<String> leftOut = const [],
}) => [
  if (currencies && m.reasons.contains('currency_mix')) l10n.biFinanceCurrencyMix,
  if (m.reasons.contains('amount_not_exact')) l10n.biFinanceNotExact,
  ...dash,
  ...partly,
  if (m.reasons.contains('period_not_over')) l10n.biFinancePartial,
  ...leftOut,
];

/// What the comparison with another period cannot say, the weightiest first.
List<String> _comparisonNotes(BiResult result, AppLocalizations l10n, String locale) {
  final compared = result.total.compared;
  final period = result.comparedPeriod;
  final label = period == null ? '' : biPeriodLabel(period, l10n, locale);
  final since = compared?.historySince;
  final unqualified = compared != null &&
      [...result.total.current.quality, ...compared.quality]
          .any((q) => q == KpiQuality.partial || q == KpiQuality.stale);
  return [
    if (compared != null && compared.quality.contains(KpiQuality.notRecorded))
      l10n.biComparedNotRecorded(
        label,
        since == null ? '' : DateFormat.yMMMd(locale).format(WorkspaceTime.wall(since)),
      )
    else if (compared != null && compared.quality.contains(KpiQuality.partial))
      l10n.biComparedPartial(label),
    if (unqualified) l10n.biComparisonUnqualified,
    if (exposureDiffers(result.total)) l10n.biExposureDiffers,
  ];
}

/// The notes of one figure on the page: the line under it, and what the page says once under "How this is counted".
/// The figure's own note goes before one about its comparison; the line under the figure is not said a second time.
({String? under, List<String> counted}) biNotesOf(
  BiModuleView view,
  BiResult result,
  AppLocalizations l10n,
  AppFormat format,
) {
  final m = result.total.current;
  final comparison = _comparisonNotes(result, l10n, format.locale);
  final under = view.note(m, l10n, format.locale) ?? comparison.firstOrNull;
  final counted = [
    ...view.counted(m, l10n, format.locale),
    ...comparison,
    ...view.details(m, l10n, format),
  ];
  return (under: under, counted: [for (final line in counted) if (line != under) line]);
}
