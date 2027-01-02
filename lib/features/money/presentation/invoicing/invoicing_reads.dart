// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-d -- one reader for the invoicing screens: the home and the
// invoice page read an invoice the same way, from the same matches,
// reminders, rules, holds, transmissions and payment events, so the page
// and the line it was opened from cannot say two different things.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/parties/joined_records.dart';
import '../../../../core/time/clock.dart';
import '../../../events/providers/decidable_requests_provider.dart';
import '../../application/receivables.dart';
import '../../domain/customer_statement.dart';
import '../../domain/dunning.dart';
import '../../domain/invoice_commands.dart';
import '../../domain/invoice_queries.dart' show ReceiptDay;
import '../../domain/invoice_steps.dart';
import '../../providers/bank_statement_providers.dart'
    show WorkspaceFeature, enabledFeaturesSyncProvider;
import '../../providers/billing_run_overview_providers.dart';
import '../../providers/customer_statement_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show joinedRecordsProvider, workspaceMembersProvider;
import '../../providers/pay_back_providers.dart';
import '../../providers/rental_charge_providers.dart';
import '../../providers/unassigned_money_provider.dart';
import '../widgets/invoice_journey_view.dart';
import 'invoicing_home.dart' show InvoicingSource;
import 'receivables_adapter.dart';

export '../../providers/unassigned_money_provider.dart';

/// The reader of the invoices as receivables, now.
final invoicingReaderProvider = Provider.autoDispose<ReceivablesReader>((ref) {
  final payBacks = ref.watch(payBackReadProvider);
  final decidable = ref.watch(decidableRequestIdsProvider);
  return ReceivablesReader(
    matches:
        ref.watch(invoiceMatchesProvider).value ??
        const {}, // empty-ok: no receivable is built before it answered (below)
    reminders:
        ref.watch(invoiceRemindersProvider).value ??
        const {}, // empty-ok: no receivable is built before it answered (below)
    rules: ref.watch(dunningRulesProvider).value ?? DunningRules.defaults, // empty-ok: no receivable is built before it answered (below)
    now: ref.watch(clockProvider).now(),
    // The business's calendar day, from the workspace's own context.
    dayOf: ref.watch(invoicingBusinessProvider).dayOf,
    eventFactsOf: ref.watch(invoiceEventFactsProvider),
    transmissions:
        ref.watch(invoiceTransmissionsProvider).value ??
        const {}, // empty-ok: no receivable is built before it answered (below)
    held: {...?ref.watch(dunningHoldsProvider).value?.keys},
    payBackWaits: (id) => payBacks.waitOf(id) == PayBackWait.waiting,
    mayDecide: decidable.contains,
    fold: ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.settlementFold),
    joined: ref.watch(joinedRecordsProvider).value ?? JoinedRecords.none, // empty-ok: no receivable is built before it answered (below)
  );
});

/// The invoices as receivables now, through [invoicingReaderProvider]; null
/// while the invoices are not read. The pages opened from the home read this,
/// never a copy taken when they opened.
/// #3680 — nor while the matches, reminders or transmissions it reads are
/// not answered: an unread match is not "unpaid", an unread reminder not
/// "never reminded". A failed one is named on the home with Try again.
final invoicingReceivablesProvider = Provider.autoDispose<List<Receivable>?>((
  ref,
) {
  final statuses = [
    ref.watch(invoiceMatchesProvider),
    ref.watch(invoiceRemindersProvider),
    ref.watch(invoiceTransmissionsProvider),
    ref.watch(eventsProvider),
    // #3742 — the business's reminder rules, never their defaults.
    ref.watch(dunningRulesProvider),
    ref.watch(joinedRecordsProvider),
  ];
  if (statuses.any((r) => !r.hasValue)) return null;
  return switch (ref.watch(shownInvoicesProvider).value) {
    final invoices? => ref.watch(invoicingReaderProvider).read(invoices),
    null => null,
  };
});

/// The sources of the invoices' statuses that could not be read. While one
/// is here, nothing read from it is shown as read: the home names it with
/// Try again, and an invoice page offers no action.
final invoicingFailedSourcesProvider =
    Provider.autoDispose<Set<InvoicingSource>>(
      (ref) => {
        // #4414 kept: the failed sources, each named by the source banner
        if (ref.watch(shownInvoicesProvider).hasError || ref.watch(joinedRecordsProvider).hasError)
          InvoicingSource.invoices,
        // #4414 kept: as above
        if (ref.watch(invoiceMatchesProvider).hasError) InvoicingSource.matches,
        // #4414 kept: as above
        if (ref.watch(invoiceRemindersProvider).hasError)
          InvoicingSource.reminders,
        // #4414 kept: as above
        if (ref.watch(dunningHoldsProvider).hasError) InvoicingSource.holds,
        // #4414 kept: as above
        if (ref.watch(invoiceTransmissionsProvider).hasError)
          InvoicingSource.transmissions,
        // #4414 kept: as above
        if (ref.watch(unassignedMoneyProvider).hasError)
          InvoicingSource.credits,
        // #4414 kept: as above
        if (ref.watch(eventsProvider).hasError) InvoicingSource.declarations,
        // #4414 kept: as above
        if (ref.watch(dunningRulesProvider).hasError) InvoicingSource.rules,
      },
    );

