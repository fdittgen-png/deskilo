// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money's invoicing work on What needs you: each entry of the "To do" card of
// /invoices, one line per kind of work, counted by the rule the card itself
// uses (InvoicingHomeData.todos), from the reads the invoicing home makes.
// Built here, where the features are composed, so neither money nor the
// workspace imports the other for it (attention_wiring.dart registers it).
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../../core/time/clock.dart';
import '../../features/events/providers/event_providers.dart';
import '../../features/money/application/receivables.dart';
import '../../features/money/application/receivables_answers.dart';
import '../../features/money/domain/billing_run_overview.dart';
import '../../features/money/presentation/invoicing/invoicing_home.dart'
    show InvoicingSource;
import '../../features/money/presentation/invoicing/invoicing_home_data.dart';
import '../../features/money/presentation/invoicing/invoicing_reads.dart';
import '../../features/money/providers/billing_run_overview_providers.dart';
import '../../features/money/providers/invoice_original_providers.dart';
import '../../features/money/providers/money_providers.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The "To do" of /invoices, for whoever may issue invoices, the person the
/// invoicing home is drawn for. A status of the invoices that cannot be read
/// fails the whole part, as the home then shows no entry either.
final invoicingTodoAttention = AttentionSource(
  id: 'invoicing',
  feature: WorkspaceFeature.invoicing,
  permissions: const {WorkspacePermission.issueInvoices},
  reads: [
    invoicesProvider,
    invoiceMatchesProvider,
    invoiceRemindersProvider,
    invoiceTransmissionsProvider,
    dunningRulesProvider,
    dunningHoldsProvider,
    eventsProvider,
    myPendingEventsProvider,
    unassignedMoneyProvider,
    invoicingOverviewProvider,
    invoicesWithoutOriginalProvider,
    billingRunOverviewProvider,
  ],
  lines: (ref) async {
    final wizard = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.invoicingWizard);
    final data = await _homeData(ref);
    return attentionOfTodos(
      data.todos,
      data.receivables,
      mode: data.mode,
      holdsUnassigned: data.holdsUnassigned,
      monthRoute: wizard ? '/invoicing/wizard' : '/invoices',
    );
  },
);

/// What the invoicing home would show now, read as its screen reads it: every
/// status of the invoices answered (a failure throws), the month to invoice,
/// the reminder mode, who holds money not assigned and the originals to keep.
Future<InvoicingHomeData> _homeData(Ref ref) async {
  // Every read is registered before the first await, so a change of any of
  // them while this one waits reads the list again rather than failing it.
  final now = ref.watch(clockProvider).now();
  // Built from the statuses as they stand: once one of them answers, the
  // reader changes and this list is read again with it.
  final reader = ref.watch(invoicingReaderProvider);
  // The home counts no original to keep until that list is read, and a
  // failed one as none: the same here.
  final originalsRead = ref
      .watch(invoicesWithoutOriginalProvider.future)
      .then((list) => list.length, onError: (Object _) => 0);
  // Which payments this person may confirm: waited for, so that the entry does
  // not come after the others. Unread, no payment is theirs to confirm.
  final decidableRead = ref
      .watch(myPendingEventsProvider.future)
      .then<void>((_) {}, onError: (Object _) {});
  // Every status the receivables are read from, before anything is counted:
  // an unread match is not "unpaid" (the home waits for the same reads).
  final statuses = (
    ref.watch(invoicesProvider.future),
    ref.watch(dunningRulesProvider.future),
    ref.watch(invoiceMatchesProvider.future),
    ref.watch(invoiceRemindersProvider.future),
    ref.watch(invoiceTransmissionsProvider.future),
    ref.watch(dunningHoldsProvider.future),
    ref.watch(eventsProvider.future),
    ref.watch(unassignedMoneyProvider.future),
  ).wait;
  final workspaceRead = ref.watch(currentWorkspaceProvider.future);
  // unread, the home names the source and counts none: the same here
  final runsRead = ref
      .watch(billingRunOverviewProvider.future)
      .then((o) => o, onError: (Object _) => BillingRunOverview.none);
  final overviewRead = ref.watch(invoicingOverviewProvider.future);
  final (workspace, overview, (invoices, rules, _, _, _, _, _, money)) = await (
    workspaceRead,
    overviewRead,
    statuses,
  ).wait;
  final originals = await originalsRead;
  final runs = await runsRead;
  await decidableRead;
  final receivables = reader.read(invoices);
  final currency = workspace?.currencyCode ?? '';
  return InvoicingHomeData(
    receivables: receivables,
    today: now,
    month: '',
    currency: currency,
    mode: rules.automatic ? ReminderMode.automatic : ReminderMode.byHand,
    toInvoice: [
      for (final e in overview.toInvoice)
        (customerId: e.memberId, currency: currency, amountMinor: e.totalCents),
    ],
    // A member whose preview failed leaves the month incomplete: the home
    // names the gap and still counts the members it read.
    toInvoicePartial: overview.unchecked.isNotEmpty,
    failed: {if (overview.unchecked.isNotEmpty) InvoicingSource.toInvoice},
    holdsUnassigned: money.holdersAmong(receivables),
    originalsToKeep: originals,
    notThrough: runs.notThrough,
    notIssued: notIssuedBesideMonth(
      runs.notIssued,
      monthPeriod: overview.period,
      monthCustomers: {for (final e in overview.toInvoice) e.memberId},
    ).length,
  );
}

