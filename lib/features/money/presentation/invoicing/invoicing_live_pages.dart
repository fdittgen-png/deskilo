// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-f -- the pages the invoicing home opens over itself, on the
// CURRENT reads: the customer page and the reminder queue follow the
// invoices and the one answer of money received and not assigned as they
// change, so a page opened before that answer landed never offers a
// reminder the answer then forbids.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../application/payment_candidates.dart';
import '../../application/receivables.dart';
import '../../application/reminder_queue.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../customer_statement_period_print.dart';
import '../customer_statement_print.dart';
import '../goods_with_customer_section.dart';
import 'assign_payment_sheet.dart';
import 'customer_page.dart';
import 'customer_rentals_entry.dart';
import 'invoicing_reads.dart';
import 'reminder_queue_screen.dart';

/// What the live pages read now: the receivables (empty while not read),
/// the money not assigned (null while not known), the mode and the day.
typedef _Now = ({
  List<Receivable>? receivables,
  ({Set<String> holders, Map<String, int> Function(String) creditOf})? money,
  ReminderMode mode,
  DateTime today,
});

_Now _now(WidgetRef ref) {
  final receivables = ref.watch(invoicingReceivablesProvider);
  final known = unassignedMoneyKnown(ref.watch(unassignedMoneyProvider));
  // #3742 — the receivables wait for the rules: no page shows a reminder
  // state on the defaults.
  final rules = ref.watch(dunningRulesProvider).value;
  final dayOf = ref.watch(invoicingBusinessProvider).dayOf;
  return (
    receivables: receivables,
    money: known == null || receivables == null
        ? null
        : (holders: known.holdersAmong(receivables), creditOf: known.creditOf),
    mode: rules?.automatic ?? false // empty-ok: the receivables above are null until the rules are read
        ? ReminderMode.automatic
        : ReminderMode.byHand,
    today: dayOf(ref.watch(clockProvider).now()),
  );
}

/// The customer page on the current reads: while who holds money is not
/// known, its credit is "not read" and it offers no Remind.
class LiveCustomerPage extends ConsumerWidget {
  const LiveCustomerPage({
    super.key,
    required this.customerId,
    required this.onOpenInvoice,
    required this.onAction,
    this.onClose,
  });

  final String customerId;
  final ValueChanged<String> onOpenInvoice;
  final ValueChanged<InvoiceAction> onAction;

  /// #3614 — set when the customer stands beside the list: its close.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = _now(ref);
    final known = unassignedMoneyKnown(ref.watch(unassignedMoneyProvider));
    final payments = known?.paymentsOf[customerId] ?? const <PaymentLeft>[];
    final steps = ref.watch(customerStepsProvider(customerId));
    final name =
        (now.receivables ?? const <Receivable>[])
            .where((r) => r.customerId == customerId)
            .firstOrNull
            ?.customerName ??
        '';
    return CustomerPage(
      customerId: customerId,
      // #3913 — unknown because ledger entries could not be read: said so
      // above the page, which offers nothing on it.
      notice: unassignedMoneyUnreadable(ref.watch(unassignedMoneyProvider))
          ? InlineBanner(
              key: const ValueKey('customer-page-unreadable'),
              icon: Icons.info_outline,
              text: context.l10n.invoicingUnassignedUnreadable,
            )
          : null,
      rentals: RentalsOfCustomer(customerId: customerId),
      goods: switch (ref.watch(currentWorkspaceProvider).value) {
        final business? => GoodsWithCustomerSection(workspaceId: business.id, customerId: customerId),
        null => null,
      },
      receivables: now.receivables ?? const [],
      today: now.today,
      mode: now.mode,
      // #3840 — the figures are the server's snapshot; while the unassigned
      // money is not known either, nothing is offered on them.
      statement: now.money == null
          ? null
          : ref.watch(customerStatementProvider(customerId)).value,
      payments: payments,
      ledgerCurrency: ref.watch(invoicingBusinessProvider).currency,
      steps: steps.value,
      storyNotice: steps.hasError
          ? ReadFailureBanner(
              key: const ValueKey('customer-page-story-unread'),
              error: steps.error!,
              onRetry: () => ref.invalidate(customerStepsProvider(customerId)),
            )
          : null,
      dayOf: ref.watch(invoicingBusinessProvider).dayOf,
      onAssign: (payment) => showAssignPayment(
        context,
        paymentId: payment.id,
        customerId: customerId,
        customerName: name,
        currency: ref.read(invoicingBusinessProvider).currency,
      ),
      onOpenInvoice: onOpenInvoice,
      onAction: onAction,
      onClose: onClose,
      onStatement: () => CustomerStatementPrint(context, ref).show(
        workspaceId: ref.read(invoicingBusinessProvider).id,
        customerId: customerId,
      ),
      onStatementPeriod: () => CustomerStatementPeriodPrint(context, ref).show(
        workspaceId: ref.read(invoicingBusinessProvider).id,
        customerId: customerId,
      ),
    );
  }
}

/// The reminder queue on the current reads: drawn again whenever they
/// change; nothing is shared while who holds money is not known.
class LiveReminderQueue extends ConsumerWidget {
  const LiveReminderQueue({super.key, required this.onMatch, this.only});

  /// Opens Payments to match for a customer under "Check first".
  final ValueChanged<String> onMatch;

  /// #3614 — the invoices a person selected at the desk: the queue is only
  /// theirs, for as long as it is open, whatever the reads become.
  final Set<String>? only;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = _now(ref);
    final money = now.money;
    final ids = only;
    final queue = money == null
        ? null
        : reminderQueueOf(
            now.receivables!,
            now.today,
            now.mode,
            holdsUnassigned: money.holders,
          );
    return ReminderQueueScreen(
      // #3913 — unknown because ledger entries could not be read: said so.
      unknownNote: unassignedMoneyUnreadable(ref.watch(unassignedMoneyProvider))
          ? context.l10n.invoicingUnassignedUnreadable
          : null,
      queue: queue == null || ids == null
          ? queue
          : queue.only(
              ids,
              customers: {
                for (final r in now.receivables!)
                  if (ids.contains(r.invoiceId)) r.customerId,
              },
            ),
      today: now.today,
      onMatch: onMatch,
    );
  }
}
