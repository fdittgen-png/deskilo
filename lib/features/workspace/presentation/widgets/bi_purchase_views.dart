// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2582 — the purchase and cost cards of the analytics page: what each
// figure is, what it leaves out, and how it is computed.
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../../../core/i18n/app_format.dart' show DateShape;
import '../../../../core/time/workspace_time.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/cost_allocation_rules.dart';
import '../../domain/kpi_purchases.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';
import 'cost_allocation_editor.dart';
import 'cost_allocation_lines_dialog.dart';

// #2582 — a count of documents, in no currency.
String _countCell(num? v, String locale, String? currency) =>
    v == null ? '—' : NumberFormat.decimalPattern(locale).format(v);

PurchaseSummaryKpi? _purchase(BiMeasure m) => m.detail as PurchaseSummaryKpi?;

/// #2582 — a purchase card: its figure, what it cannot know, and how it is
/// computed.
BiModuleView _purchaseView(
  String Function(AppLocalizations l10n) title,
  String Function(AppLocalizations l10n) definition, {
  bool count = false,
  String Function(PurchaseSummaryKpi k, AppLocalizations l10n, String locale)?
  basis,
  List<String> Function(AppLocalizations l10n)? method,
}) => BiModuleView(
  title: title,
  value: count ? _countCell : biMoneyCell,
  basis: (m, l10n, locale) => switch (_purchase(m)) {
    final k? when basis != null && !m.unknown => basis(k, l10n, locale),
    _ => '',
  },
  note: (m, l10n, locale) => _purchaseMeaning(m, l10n, count).firstOrNull,
  counted: (m, l10n, locale) => [
    ..._purchaseMeaning(m, l10n, count).skip(1),
    ...?method?.call(l10n),
  ],
  details: (m, l10n, format) => [
    definition(l10n),
    if (_purchase(m) case final k?)
      l10n.biFinanceComputed(
        format.dates(DateShape.date).format(WorkspaceTime.wall(k.computedAt)),
      ),
  ],
);

/// What changes the meaning of a figure of the purchases; the queue of the
/// papers waiting for a review ([count]) is always today's.
List<String> _purchaseMeaning(BiMeasure m, AppLocalizations l10n, bool count) => biMeaning(
  m,
  l10n,
  currencies: !count,
  partly: [
    if (count && m.reasons.contains('current_queue')) l10n.biPurchasesCurrentQueue,
  ],
);

CostSummaryKpi? _cost(BiMeasure m) => m.detail as CostSummaryKpi?;

/// #2582 C2 — a cost card: what it leaves out or cannot know, and how it is
/// computed. A figure made [ofSales] says which sales are in it, and why they
/// are unknown where a receipt of the till could not be counted.
BiModuleView _costView(
  String Function(AppLocalizations l10n) title,
  String Function(AppLocalizations l10n) definition, {
  String Function(AppLocalizations l10n)? leftOut,
  String Function(AppLocalizations l10n)? method,
  String Function(CostSummaryKpi k, AppLocalizations l10n, String locale)?
  basis,
  bool ofSales = false,
}) => BiModuleView(
  title: title,
  value: biMoneyCell,
  basis: (m, l10n, locale) => switch (_cost(m)) {
    final k? when basis != null => basis(k, l10n, locale),
    _ => '',
  },
  note: (m, l10n, locale) => _costMeaning(m, l10n, leftOut, ofSales: ofSales).firstOrNull,
  counted: (m, l10n, locale) => [
    ..._costMeaning(m, l10n, leftOut, ofSales: ofSales).skip(1),
    if (_cost(m) case final k? when ofSales)
      if (k.tillCounted) l10n.biSalesWithTill else l10n.biSalesInvoicesOnly,
    if (_cost(m) case final k? when k.unqualifiedLines > 0)
      l10n.biCostsUnqualified(k.unqualifiedLines),
    if (method != null) method(l10n),
  ],
  details: (m, l10n, format) => [
    definition(l10n),
    if (_cost(m) case final k?)
      l10n.biFinanceComputed(
        format.dates(DateShape.date).format(WorkspaceTime.wall(k.computedAt)),
      ),
  ],
);

/// What changes the meaning of a figure of the costs: why there is none, the
/// lines it leaves out, and [always], what it leaves out by its nature.
List<String> _costMeaning(
  BiMeasure m,
  AppLocalizations l10n,
  String Function(AppLocalizations l10n)? always, {
  bool ofSales = false,
}) => biMeaning(
  m,
  l10n,
  dash: [
    if (ofSales && m.unknown && m.reasons.contains('till_currency_mix'))
      l10n.biSalesTillCurrency,
    if (ofSales && m.unknown && m.reasons.contains('till_lines_missing'))
      l10n.biSalesTillLines,
    if (m.unknown && m.reasons.contains('asset_register_off'))
      l10n.biAssetsRegisterOff,
    if (m.unknown && m.reasons.contains('book_coverage_incomplete'))
      l10n.biDepreciationIncomplete,
    if (m.unknown && m.reasons.contains('no_contracts'))
      l10n.biCommitmentsNoContracts,
  ],
  leftOut: [
    if (_cost(m) case final k? when k.unresolvedLines > 0)
      l10n.biCostsUnresolved(k.unresolvedLines),
    if (always != null) always(l10n),
  ],
);

CostAllocationKpi? _allocation(BiMeasure m) =>
    m.detail as CostAllocationKpi?;

/// What changes the meaning of the spread costs: what no rule spreads.
List<String> _allocationMeaning(BiMeasure m, AppLocalizations l10n, String locale) => biMeaning(
  m,
  l10n,
  leftOut: [
    if (_allocation(m) case final k? when (k.unallocatedMinor ?? 0) != 0)
      l10n.biAllocationUnallocated(
        biMoneyCell(k.unallocatedMinor, locale, k.currency),
      ),
    if (_allocation(m) case final k? when k.conflictingLines > 0)
      l10n.biAllocationConflicts(k.conflictingLines),
  ],
);

