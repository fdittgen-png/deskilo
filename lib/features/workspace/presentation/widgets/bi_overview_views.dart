// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2583 — how the overview's own figures read: today's value, what it
// counts apart, and that a past period gets today's value.
import 'package:intl/intl.dart';

import '../../../../core/i18n/app_format.dart' show DateShape;
import '../../../../core/time/workspace_time.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_overview.dart';
import 'bi_first_figure_views.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';
import 'bi_tile_face.dart';

OverviewFigure? _figure(BiMeasure m) => m.detail as OverviewFigure?;

/// A count in the reader's own digits: a whole number, also where it is an estimate, since half a booking is no booking; a
/// dash when it is unknown.
String biCountCell(num? v, String locale, String? currency) =>
    v == null ? '—' : NumberFormat.decimalPattern(locale).format(v.round());

/// "14 of 48": the places taken of those the classes have; null while they are unknown.
String? _classPlacesOf(BiMeasure m, AppLocalizations l10n, String locale) => switch (_figure(m)) {
  OverviewFigure(:final value?, :final places?) when !m.unknown => l10n.overviewClassPlacesOf(
    biCountCell(value, locale, null),
    biCountCell(places, locale, null),
  ),
  _ => null,
};

/// When a pass counts as ending, with the server's own numbers; null when it did not send them.
String? _passRule(BiMeasure m, AppLocalizations l10n) => switch (_figure(m)) {
  OverviewFigure(:final maxSessions?, :final maxDays?) => l10n.overviewPassesEndingRule(maxSessions, maxDays),
  _ => null,
};

/// What changes the meaning of the overdue receivables: why there is no sum, or that it is today's.
List<String> _overdueMeaning(BiMeasure m, AppLocalizations l10n) => biMeaning(
  m,
  l10n,
  partly: [if (m.reasons.contains('current_state')) l10n.overviewCurrentState],
);

/// The overview modules' views (#2583).
final overviewModuleViews = <String, BiModuleView>{
  ...firstFigureViews,
  'people.active_memberships_current': BiModuleView(
    title: (l10n) => l10n.overviewActiveMemberships,
    value: biCountCell,
    basis: (m, l10n, locale) => '',
    note: (m, l10n, locale) => m.reasons.contains('current_state') ? l10n.overviewCurrentState : null,
    counted: (m, l10n, locale) => const [],
    tile: (m, l10n, locale) => BiTileFace(
      lines: [
        if (_figure(m)?.people case final people?) l10n.overviewPeople(people),
      ],
    ),
    details: (m, l10n, format) => [
      l10n.overviewMembershipsDefinition,
      if (_figure(m)?.people case final people?) l10n.overviewPeople(people),
      if (_figure(m) case final f?)
        l10n.biFinanceComputed(
          format.dates(DateShape.date).format(WorkspaceTime.wall(f.computedAt)),
        ),
    ],
  ),
  classPlacesKpiId: BiModuleView(
    title: (l10n) => l10n.overviewClassPlacesTitle,
    value: biCountCell,
    basis: (m, l10n, locale) => _classPlacesOf(m, l10n, locale) ?? '',
    note: (m, l10n, locale) => null,
    counted: (m, l10n, locale) => const [],
    tile: (m, l10n, locale) => BiTileFace(
      label: switch (_figure(m)?.days) {
        final days? => l10n.overviewClassPlacesAhead(days),
        null => null,
      },
      figure: _classPlacesOf(m, l10n, locale),
    ),
    details: (m, l10n, format) => [
      if (_figure(m)?.days case final days?) l10n.overviewClassPlacesDefinition(days),
    ],
  ),
  passesEndingKpiId: BiModuleView(
    title: (l10n) => l10n.overviewPassesEnding,
    value: biCountCell,
    basis: (m, l10n, locale) => _passRule(m, l10n) ?? '',
    note: (m, l10n, locale) => null,
    counted: (m, l10n, locale) => const [],
    tile: (m, l10n, locale) => BiTileFace(
      label: l10n.overviewPassesEnding,
      lines: [?_passRule(m, l10n)],
    ),
    details: (m, l10n, format) => [l10n.overviewPassesEndingDefinition],
  ),
  'operations.pending_actions_current': BiModuleView(
    title: (l10n) => l10n.overviewPendingActions,
    value: biCountCell,
    basis: (m, l10n, locale) => '',
    note: (m, l10n, locale) => m.reasons.contains('current_state') ? l10n.overviewCurrentState : null,
    counted: (m, l10n, locale) => const [],
    details: (m, l10n, format) => [
      l10n.overviewPendingActionsDefinition,
      if (_figure(m) case final f?)
        l10n.biFinanceComputed(
          format.dates(DateShape.date).format(WorkspaceTime.wall(f.computedAt)),
        ),
    ],
  ),
  'sales.overdue_receivables': BiModuleView(
    title: (l10n) => l10n.overviewOverdueTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => switch (_figure(m)) {
      final f? => l10n.overviewOverdueBasis(
        f.count,
        '${f.unknownDueCount}',
        '${f.heldCount}',
      ),
      _ => '',
    },
    note: (m, l10n, locale) => _overdueMeaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _overdueMeaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => [
      l10n.overviewOverdueDefinition,
      if (_figure(m) case final f?)
        l10n.biFinanceComputed(
          format.dates(DateShape.date).format(WorkspaceTime.wall(f.computedAt)),
        ),
    ],
  ),
};