/// One line per entry of [todos]: the month's invoices and its credit notes
/// apart (never netted), every other entry counting its invoices. A payment a
/// customer declared names its decision event, so the decision on that event
/// and this count say it once. Public for the agreement test, which checks
/// these lines against the To do card on one fixture.
@visibleForTesting
List<Attention> attentionOfTodos(
  List<Todo> todos,
  List<Receivable> receivables, {
  required ReminderMode mode,
  required Set<String> holdsUnassigned,
  required String monthRoute,
}) => [
  for (final t in todos)
    if (t.kind == TodoKind.invoiceTheMonth) ...[
      if (t.tally.count > 0)
        Attention(
          kind: AttentionKind.month,
          subject: 'invoicing',
          action: AttentionAction.issue,
          count: t.tally.count,
          route: monthRoute,
        ),
      if (t.credits.count > 0)
        Attention(
          kind: AttentionKind.month,
          subject: 'creditNotes',
          action: AttentionAction.invoicingTodo,
          count: t.credits.count,
          route: monthRoute,
        ),
    ] else
      Attention(
        kind: _rankOf(t.kind),
        subject: t.kind.name,
        action: AttentionAction.invoicingTodo,
        count: t.tally.count,
        route: '/invoices',
        waits: t.kind == TodoKind.confirmPayments
            ? _declared(receivables, t.tally.count, mode, holdsUnassigned)
            : const {},
      ),
];

/// What the customers still owe or have paid ranks as money that comes in, what is owed back to them as money that leaves;
/// the paperwork as the month.
AttentionKind _rankOf(TodoKind kind) => switch (kind) {
  TodoKind.shareReminders ||
  TodoKind.confirmPayments ||
  TodoKind.matchPayments => AttentionKind.moneyIn,
  TodoKind.payOutRefunds => AttentionKind.money,
  TodoKind.invoiceTheMonth ||
  TodoKind.notIssued ||
  TodoKind.notThrough ||
  TodoKind.rejectedEInvoices ||
  TodoKind.issueDrafts ||
  TodoKind.keepOriginals => AttentionKind.month,
};

/// The declared payments the "Confirm payments" entry counts, each named by
/// the event its decision answers, with the day it was declared. None when
/// two invoices share one declaration: their names would then count fewer
/// things than the entry does, and the line must keep the entry's count.
Map<String, DateTime?> _declared(
  List<Receivable> receivables,
  int count,
  ReminderMode mode,
  Set<String> holdsUnassigned,
) {
  final named = {
    for (final r in receivables)
      if (todoKindOf(r, mode, holdsUnassigned: holdsUnassigned) ==
          TodoKind.confirmPayments)
        switch (r.declaredEventId) {
          final id? => 'event:$id',
          null => 'invoice:${r.invoiceId}',
        }: r.declaredOn,
  };
  return named.length == count ? named : const {};
}
