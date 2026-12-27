// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of a project as the server reckons them: its hours, sales, orders and margin, then its sales by how far they
// are, its cost and its margin. What the server did not answer is neither shown nor named.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/dashboard_grid.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_overview.dart';
import 'project_delivered.dart';
import 'project_time_words.dart';

/// Where a project stands in figures.
class ProjectFigures extends StatelessWidget {
  const ProjectFigures({super.key, required this.overview});

  final ProjectOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final o = overview;
    final costs = o.costs;
    return Column(
      key: const ValueKey('project-figures'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProjectDelivered(overview: o),
        DashboardGrid(
          minTileWidth: kpiTileMinWidth,
          children: [
            KpiTile(
              label: l10n.projectsKindTime,
              figure: projectTimeText(l10n, format, o.minutesPosted),
              lines: [_plannedLine(l10n, format, o.hoursPlanned)],
            ),
            KpiTile(
              label: l10n.projectsBudget,
              figure: format.money(o.sales.done),
              lines: [_budgetLine(l10n, format, o)],
            ),
            KpiTile(label: l10n.invoiceTabToInvoice, figure: format.money(o.sales.ready)),
            KpiTile(
              label: l10n.purchaseSettlementUnpaid,
              figure: format.money(o.unpaid),
              lines: [l10n.standaloneInvoiceLineGrossMark],
            ),
            if (o.orders case final orders?)
              KpiTile(
                label: l10n.ordersTitle,
                figure: format.money(orders.ordered),
                lines: [l10n.projectsOrdersInvoiced(format.money(orders.invoiced))],
              ),
            if (costs != null)
              KpiTile(
                label: l10n.projectsMargin,
                figure: switch (costs.margin) {
                  final margin? => format.money(margin),
                  null => l10n.stockPutAwayCostUnknown,
                },
                lines: [
                  if (costs.withVat > 0) l10n.projectsCostsWithVat(costs.withVat) else _costLine(l10n, format, costs),
                ],
              ),
          ],
        ),
        if (o.onVoidInvoice > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(l10n.projectsOnVoidInvoice(o.onVoidInvoice)),
          ),
        if (o.inOtherCurrency > 0)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(l10n.projectsInOtherCurrency(o.inOtherCurrency)),
          ),
        const SizedBox(height: AppSpacing.md),
        Text(l10n.projectsAmounts, style: Theme.of(context).textTheme.titleSmall),
        _Amounts([
          (l10n.projectsSalesPlanned, o.sales.planned),
          (l10n.invoiceTabToInvoice, o.sales.ready),
          (l10n.projectsSalesOnDraft, o.sales.inReview),
          (l10n.projectsSalesInvoiced, o.sales.invoiced),
          (l10n.dataReportColumnPaid, o.sales.paid),
          // the margin counts them beside the work
          if (o.orders case final orders?) (l10n.projectsSalesOrdersInvoiced, orders.invoiced),
          if (costs != null) (l10n.projectsCostSoFar, costs.cost),
          if (costs?.margin case final margin?) (l10n.projectsMargin, margin),
        ]),
      ],
    );
  }
}

/// What stands under the time: the planned [hours], or that there are none.
String _plannedLine(AppLocalizations l10n, AppFormat format, num? hours) => hours == null
    ? l10n.projectsNoPlannedHours
    : l10n.projectsOfPlanned(projectTimeText(l10n, format, (hours * 60).round()));

/// What stands under the sales done: the budget and whether they stay within it. A state this app does not know is not
/// guessed.
String _budgetLine(AppLocalizations l10n, AppFormat format, ProjectOverview o) {
  final limit = o.salesBudget;
  if (limit == null) return l10n.projectsNoBudget;
  final budget = format.money(limit);
  return switch (o.budgetState) {
    ProjectBudgetState.within => l10n.projectsBudgetWithin(budget),
    ProjectBudgetState.over => l10n.projectsBudgetOver(budget),
    null => l10n.projectsBudgetOf(budget),
  };
}

/// What stands under the margin: the costs, and whether they stay within what the project may cost.
String _costLine(AppLocalizations l10n, AppFormat format, ProjectCosts costs) {
  final cost = format.money(costs.cost);
  final limit = costs.budget;
  if (limit == null) return l10n.projectsEntryCost(cost);
  final budget = format.money(limit);
  return switch (costs.budgetState) {
    ProjectBudgetState.within => l10n.projectsCostWithin(cost, budget),
    ProjectBudgetState.over => l10n.projectsCostOver(cost, budget),
    null => l10n.projectsCostOf(cost, budget),
  };
}

/// Rows of a name and an amount in the smallest unit, as wide as the longest of them: the amounts stand below each other
/// and near their names on a wide page too.
class _Amounts extends StatelessWidget {
  const _Amounts(this.rows);

  final List<(String, int)> rows;

  @override
  Widget build(BuildContext context) {
    final format = appFormatOf(context);
    final figures = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return IntrinsicWidth(
      child: Column(
        children: [
          for (final (name, amount) in rows)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Expanded(child: Text(name)),
                    const SizedBox(width: AppSpacing.lg),
                    Text(format.money(amount), style: figures),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