/// #2582 C2 — the shared costs spread over the resources: what went where,
/// what no rule spreads, and the rule revisions behind it. An analysis:
/// nobody is billed by it.
final _allocationView = BiModuleView(
  title: (l10n) => l10n.biAllocationTitle,
  value: biMoneyCell,
  basis: (m, l10n, locale) => switch (_allocation(m)) {
    final k? => l10n.biAllocationBasis(
      biMoneyCell(k.directMinor, locale, k.currency),
      biMoneyCell(k.sharedMinor, locale, k.currency),
      biMoneyCell(k.unallocatedMinor, locale, k.currency),
    ),
    _ => '',
  },
  note: (m, l10n, locale) => _allocationMeaning(m, l10n, locale).firstOrNull,
  counted: (m, l10n, locale) => [
    ..._allocationMeaning(m, l10n, locale).skip(1),
    l10n.biAllocationNotBilled,
  ],
  details: (m, l10n, format) => [
    l10n.biAllocationDefinition,
    if (_allocation(m) case final k? when k.rulesUsed.isNotEmpty)
      l10n.biAllocationRevisions(
        [
          for (final (basis, revision) in k.rulesUsed)
            l10n.biAllocationRevision(basis, '$revision'),
        ].join('; '),
      ),
    if (_allocation(m) case final k?)
      l10n.biFinanceComputed(
        format.dates(DateShape.date).format(WorkspaceTime.wall(k.computedAt)),
      ),
  ],
  action: (context, result) => Wrap(
    children: [
      if (_allocation(result.total.current) case final k?)
        CostAllocationLinesButton(kpi: k),
      const CostAllocationRulesButton(),
    ],
  ),
);

/// The purchase and cost modules' views (#2582).
final purchaseModuleViews = <String, BiModuleView>{
  'purchases.ap_outstanding': _purchaseView(
    (l10n) => l10n.biPurchasesApTitle,
    (l10n) => l10n.biPurchasesApDefinition,
  ),
  'purchases.member_reimbursements_due': _purchaseView(
    (l10n) => l10n.biPurchasesMemberDueTitle,
    (l10n) => l10n.biPurchasesMemberDueDefinition,
  ),
  'purchases.pending_reviews': _purchaseView(
    (l10n) => l10n.biPurchasesPendingTitle,
    (l10n) => l10n.biPurchasesPendingDefinition,
    count: true,
    basis: (k, l10n, locale) => l10n.biPurchasesPendingBasis(
      biMoneyCell(k.pendingMinor, locale, k.currency),
    ),
  ),
  'cash.recorded_outflows': _purchaseView(
    (l10n) => l10n.biCashOutflowsTitle,
    (l10n) => l10n.biCashOutflowsDefinition,
    // How much of it the bank confirmed is an amount, no method: it stays
    // beside the figure.
    basis: (k, l10n, locale) => [
      l10n.biCashOutflowsBasis(k.outflows),
      if (k.outflowsConfirmedMinor case final c?)
        l10n.biCashOutflowsConfirmed(biMoneyCell(c, locale, k.currency)),
    ].join(' · '),
    method: (l10n) => [l10n.biCashNotBankBalance, l10n.biCashConfirmedDefinition],
  ),
  'purchases.operating_costs': _costView(
    (l10n) => l10n.biCostsOperatingTitle,
    (l10n) => l10n.biCostsOperatingDefinition,
  ),
  'assets.acquisitions': _costView(
    (l10n) => l10n.biAssetsAcquisitionsTitle,
    (l10n) => l10n.biAssetsAcquisitionsDefinition,
    method: (l10n) => l10n.biAssetsNotCost,
  ),
  'finance.recorded_contribution': _costView(
    (l10n) => l10n.biContributionTitle,
    (l10n) => l10n.biContributionDefinition,
    leftOut: (l10n) => l10n.biContributionNotProfit,
    ofSales: true,
  ),
  'assets.book_depreciation': _costView(
    (l10n) => l10n.biDepreciationTitle,
    (l10n) => l10n.biDepreciationDefinition,
    method: (l10n) => l10n.biDepreciationNoCash,
  ),
  'finance.contribution_after_depreciation': _costView(
    (l10n) => l10n.biAfterDepreciationTitle,
    (l10n) => l10n.biAfterDepreciationDefinition,
    leftOut: (l10n) => l10n.biContributionNotProfit,
    ofSales: true,
  ),
  'purchases.unbilled_commitments': _costView(
    (l10n) => l10n.biCommitmentsTitle,
    (l10n) => l10n.biCommitmentsDefinition,
    basis: (k, l10n, locale) => l10n.biCommitmentsBasis(
      biMoneyCell(k.unbilledOverdueMinor, locale, k.currency),
      biMoneyCell(k.unbilledUpcomingMinor, locale, k.currency),
    ),
    method: (l10n) => l10n.biCommitmentsNotForecast,
  ),
  'finance.cost_allocation': _allocationView,
  'purchases.forecast_outflows': _costView(
    (l10n) => l10n.biForecastTitle,
    (l10n) => l10n.biForecastDefinition,
    basis: (k, l10n, locale) => l10n.biCommitmentsBasis(
      biMoneyCell(k.unbilledOverdueMinor, locale, k.currency),
      biMoneyCell(k.unbilledUpcomingMinor, locale, k.currency),
    ),
    method: (l10n) => l10n.biCommitmentsNotForecast,
  ),
};
