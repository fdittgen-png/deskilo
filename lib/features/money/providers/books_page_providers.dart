// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of the books reads beside the chart: the day the accounts
// apply from, and whether the year's journal can be written.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceDay;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookPeriod;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/read_to_end.dart';
import '../application/generic_journal_export.dart';
import '../domain/book_start.dart';
import 'book_period_providers.dart';
import 'book_profile_providers.dart';
import 'money_providers.dart';
import 'money_workspace_seam.dart' show WorkspaceFeature, enabledFeaturesProvider;
import 'till_sales_left_out_providers.dart';

/// The days the business's documents carry and the day its accounts apply
/// from, worked out for the business and its day. A failed read of the closed periods fails this too: a start is
/// never guessed over a closed period. Whether they are asked for depends on the functions, so it is held until then.
final bookStartProvider = FutureProvider.autoDispose
    .family<({DateTime start, List<DateTime> documentDays}), ({String workspaceId, DateTime today})>((ref, scope) => readToEnd(ref, () async {
  final invoicesRead = ref.watch(invoicesProvider.future), profilesRead = ref.watch(bookProfilesProvider.future);
  final features = await ref.watch(enabledFeaturesProvider.future);
  final invoices = await invoicesRead;
  final profiles = await profilesRead;
  final days = [for (final i in invoices) i.issuedOn];
  // Without the feature nothing is closed: the server refuses to list periods then.
  final closed = features.contains(WorkspaceFeature.accountingPeriods)
      ? (await ref.watch(bookPeriodsProvider(scope.workspaceId).future)).periods
      : const <BookPeriod>[];
  final book = profiles.firstOrNull;
  return (
    documentDays: days,
    start: bookStartDay(
      documentDays: days,
      today: scope.today,
      fiscalMonth: book?.fiscalYearStartMonth ?? 1,
      fiscalDay: book?.fiscalYearStartDay ?? 1,
      periods: closed,
    ),
  );
}), name: 'bookStartProvider');

/// The journal of the year of the latest document or sale at the till, or why there is none;
/// null while the business has neither. Only a business with one is
/// asked for its books, so it is held until both are there.
final bookYearCheckProvider = FutureProvider.autoDispose.family<GenericJournal?, String>((ref, workspaceId) => readToEnd(ref, () async {
  final profilesRead = ref.watch(bookProfilesProvider.future);
  final chart = ref.watch(bookChartProvider.future); // a changed account asks again
  final tillRead = ref.watch(tillReachProvider((workspaceId: workspaceId, window: null)).future);
  final invoices = await ref.watch(invoicesProvider.future);
  final profiles = await profilesRead;
  await chart;
  final lastTillSale = (await tillRead).lastSale;
  final year = exportYearOf(invoices, lastTillSale);
  if (year == null) return null;
  return ref
      .watch(accountingExportSourceProvider)
      .check(workspaceId: workspaceId, year: year, invoices: invoices, profiles: profiles, lastTillSale: lastTillSale);
}), name: 'bookYearCheckProvider');
