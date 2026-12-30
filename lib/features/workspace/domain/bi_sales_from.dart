// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which sales a money figure of the analysis holds. An estimate draws on from
// its figure, so it holds the same ones, and says so beside itself.
import 'bi_result.dart';
import 'kpi_purchases.dart';
import 'kpi_session_sales.dart';

/// Where the sales in a figure come from.
enum BiSalesFrom {
  /// Invoices alone: what the till sold is not in the figure.
  invoices,

  /// Invoices and the sales at the till.
  invoicesAndTill,
}

/// Which sales the figure [m] of the module [moduleId] holds; null for a figure that is made of none.
///
/// The two figures of the costs say it themselves: a server that does not count the till answers without its part.
BiSalesFrom? biSalesFrom(String moduleId, BiMeasure m) => switch (moduleId) {
  'finance.invoiced' ||
  'finance.collected' ||
  'sales.revenue_by_kind' ||
  'sales.revenue_by_service' => BiSalesFrom.invoices,
  'finance.recorded_contribution' || 'finance.contribution_after_depreciation' => switch (m.detail) {
    CostSummaryKpi(tillCounted: true) => BiSalesFrom.invoicesAndTill,
    _ => BiSalesFrom.invoices,
  },
  salesInvoicedKpiId || salesReceivedKpiId => BiSalesFrom.invoicesAndTill,
  _ => null,
};
