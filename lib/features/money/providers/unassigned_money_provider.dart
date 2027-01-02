// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money received and not assigned, as one read for every screen: the lists of
// invoices, the journey of one invoice and the pages that match payments.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/unassigned_money.dart';
import 'credit_move_providers.dart';
import 'money_providers.dart';
import 'money_workspace_seam.dart' show currentWorkspaceProvider, joinedRecordsProvider;

/// Money received and not assigned, in ONE read: the workspace's ledger
/// (one `fetchWorkspaceLedger`), the payments matches consumed (one read of
/// the junction, one of the moved credits) and the invoices; grouped per
/// customer. It depends on the invoices, the matches and the business only:
/// a reminder, a hold or a rule changes nothing here and reads nothing again.
/// The ledger rows are read through the same rule as the invoices
/// (`may_view_member_finances`, 0131): whoever sees a customer's invoice sees
/// their account. A failed read fails this one source, named on the home.
final unassignedMoneyProvider = FutureProvider.autoDispose<UnassignedMoney>((
  ref,
) async {
  final (id, currency) = ref.watch(
    invoicingBusinessProvider.select((b) => (b.id, b.currency)),
  );
  if (id.isEmpty) return _unassignedBeforeBusiness(ref, currency);
  final invoiceQueries = ref.watch(invoiceQueriesProvider);
  final moves = ref.watch(creditMoveCommandsProvider);
  final accounts = ref.watch(memberAccountQueriesProvider);
  // Every dependency is registered before the first await: a read that
  // registers one after it fails for good when the business changes while
  // it waits (its ref is gone), and nothing reads it again.
  final invoicesRead = ref.watch(shownInvoicesReadProvider);
  // A match writes junction rows: it refreshes this answer.
  final matchesRead = ref.watch(invoiceMatchesProvider.future);
  final joinedRead = ref.watch(joinedRecordsProvider.future)..ignore();
  final invoices = await invoicesRead;
  await matchesRead;
  final use = await readPaymentUse(
    invoices: invoiceQueries,
    moves: moves,
    workspaceId: id,
  );
  final ledger = await accounts.fetchWorkspaceLedger(id);
  refuseUnreadableLedger(id);
  final joined = await joinedRead;
  return UnassignedMoney(
    currency: currency,
    paymentsOf: unassignedPaymentsByCustomer(
      ledger: ledger,
      use: use,
      invoices: invoices,
      joined: joined,
    ),
  );
}, name: 'unassignedMoneyProvider');

/// The answer of [unassignedMoneyProvider] while no business is known, so there
/// is nothing to ask with. Once one is known, that provider starts anew: this
/// run then waits for good rather than answer "no money" in between.
Future<UnassignedMoney> _unassignedBeforeBusiness(Ref ref, String currency) async {
  final open = await ref.watch(currentWorkspaceProvider.future);
  if (open == null) return UnassignedMoney(currency: currency, paymentsOf: const {});
  return Completer<UnassignedMoney>().future;
}

/// #3913 — a ledger read of [workspaceId] that left rows out (a kind or a
/// category this version cannot read) leaves the money not assigned
/// unknown, never smaller: nobody is reminded on it.
@visibleForTesting
void refuseUnreadableLedger(String workspaceId) {
  if (ledgerLeftOut('ws:$workspaceId') > 0) throw const LedgerRowsUnreadable();
}

/// #3913 — whether the money not assigned is unknown because ledger rows
/// could not be read (said as such, never as a failed read or a zero).
bool unassignedMoneyUnreadable(AsyncValue<UnassignedMoney> read) =>
    read.error is LedgerRowsUnreadable;

/// The unassigned money once it is read, or null while it is not (loading,
/// reloading or failed): unknown is not none.
UnassignedMoney? unassignedMoneyKnown(AsyncValue<UnassignedMoney> read) =>
    // #4414 kept: only a current answer is counted
    read.isLoading || read.hasError ? null : read.value;

/// What of the payments of [customerId] is still free for an invoice in
/// [currency] ([UnassignedMoney.freeFor]); null while it is not known: not read
/// yet, or not readable. An answer that is being read again still counts.
int? freeMoneyOf(
  AsyncValue<UnassignedMoney> read, {
  required String customerId,
  required String currency,
}) => read.hasError ? null : read.value?.freeFor(customerId, currency);
