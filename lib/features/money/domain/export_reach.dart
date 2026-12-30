// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How far an export reaches: the newest year with an invoice or a sale at the till, and the last day in it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;

import 'till_vat_days.dart';

/// The days an export is narrowed to, both included.
typedef ExportWindow = ({DateTime from, DateTime to});

/// The days a page chose for an export: those it narrowed the documents to, and the month of the French sales report. Without the
/// first the export is of everything, without the second of the latest month.
typedef ExportDays = ({ExportWindow? window, DateTime? reportMonth});

/// Whose till is asked, and for which days; no window is everything it ever sold.
typedef TillReachScope = ({String workspaceId, ExportWindow? window});

/// What is known of the last day a till sold on.
class TillReach {
  const TillReach({this.lastSale, this.unread});

  /// The last day with a sale or a correction; null where there is none, and where it is not known.
  final DateTime? lastSale;

  /// Why it could not be read; null when it was.
  final Object? unread;
}

/// The last day the till of [scope] sold on, as [reader] tells it; null where it never did. Throws when it cannot be read.
Future<DateTime?> lastTillSale(TillVatDaysReader? reader, TillReachScope scope) async {
  if (reader == null) return null;
  var window = scope.window;
  if (window == null) {
    final years = await reader.years(scope.workspaceId);
    if (years.isEmpty) return null;
    final newest = years.reduce((a, b) => a > b ? a : b);
    window = (from: DateTime(newest), to: DateTime(newest, 12, 31));
  }
  final sold = await reader.read((workspaceId: scope.workspaceId, from: window.from, to: window.to));
  final days = [for (final d in sold.days) d.day, for (final r in sold.unsplit) r.day];
  // a year whose sales come to nothing at every rate lists no day and is still a year that sold
  if (days.isEmpty) return scope.window == null ? window.to : null;
  return latestOf(days);
}

/// The latest of [days]; null when there is none.
DateTime? latestOf(Iterable<DateTime> days) => days.isEmpty ? null : days.reduce((a, b) => a.isAfter(b) ? a : b);

/// The last day of [invoices] and of the till's [lastSale]: the books are read to the fiscal year that holds it.
DateTime? exportLastDay(List<Invoice> invoices, DateTime? lastSale) => switch (latestOf(invoices.map((i) => i.issuedAt))) {
  final issued? => latestOf([DateTime(issued.year, issued.month, issued.day), ?lastSale]),
  null => lastSale,
};

/// The year the files are made for: the newest with one of [invoices] or with the till's [lastSale]; null without either.
/// In a [window] no later year than its last counts.
int? exportYearOf(List<Invoice> invoices, DateTime? lastSale, {ExportWindow? window}) {
  final years = [
    for (final i in invoices)
      if (window == null || i.issuedAt.year <= window.to.year) i.issuedAt.year,
    ?lastSale?.year,
  ];
  return years.isEmpty ? null : years.reduce((a, b) => a > b ? a : b);
}