/// #3680 — a status read is still running: nothing is counted yet (an
/// unread match is not "unpaid"). A failed one is a named source instead.
final invoicingStatusesWaitingProvider = Provider.autoDispose<bool>(
  (ref) => [
    ref.watch(invoiceMatchesProvider),
    ref.watch(invoiceRemindersProvider),
    ref.watch(invoiceTransmissionsProvider),
    ref.watch(eventsProvider),
    ref.watch(dunningRulesProvider),
    ref.watch(joinedRecordsProvider),
  ].any((r) => !r.hasValue && !r.hasError), // #4414 kept: still reading
);

/// Whether the list of the invoices and of their customers may be counted: every source of [InvoicingSource.statuses]
/// answered, and none is being read again. While one is, a customer may still join the list or leave it.
final invoicingListReadProvider = Provider.autoDispose<bool>(
  (ref) => [
    ref.watch(shownInvoicesProvider),
    ref.watch(invoiceMatchesProvider),
    ref.watch(invoiceRemindersProvider),
    ref.watch(dunningHoldsProvider),
    ref.watch(invoiceTransmissionsProvider),
    ref.watch(unassignedMoneyProvider),
    ref.watch(eventsProvider),
    ref.watch(dunningRulesProvider),
  ].every((r) => !r.isLoading),
);

/// Reads [source] again.
void retryInvoicingSource(WidgetRef ref, InvoicingSource source) =>
    switch (source) {
      InvoicingSource.invoices =>
        // #4414 kept: the same source stands for the members when it is they who did not answer
        ref.invalidate(ref.read(joinedRecordsProvider).hasError ? workspaceMembersProvider : invoicesProvider),
      InvoicingSource.matches => ref.invalidate(invoiceMatchesProvider),
      InvoicingSource.reminders => ref.invalidate(invoiceRemindersProvider),
      InvoicingSource.holds => ref.invalidate(dunningHoldsProvider),
      InvoicingSource.transmissions => ref.invalidate(
        invoiceTransmissionsProvider,
      ),
      InvoicingSource.credits => ref.invalidate(unassignedMoneyProvider),
      InvoicingSource.declarations => ref.invalidate(eventsProvider),
      InvoicingSource.rules => ref.invalidate(dunningRulesProvider),
      InvoicingSource.rentals => ref.invalidate(rentalsToInvoiceProvider),
      InvoicingSource.notIssued => readRunsAgain(ref),
      InvoicingSource.payments || InvoicingSource.toInvoice => null,
    };

/// #3671 — what each open invoice of a payment's payer can take of it now:
/// the server's own list (`payment_invoice_capacity_v1`), so the sheet never
/// offers a part the server refuses. Read again after every match; one
/// attempt, so a failure is said at once with Try again.
final paymentCapacityProvider = FutureProvider.autoDispose
    .family<Map<String, InvoiceCapacity>, String>((ref, paymentId) async {
      final id = ref.watch(invoicingBusinessProvider.select((b) => b.id));
      final commands = ref.watch(invoiceCommandsProvider);
      await ref.watch(invoiceMatchesProvider.future);
      final rows = await commands.paymentInvoiceCapacity(workspaceId: id, paymentLedgerId: paymentId);
      return {for (final c in rows) c.invoiceId: c};
    }, retry: (_, _) => null, name: 'paymentCapacityProvider');

/// The day the payment behind an account credit was received; null when no
/// match made the credit. One attempt, so a failure is said at once.
final creditReceiptDayProvider = FutureProvider.autoDispose
    .family<ReceiptDay?, String>(
      (ref, creditId) => ref
          .watch(invoiceQueriesProvider)
          .creditReceiptDay(
            workspaceId: ref.watch(
              invoicingBusinessProvider.select((b) => b.id),
            ),
            creditLedgerId: creditId,
          ),
      retry: (_, _) => null,
      name: 'creditReceiptDayProvider',
    );

/// #3840 — one customer's statement as of today, the server's snapshot
/// (`customer_statement_v1`): the one source of the customer page's figures
/// (still due, not yet applied and the balance, per currency, with the open
/// documents). Read again after every match; a failed read is not a figure.
final customerStatementProvider = FutureProvider.autoDispose
    .family<CustomerStatement, String>((ref, customerId) async {
      final business = ref.watch(invoicingBusinessProvider);
      final today = statementDayOf(business, ref.watch(clockProvider).now());
      final reader = ref.watch(customerStatementReaderProvider);
      // A match or a new invoice changes the statement: read it again.
      final matches = ref.watch(invoiceMatchesProvider.future);
      await ref.watch(shownInvoicesReadProvider);
      await matches;
      return reader.read(business.id, customerId, today);
    }, name: 'customerStatementProvider');

/// The payments and the reminders of one customer's invoices, one by one with their day. Read again after a payment or a
/// reminder.
final customerStepsProvider = FutureProvider.autoDispose.family<InvoiceSteps, String>((ref, customerId) {
  ref
    ..watch(invoiceMatchesProvider)
    ..watch(invoiceRemindersProvider);
  return ref
      .watch(invoiceQueriesProvider)
      .fetchInvoiceSteps(workspaceId: ref.watch(invoicingBusinessProvider).id, customerId: customerId);
}, name: 'customerStepsProvider');

/// The ways of paying the payment form of an invoice looks at for its proposal, the newest first.
final paymentFormWaysProvider = Provider.autoDispose<List<String?>>((ref) => ref.watch(usedPaymentWaysProvider));
