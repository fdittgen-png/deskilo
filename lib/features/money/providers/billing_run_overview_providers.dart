// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the runs that issue invoices by themselves did last and could not make, for whoever issues invoices.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/billing_run_overview.dart';
import 'money_providers.dart';
import 'money_workspace_seam.dart';

/// Reads the last run and what is missing once more: after a step of the list and on Try again.
void readRunsAgain(WidgetRef ref) => ref.invalidate(billingRunOverviewProvider);

/// The last run and what is missing, read again after each run and each invoice. Nothing is read for a person who may not
/// issue invoices or while the business does not invoice.
final billingRunOverviewProvider = FutureProvider.autoDispose<BillingRunOverview>((ref) async {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoicing) ||
      !ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices)) {
    return BillingRunOverview.none;
  }
  // An invoice made anywhere in the app ends its row. Waited for, so that one change of the invoices is one reading here and
  // not one when they are asked for and one when they answer; invoices that cannot be read do not hide this list.
  final repository = ref.watch(billingRulesRepositoryProvider);
  // its failure is said where it is awaited, not while the invoices still are
  final business = currentWorkspaceId(ref)..ignore();
  await ref.watch(invoicesProvider.future).then<void>((_) {}, onError: (Object _) {});
  final workspaceId = await business;
  return workspaceId == null ? BillingRunOverview.none : repository.fetchRunOverview(workspaceId);
}, retry: (_, _) => null, name: 'billingRunOverviewProvider');
