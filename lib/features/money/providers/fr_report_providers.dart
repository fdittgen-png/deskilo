// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the French sales report is made of: every document of the business with its money, whatever the page beside it
// shows, because a month is complete or it is wrong. The file and the list of its months are read here.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/jurisdiction/installed_vat_filings.dart';
import '../domain/fr_ereporting_events.dart';
import 'book_profile_providers.dart';
import 'money_providers.dart';
import 'money_workspace_seam.dart';
import 'till_sales_left_out_providers.dart';

/// Reads the events of the report now; null when the books no longer agree with the documents on the device.
final frReportEventsReaderProvider = Provider<Future<FrReportEvents?> Function(String workspaceId)>((ref) => (workspaceId) async {
  final context = ref.read(readyWorkspaceContextProvider);
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (context == null || workspace == null || workspace.id != workspaceId) {
    // without the business's tax reference and calendar no day of the report can be told
    throw StateError('the business is still being opened');
  }
  final source = ref.read(accountingExportSourceProvider);
  final invoices = await ref.read(invoicesProvider.future);
  final books = await source.readAllYears(workspaceId: workspaceId, invoices: invoices);
  if (books == null) return null;
  final reference = context.taxReference.set;
  return FrReportEvents.of(
    books.invoices,
    matches: books.matches,
    instalments: books.instalments,
    reference: reference,
    dayOf: context.calendar.dateOf,
    basis: EReportingBasis(
      homeCountry: eReportingCountry,
      onReceipts: taxPointBasisOf(
        InvoiceLegal.fromJson(workspace.invoiceLegal),
        workspace.countryCode,
        reference: reference,
      ).onReceipts,
    ),
  );
}, name: 'frReportEventsReaderProvider');

/// The months the report can be made for, those with a sale at the till among them, the latest first; without them as [frReportEventsReaderProvider] has no events.
final frReportMonthsProvider = FutureProvider.autoDispose.family<({List<DateTime>? months}), String>((ref, workspaceId) async {
  // asked again when a document or the business changes
  ref
    ..watch(readyWorkspaceContextProvider)
    ..watch(invoicesProvider);
  final readEvents = ref.watch(frReportEventsReaderProvider);
  final till = ref.watch(tillInReturnsReaderProvider);
  final events = await readEvents(workspaceId);
  if (events == null) return (months: null);
  final months = {...events.months, ...?await till?.months(workspaceId)};
  return (months: months.toList()..sort((a, b) => b.compareTo(a)));
}, name: 'frReportMonthsProvider');
