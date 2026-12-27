// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures the server computes for a window of whole months, one function
// for several modules of the analytics page. Naming the function here lets
// the modules that share one also share its read.
//
// Pure Dart.
library;

import 'cost_allocation_rules.dart';
import 'kpi_bank.dart';
import 'kpi_customers.dart';
import 'kpi_items.dart';
import 'kpi_overview.dart';
import 'kpi_projects.dart';
import 'kpi_purchases.dart';
import 'kpi_sales.dart';
import 'kpi_vendors.dart';

/// One server function that answers a window of whole months, with every
/// module drawn from its answer.
enum BiWindowedFigure {
  finance('kpi_finance_summary', ['finance.invoiced', 'finance.collected']),
  purchases('kpi_purchases_summary', [
    'purchases.ap_outstanding',
    'purchases.member_reimbursements_due',
    'purchases.pending_reviews',
    'cash.recorded_outflows',
  ]),
  costs('kpi_costs_summary', [
    'purchases.operating_costs',
    'assets.acquisitions',
    'finance.recorded_contribution',
    'assets.book_depreciation',
    'finance.contribution_after_depreciation',
    'purchases.unbilled_commitments',
    'purchases.forecast_outflows',
  ]),
  costAllocation('kpi_cost_allocation', ['finance.cost_allocation']),
  memberships('kpi_memberships_current', ['people.active_memberships_current']),
  overdueReceivables('kpi_overdue_receivables', ['sales.overdue_receivables']),
  pendingActions('kpi_pending_actions_current', [
    'operations.pending_actions_current',
  ]),
  classPlaces('kpi_class_places', ['sessions.places_booked_ahead']),
  passesEnding('kpi_passes_ending', ['sessions.passes_ending']),
  openReceivables('kpi_open_receivables', [openReceivablesKpiId]),
  counterToday('kpi_counter_today', [counterTodayKpiId]),
  openQuotes('kpi_open_quotes', [openQuotesKpiId]),
  openPayables('kpi_open_payables', [openPayablesKpiId]),
  appointmentsAhead('kpi_appointments_ahead', [appointmentsAheadKpiId]),
  stockBelowMinimum('kpi_stock_below_minimum', [stockBelowMinimumKpiId]),
  customers('kpi_customer_quality', [
    'customers.payment_behaviour',
    'customers.dunning_load',
    'customers.credit_and_writeoff',
    'customers.concentration',
  ]),
  vendors('kpi_vendor_quality', [
    'vendors.spend',
    'vendors.category_spend',
    'vendors.payment_punctuality',
    'vendors.billing_lag',
    'vendors.delivery',
  ]),
  sales('kpi_sales_quality', [
    'sales.revenue_by_kind',
    'sales.revenue_by_service',
    'sales.room_margin',
  ]),
  items('kpi_item_margins', [
    'items.unit_prices',
    'items.product_margin',
    'items.vendor_margin',
  ]),
  bank('kpi_bank_movements', [
    'cash.bank_inflows',
    'cash.bank_outflows',
    'cash.bank_unallocated',
  ]),
  projectHours('kpi_project_hours', [projectHoursKpiId]),
  projectMargin('kpi_project_margin', [projectMarginKpiId]);

  const BiWindowedFigure(this.function, this.moduleIds);

  /// The function on the server.
  final String function;

  /// The modules its answer holds, by their registered metric.
  final List<String> moduleIds;

  /// The metric a shared read is asked under. The function itself asks for
  /// the rights of everything it answers, so any of its modules would do;
  /// always the same one makes two askers' requests one figure.
  String get metricId => moduleIds.first;

  /// The function's answer, typed as its single read types it.
  Object parse(Map<String, Object?> json) => switch (this) {
    finance => financeSummaryFromJson(json),
    purchases => purchaseSummaryFromJson(json),
    costs => costSummaryFromJson(json),
    costAllocation => costAllocationFromJson(json),
    memberships ||
    overdueReceivables ||
    pendingActions ||
    classPlaces ||
    passesEnding ||
    openReceivables ||
    counterToday ||
    openQuotes ||
    openPayables ||
    appointmentsAhead ||
    stockBelowMinimum => overviewFigureFromJson(json),
    customers => customerQualityFromJson(json),
    vendors => vendorQualityFromJson(json),
    sales => salesQualityFromJson(json),
    items => itemMarginsFromJson(json),
    bank => bankMovementsFromJson(json),
    projectHours => projectHoursFromJson(json),
    projectMargin => projectMarginFromJson(json),
  };

  /// The function [moduleId] is drawn from; null for seat use, whose window
  /// is two instants rather than whole months.
  static BiWindowedFigure? ofModule(String moduleId) {
    for (final f in values) {
      if (f.moduleIds.contains(moduleId)) return f;
    }
    return null;
  }
}
