// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is sold at the till stands in no invoice, and the books and the returns are made from invoices. How much a period
// leaves out that way, so that a page can say it.

/// A period of one business, from its first to its last day; with an issuer only what that issuer sold.
typedef TillSalesPeriod = ({String workspaceId, DateTime from, DateTime to, String? issuerSiteId});

/// What is missing in one currency: the sales with their total, and beside them the corrections with what they took back.
typedef TillSalesLeftOut = ({String currency, int sales, int salesMinor, int corrections, int correctionsMinor});

/// Counts the sales and corrections at the till of a period.
abstract interface class TillSalesLeftOutReader {
  /// One entry for each currency with a sale or a correction in [period]; none when there is nothing to say.
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period);
}
