// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of the books reads beside the chart: the day the accounts
// apply from, and whether the year's journal can be written.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookPeriod;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart' show enabledFeaturesProvider;
import '../application/generic_journal_export.dart';
import '../domain/book_start.dart';
import 'book_period_providers.dart';
import 'book_profile_providers.dart';
import 'money_providers.dart';

/// The days the business's documents carry and the day its accounts apply
/// from, worked out for the business and its day. A failed read of the closed periods fails this too: a start is
/// never guessed over a closed period.
final bookStartProvider = FutureProvider.autoDispose
    .family<({DateTime start, List<DateTime> documentDays}), ({String workspaceId, DateTime today})>((ref, scope) async {
  final features = await ref.watch(enabledFeaturesProvider.future);
  final invoices = await ref.watch(invoicesProvider.future);
  final profiles = await ref.watch(bookProfilesProvider.future);
  final days = [for (final i in invoices) i.issuedAt];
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
});

/// The journal of the year of the latest document, or why there is none;
/// null while the business has no document.
final bookYearCheckProvider = FutureProvider.autoDispose.family<GenericJournal?, String>((ref, workspaceId) async {
  final invoices = await ref.watch(invoicesProvider.future);
  final profiles = await ref.watch(bookProfilesProvider.future);
  await ref.watch(bookChartProvider.future); // a changed account asks again
  if (invoices.isEmpty) return null;
  final year = invoices.map((i) => i.issuedAt.year).reduce((a, b) => a > b ? a : b);
  return ref
      .watch(accountingExportSourceProvider)
      .check(workspaceId: workspaceId, year: year, invoices: invoices, profiles: profiles);
});
