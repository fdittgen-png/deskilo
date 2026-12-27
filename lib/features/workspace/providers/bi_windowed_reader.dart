// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The windowed figures of the analytics page, by the function that computes
// them: how one is read where there is no server batch (the demonstration,
// tests), and how a module's own measure is taken from the shared answer.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/fan_out_batch_reader.dart';
import '../domain/bi_result.dart';
import '../domain/bi_windowed_figure.dart';
import '../domain/cost_allocation_rules.dart';
import '../domain/kpi_bank.dart';
import '../domain/kpi_customers.dart';
import '../domain/kpi_items.dart';
import '../domain/kpi_overview.dart';
import '../domain/kpi_projects.dart';
import '../domain/kpi_purchases.dart';
import '../domain/kpi_sales.dart';
import '../domain/kpi_session_sales.dart';
import '../domain/kpi_sessions.dart';
import '../domain/kpi_vendors.dart';
import '../domain/session_measure.dart';
import '../domain/session_sales_measure.dart';
import 'bi_bank_reader.dart';
import 'bi_cost_allocation_reader.dart';
import 'bi_customer_reader.dart';
import 'bi_item_reader.dart';
import 'bi_overview_reader.dart';
import 'bi_project_reader.dart';
import 'bi_purchase_reader.dart';
import 'bi_sales_reader.dart';
import 'bi_vendor_reader.dart';
import 'cost_allocation_providers.dart';
import 'customer_kpi_providers.dart';
import 'item_kpi_providers.dart';
import 'kpi_providers.dart';
import 'overview_kpi_providers.dart';
import 'project_kpi_providers.dart';
import 'sales_kpi_providers.dart';
import 'vendor_kpi_providers.dart';

/// Reads one windowed figure from its single-figure repository. The
/// repositories are looked up at each read, so asking for one figure never
/// builds the repositories of the others.
WindowedFigureReader windowedFigureReader(Ref ref) =>
    (figure, workspaceId, {required fromMonth, required toMonth}) {
      Future<OverviewFigure> current() => ref
          .read(overviewKpiRepositoryProvider)
          .figure(workspaceId, figure.metricId, fromMonth: fromMonth, toMonth: toMonth);
      return switch (figure) {
        BiWindowedFigure.finance =>
          ref.read(financeKpiRepositoryProvider).summary(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.purchases =>
          ref.read(purchaseKpiRepositoryProvider).summary(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.costs =>
          ref.read(costKpiRepositoryProvider).summary(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.costAllocation =>
          ref.read(costAllocationRepositoryProvider).summary(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.memberships ||
        BiWindowedFigure.overdueReceivables ||
        BiWindowedFigure.pendingActions ||
        BiWindowedFigure.classPlaces ||
        BiWindowedFigure.passesEnding ||
        BiWindowedFigure.openReceivables ||
        BiWindowedFigure.counterToday ||
        BiWindowedFigure.openQuotes ||
        BiWindowedFigure.openPayables ||
        BiWindowedFigure.appointmentsAhead ||
        BiWindowedFigure.stockBelowMinimum => current(),
        BiWindowedFigure.customers =>
          ref.read(customerKpiRepositoryProvider).quality(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.vendors =>
          ref.read(vendorKpiRepositoryProvider).quality(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.sales =>
          ref.read(salesKpiRepositoryProvider).quality(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.items =>
          ref.read(itemKpiRepositoryProvider).quality(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.bank =>
          ref.read(bankKpiRepositoryProvider).movements(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.projectHours =>
          ref.read(projectKpiRepositoryProvider).hours(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
        BiWindowedFigure.projectMargin =>
          ref.read(projectKpiRepositoryProvider).margin(workspaceId, fromMonth: fromMonth, toMonth: toMonth),
      };
    };

/// The measure module [moduleId] takes from [answer], the whole answer of its
/// function for one period, judged as the module's own page judges it. A
/// finance figure in another currency than [currency] is unknown, never
/// converted; null for an answer of a kind this client has no measure for.
BiMeasure? windowedMeasure(Object? answer, String moduleId, {required String currency}) => switch (answer) {
  final FinanceSummaryKpi k => biFinanceMeasure(k, moduleId, currencyCompatible: k.currency == currency),
  final PurchaseSummaryKpi k => purchaseMeasure(k, moduleId, currencyCompatible: k.currency.isNotEmpty),
  final CostSummaryKpi k => costMeasure(k, moduleId, currencyCompatible: k.currency.isNotEmpty),
  final CostAllocationKpi k => allocationMeasure(
    k,
    k.allocatedMinor,
    currencyCompatible: k.currency.isNotEmpty,
  ),
  final OverviewFigure f => overviewMeasure(f),
  final CustomerQualityKpi k => customerMeasure(k, moduleId, currencyCompatible: k.currency.isNotEmpty),
  final VendorQualityKpi k => vendorMeasure(k, moduleId, currencyCompatible: k.currency.isNotEmpty),
  final SalesQualityKpi k => salesMeasure(k, moduleId, currencyCompatible: k.currency.isNotEmpty),
  final ItemMarginsKpi k => itemMeasure(k, moduleId, currencyCompatible: k.currency.isNotEmpty),
  final BankMovementsKpi k => bankMeasure(
    k,
    moduleId,
    currencyCompatible: {for (final a in k.accounts) a.currency}.length == 1,
  ),
  final ProjectHoursKpi k => projectHoursMeasure(k),
  final ProjectMarginKpi k => projectMarginMeasure(k, currencyCompatible: k.currency.isNotEmpty),
  final SessionsHeldKpi k => sessionMeasure(k, k.whole, moduleId),
  // the first currency of an answer stands for it where no one asks for another
  final SessionSalesKpi k => switch (currency.isEmpty ? k.currencies.firstOrNull : k.inCurrency(currency)) {
    final whole? => sessionSalesMeasure(k, whole, whole.whole, moduleId),
    null => null,
  },
  _ => null,
};
