// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a country gets from the app, as the one sentence a person reads while choosing it: the coverage has a cell per
// operation with eight possible answers each, and a choice needs one answer over the three that decide it.
import 'country_coverage.dart';

/// Which sentence a country choice shows, from the most the app does for a country to the least.
enum CountrySummary {
  /// Invoices, e-invoices and the VAT return.
  ready,

  /// Invoices and e-invoices; the VAT return is filled in on the tax office's own site.
  ownReturn,

  /// Invoices and e-invoices, in a country that has no VAT return.
  noVatReturn,

  /// Invoices; the tax adviser answers for the rest.
  invoicesOnly,
}

/// The sentence for [coverage], read from its VAT return, its e-invoice and the sending of the e-invoice.
CountrySummary countrySummaryOf(CountryCoverage coverage) {
  // Sending counts only where the country is known to ask for it and nothing sends: an e-invoice that cannot reach the
  // prescribed platform is not ready. An unknown duty to send leaves the e-invoice usable; the details name it.
  final eInvoices =
      _works(coverage[CoverageOperation.einvoiceGeneration].status) &&
      coverage[CoverageOperation.einvoiceTransmission].status != CoverageStatus.unavailable;
  if (!eInvoices) return CountrySummary.invoicesOnly;
  return switch (coverage[CoverageOperation.vatFiling].status) {
    CoverageStatus.testOnly ||
    CoverageStatus.qualified ||
    CoverageStatus.stale ||
    CoverageStatus.needsSetup => CountrySummary.ready,
    CoverageStatus.unavailable => CountrySummary.ownReturn,
    CoverageStatus.notApplicable => CountrySummary.noVatReturn,
    CoverageStatus.unknown || CoverageStatus.catalogueOnly => CountrySummary.invoicesOnly,
  };
}

/// Whether the app does an operation of [status], whatever is still to confirm or to fill in.
bool _works(CoverageStatus status) => switch (status) {
  CoverageStatus.testOnly || CoverageStatus.qualified || CoverageStatus.stale || CoverageStatus.needsSetup => true,
  CoverageStatus.notApplicable ||
  CoverageStatus.unknown ||
  CoverageStatus.unavailable ||
  CoverageStatus.catalogueOnly => false,
};
