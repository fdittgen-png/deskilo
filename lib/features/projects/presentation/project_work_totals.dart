// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the work shown on a project comes to, in words: the same figures and sentences on the page and on the printed sheet.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_work_report.dart';
import 'project_time_words.dart';

/// [net] as money, or that it is not known.
String _netText(AppLocalizations l10n, AppFormat format, int? net) =>
    net == null ? l10n.stockPutAwayCostUnknown : format.money(net);

/// The figures of [totals], a name and a figure each; the cost only for who may read it.
List<(String, String)> projectWorkFigures(AppLocalizations l10n, AppFormat format, ProjectWorkTotals totals) => [
  (l10n.dataReportColumnHours, projectTimeText(l10n, format, totals.minutes)),
  (l10n.projectWorkBillableHours, projectTimeText(l10n, format, totals.billableMinutes)),
  (l10n.projectWorkNet, _netText(l10n, format, totals.net)),
  if (totals.cost case final cost?) (l10n.projectWorkCost, format.money(cost)),
];

/// What the figures of [totals] leave out, a sentence each: work of a later day, and costs typed with VAT.
List<String> projectWorkLeftOut(AppLocalizations l10n, AppFormat format, ProjectWorkTotals totals) => [
  if (totals.later > 0)
    l10n.projectWorkLater(projectTimeText(l10n, format, totals.laterMinutes), _netText(l10n, format, totals.laterNet)),
  if (totals.costsWithVat > 0) l10n.projectsCostsWithVat(totals.costsWithVat),
];

/// What the rows shown come to, and by which day they are counted.
class ProjectWorkTotalsLine extends StatelessWidget {
  const ProjectWorkTotalsLine({super.key, required this.totals, required this.seesCost});

  final ProjectWorkTotals totals;

  /// The person reads the work of suppliers too; otherwise the line says that it is not in the list.
  final bool seesCost;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = appFormatOf(context), text = Theme.of(context).textTheme;
    return Padding(
      key: const ValueKey('project-work-totals'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (name, figure) in projectWorkFigures(l10n, format, totals))
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(name, style: text.bodySmall), Text(figure, style: text.titleMedium)],
                  ),
                ),
            ],
          ),
          Text(l10n.projectWorkByDay, style: text.bodySmall),
          for (final sentence in projectWorkLeftOut(l10n, format, totals)) Text(sentence),
          if (!seesCost) Text(l10n.projectWorkNoSuppliers, style: text.bodySmall),
        ],
      ),
    );
  }
}
