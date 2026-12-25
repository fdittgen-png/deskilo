// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the three amounts of the classes are said on their cards: what each counts, what of it no single class carries, and
// why there is none. They stand beside each other and are never added.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_modules.dart' show BiModule;
import '../../domain/bi_result.dart';
import '../../domain/kpi_session_sales.dart';
import '../../domain/kpi_sessions.dart';
import '../../domain/session_sales_measure.dart';
import '../session_sales_words.dart';
import 'bi_module_section.dart' show BiModuleView, biMoneyCell;
import 'bi_session_views.dart' show sessionPartName;

/// The answer behind [m]; null for a measure of another kind.
SessionSalesMeasure? _behind(BiMeasure m) => switch (m.detail) {
  final SessionSalesMeasure s => s,
  _ => null,
};

/// Why an amount of the classes is missing: a group too small to be shown, or nothing sold and used.
String sessionSalesNoneText(AppLocalizations l10n, BiMeasure m) =>
    m.reasons.contains('group_too_small') ? l10n.biSessionsFewCustomers : l10n.sessionSalesNothing;

/// What changes the meaning of [m], the weightiest first.
List<String> _meaning(BiMeasure m, AppLocalizations l10n, {required bool worth}) => [
  if (m.unknown) sessionSalesNoneText(l10n, m),
  if (!m.unknown && worth && m.reasons.contains('worth_open')) l10n.sessionSalesWorthOpen,
  if (m.reasons.contains('period_not_over')) l10n.biFinancePartial,
];

/// What was sold and not used yet and what memberships were invoiced, for the amount invoiced in [result] and in each
/// further currency of it; empty for every other figure, and where there is none.
List<String> sessionSalesBeside(BiModule module, BiResult result, AppLocalizations l10n, String locale) => [
  if (module.id == salesInvoicedKpiId)
    for (final r in [result, ...result.further])
      if (_behind(r.total.current)?.whole case final whole?) ...[
        if (whole.notUsedMinor != 0) l10n.sessionSalesNotUsed(biMoneyCell(whole.notUsedMinor, locale, r.currency)),
        if (whole.notAllocatedMinor != 0)
          l10n.sessionSalesMembership(biMoneyCell(whole.notAllocatedMinor, locale, r.currency)),
      ],
];

/// What stands under an amount as lines of its own: what was sold and not used yet and what memberships were invoiced
/// ([invoiced] only, whose parts they are), that small groups are not shown one by one, that a class of two stands twice.
Widget _lines(BuildContext context, BiResult result, {required bool invoiced}) {
  final behind = _behind(result.total.current);
  final l10n = context.l10n;
  final locale = appFormatOf(context).locale;
  final small = Theme.of(context).textTheme.bodySmall;
  String amount(int minor) => biMoneyCell(minor, locale, result.currency);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (behind?.whole case final whole? when invoiced) ...[
        if (whole.notUsedMinor != 0)
          Text(l10n.sessionSalesNotUsed(amount(whole.notUsedMinor)), key: const ValueKey('bi-sales-not-used')),
        if (whole.notAllocatedMinor != 0)
          Text(l10n.sessionSalesMembership(amount(whole.notAllocatedMinor)), key: const ValueKey('bi-sales-membership')),
      ],
      if (result.groups.any((g) => g.key == SessionKpiQuery.others))
        Text(l10n.biSessionsFewCustomers, key: const ValueKey('bi-sessions-few'), style: small),
      if (result.groups.isNotEmpty && (behind?.answer.partsOverlap ?? false))
        Text(l10n.biSessionsTwoTeachers, key: const ValueKey('bi-sessions-two'), style: small),
    ],
  );
}

/// The view of the amount [id].
BiModuleView _view(String id) => BiModuleView(
  title: (l10n) => sessionSalesWords(l10n, id)!.title,
  value: biMoneyCell,
  basis: (m, l10n, locale) => '',
  note: (m, l10n, locale) => _meaning(m, l10n, worth: id == sessionsValueKpiId).firstOrNull,
  counted: (m, l10n, locale) => [
    ..._meaning(m, l10n, worth: id == sessionsValueKpiId).skip(1),
    sessionSalesWords(l10n, id)!.counted,
  ],
  details: (m, l10n, format) => const [],
  action: (context, result) => _lines(context, result, invoiced: id == salesInvoicedKpiId),
  rowLabel: (row, l10n, locale) => sessionPartName(_behind(row.current)?.answer.cut, row.key, l10n, locale),
);

/// The views of the three amounts, by module.
final sessionSalesModuleViews = <String, BiModuleView>{for (final k in sessionSalesKpis) k.id: _view(k.id)};
