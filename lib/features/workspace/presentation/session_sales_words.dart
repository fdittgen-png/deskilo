// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the three amounts of the classes. None of them is called revenue: they answer three questions and are
// never added.
import '../../../l10n/app_localizations.dart';
import '../domain/kpi_session_sales.dart';

/// The name of one of the amounts of the classes and how it is counted; null for any other figure.
({String title, String counted})? sessionSalesWords(AppLocalizations l10n, String metricId) => switch (metricId) {
  salesInvoicedKpiId => (title: l10n.sessionSalesInvoicedTitle, counted: l10n.sessionSalesInvoicedCounted),
  salesReceivedKpiId => (title: l10n.sessionSalesReceivedTitle, counted: l10n.sessionSalesReceivedCounted),
  sessionsValueKpiId => (title: l10n.sessionSalesWorthTitle, counted: l10n.sessionSalesWorthCounted),
  _ => null,
};
