// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the two figures over the projects read: the hours with the part that is billed for, the margin with the sales and the
// cost it is made of, what neither can know, and by which day each is counted.
import '../../../../core/l10n/project_time_labels.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_projects.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';
import 'bi_project_parts.dart';

export 'bi_project_parts.dart' show projectRowOpener;

ProjectHoursKpi? _hours(BiMeasure m) => m.detail as ProjectHoursKpi?;

ProjectMarginKpi? _margin(BiMeasure m) => m.detail as ProjectMarginKpi?;

/// A length of time as the pages of the projects write it; a dash when it is not known.
String _timeCell(num? v, String locale, String? currency) => v == null ? '—' : projectTimeCell(v, locale);

/// What changes the meaning of the hours, the weightiest first.
List<String> _hoursMeaning(BiMeasure m, AppLocalizations l10n) => biMeaning(
  m,
  l10n,
  currencies: false,
  partly: [
    if (_hours(m) case final k? when k.projects.isEmpty) l10n.biProjectHoursNone,
  ],
);

/// What changes the meaning of the margin, the weightiest first: why there is none, then what is left out.
List<String> _marginMeaning(BiMeasure m, AppLocalizations l10n) => biMeaning(
  m,
  l10n,
  dash: [
    if (_margin(m) case final k? when k.costsWithVat > 0) l10n.biProjectMarginWithVat(k.costsWithVat),
  ],
  partly: [
    if (_margin(m) case final k? when k.projects.isEmpty) l10n.biProjectMarginNone,
  ],
  leftOut: [
    if (_margin(m) case final k? when k.otherCurrency > 0) l10n.projectsInOtherCurrency(k.otherCurrency),
  ],
);

/// The views of the two figures over the projects.
final projectModuleViews = <String, BiModuleView>{
  projectHoursKpiId: BiModuleView(
    title: (l10n) => l10n.biProjectHoursTitle,
    value: _timeCell,
    basis: (m, l10n, locale) => switch (_hours(m)) {
      final k? when k.projects.isNotEmpty =>
        l10n.biProjectHoursBasis(projectTimeCell(k.billableMinutes, locale), k.projects.length),
      _ => '',
    },
    note: (m, l10n, locale) => _hoursMeaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _hoursMeaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => [l10n.biProjectHoursDefinition],
    action: (context, result) => BiProjectPeople(result: result),
  ),
  projectMarginKpiId: BiModuleView(
    title: (l10n) => l10n.biProjectMarginTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => switch (_margin(m)) {
      final k? when k.projects.isNotEmpty => projectSalesAndCost(l10n, locale, k.currency, k.salesMinor, k.costMinor),
      _ => '',
    },
    note: (m, l10n, locale) => _marginMeaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => [..._marginMeaning(m, l10n).skip(1), l10n.biProjectMarginWhole],
    details: (m, l10n, format) => [l10n.biProjectMarginDefinition],
    action: (context, result) => BiProjectAmounts(result: result),
  ),
};
