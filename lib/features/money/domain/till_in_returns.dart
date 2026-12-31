// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the returns of a period hold of the till, as the server sorts it: the sales and corrections in it, the days nobody
// closed, and what the French sales report is made of.
import 'till_sales_left_out.dart';
import 'till_vat_days.dart';

export 'till_issued.dart';
export 'till_vat_days.dart';

/// The days a return or a report covers, both included.
typedef TillReturnPeriod = ({String workspaceId, DateTime from, DateTime to});

/// A day of a till that is in the return and not in the books, because nobody closed it.
typedef TillDayNotClosed = ({DateTime day, String till, int totalMinor});

/// The sales to private persons of one day at one rate, goods apart from services; a correction counts below zero.
typedef TillReportDay = ({DateTime day, bool goods, double percent, int netCents, int taxCents, int receipts});

/// The money taken for services, or given back for them, on one day at one rate.
typedef TillReportMoney = ({DateTime day, double percent, int grossCents, int taxCents});

/// A receipt the French sales report cannot sort, with the server's word for why.
typedef TillReportOpen = ({String receiptId, String number, DateTime day, String reason});

/// The till in the returns of one period, in the currency of the business.
class TillInReturns {
  const TillInReturns({
    required this.currency,
    this.sales = 0,
    this.salesMinor = 0,
    this.corrections = 0,
    this.correctionsMinor = 0,
    this.notClosed = const [],
    this.days = const [],
    this.money = const [],
    this.open = const [],
  });

  final String currency;
  final int sales;
  final int salesMinor;
  final int corrections;
  final int correctionsMinor;
  final List<TillDayNotClosed> notClosed;
  final List<TillReportDay> days;
  final List<TillReportMoney> money;
  final List<TillReportOpen> open;
}

/// Tells what the returns hold of the till, and takes in what one was declared without.
abstract interface class TillInReturnsReader {
  /// The till in [period]; null where the server does not have it in returns yet.
  Future<TillInReturns?> read(TillReturnPeriod period);

  /// The first day of every month the French sales report has something of the till for.
  Future<List<DateTime>> months(String workspaceId);

  /// Lets the next return correct the declared return [declarationId] by the sales at the till it was declared without.
  Future<void> takeIn(String declarationId);
}

/// One source of everything a page says about the till: what the returns leave out, what the books and what the documents
/// leave out, and what the returns hold.
abstract interface class TillSalesCounts implements TillSalesLeftOutReader {
  /// Counts what the books leave out.
  TillSalesLeftOutReader get ofBooks;

  /// Counts what a file written from the documents leaves out.
  TillSalesLeftOutReader get ofDocuments;

  /// Tells what the returns hold.
  TillInReturnsReader get inReturns;

  /// Tells the till day by day.
  TillVatDaysReader get byDay;
}
