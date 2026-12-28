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

/// The business's tax reference and calendar are not there yet, so no day of the report can be told.
class FrReportNotReady implements Exception {
  /// Says that the business is still being opened.
  const FrReportNotReady();
}

/// Reads the events of the report now; null when the books no longer agree with the documents on the device.
final frReportEventsReaderProvider = Provider<Future<FrReportEvents?> Function(String workspaceId)>((ref) => (workspaceId) async {
  final context = ref.read(readyWorkspaceContextProvider);
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (context == null || workspace == null || workspace.id != workspaceId) throw const FrReportNotReady();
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

/// The months the report can be made for, the latest first; without them as [frReportEventsReaderProvider] has no events.
final frReportMonthsProvider = FutureProvider.autoDispose.family<({List<DateTime>? months}), String>((ref, workspaceId) async {
  // asked again when a document or the business changes
  ref
    ..watch(readyWorkspaceContextProvider)
    ..watch(invoicesProvider);
  return (months: (await ref.watch(frReportEventsReaderProvider)(workspaceId))?.months);
}, name: 'frReportMonthsProvider');
