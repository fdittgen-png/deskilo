// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a member's month stands once an invoice covers it, read once for every page and every printed document.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/invoice_balance.dart';
import 'invoice_book_providers.dart';
import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';
import 'month_bills_provider.dart';
import 'recorded_invoices.dart';

part 'month_settlement_provider.g.dart';

/// The settlement of [memberId]'s month [period] ('yyyy-MM'), null while no invoice covers it. What of the month no
/// document holds comes from the lines the next bill is made of; when these cannot be read, the settlement says so
/// ([PeriodSettlement.unbilled] is null) and the documents are still answered. Read again after every change of an
/// invoice, a payment, a booking or an entry of the account.
@riverpod
Future<PeriodSettlement?> monthSettlement(Ref ref, String memberId, String period) async {
  ref.watch(billedChangeProvider);
  final queries = ref.watch(invoiceQueriesProvider);
  final invoicesRead = ref.watch(shownInvoicesReadProvider)..ignore();
  final matchesRead = ref.watch(invoiceMatchesProvider.future)..ignore();
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  final invoices = await invoicesRead;
  final matches = await matchesRead;
  PeriodSettlement? settle(Iterable<InvoiceLine>? lines) =>
      settlementOfPeriod(period, memberId, invoices, matches, monthLines: lines, currency: workspace?.currencyCode);
  // A bill is dear to compute: it is asked for only where a document covers the month.
  if (workspace == null || settle(null) == null) return null;
  try {
    final bill = await queries.previewInvoice(workspaceId: workspace.id, memberId: memberId, period: period);
    return settle(bill.lines);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'what of the month no document holds could not be read', error: e, stackTrace: st);
    return settle(null);
  }
}
