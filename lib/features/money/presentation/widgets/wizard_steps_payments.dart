// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/kit/filled_sign_button.dart';
import '../../../events/domain/workspace_event.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/invoicing_wizard_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/pay_back_providers.dart';
import '../invoice_actions.dart';
import '../invoice_journey.dart';
import '../invoicing/pay_back_sheet.dart';
import 'invoice_journey_view.dart';
import 'register_payment_sheet.dart';
import 'settlement_sheet.dart';
import 'wizard_context.dart';
import 'wizard_steps_issue.dart';

/// #827 — step 5: the payments members declared that wait for a
/// decision, decided here; and the payments that reached the workspace
/// (bank, cash) registered for a member.
class WizardPaymentsStep extends ConsumerWidget {
  const WizardPaymentsStep(this.wiz, {super.key});

  final WizardContext wiz;

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref,
    WorkspaceEvent event, {
    required bool accept,
  }) async {
    final l10n = context.l10n;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'wizard payment decision failed',
      errorText: l10n.workspaceGenericError,
      action: () =>
          ref.read(eventRepositoryProvider).respond(event.id, accept: accept),
    );
    if (!ok) return;
    ref
      ..invalidate(eventsProvider)
      ..invalidate(invoiceMatchesProvider);
    ref
        .read(invoicingWizardControllerProvider.notifier)
        .bump((t) => t.copyWith(paymentsDecided: t.paymentsDecided + 1));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pending = wiz.pending;
    final me = ref.watch(myMemberProvider).value?.id;
    return ListView(
      children: [
        WizardHint(l10n.wizardPaymentsHint),
        FilledButton.tonalIcon(
          key: const ValueKey('wizard-register-payment'),
          icon: const Icon(Icons.add_card_outlined),
          label: Text(l10n.registerPaymentTitle),
          onPressed: () async {
            final done = await showRegisterPaymentSheet(context, ref);
            if (done) {
              ref.read(invoicingWizardControllerProvider.notifier).bump(
                  (t) => t.copyWith(
                      paymentsRegistered: t.paymentsRegistered + 1));
            }
          },
        ),
        const SizedBox(height: AppSpacing.md),
        if (!wiz.loading && pending.isEmpty)
          WizardNothing(
            l10n.wizardPaymentsNone,
            stepKey: 'payments',
          ),
        for (final event in pending)
          Card(
            key: ValueKey('wizard-payment-${event.id}'),
            child: ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(wiz.names[event.subjectMemberId] ?? ''),
              subtitle: Text([
                wiz.currency.formatMinor(
                    (event.payload['amount_cents'] as num?)?.toInt() ?? 0),
                if (event.payload['method'] is String)
                  event.payload['method'] as String,
                if (event.payload['paid_on'] is String)
                  event.payload['paid_on'] as String,
              ].join(' · ')),
              // The declaring member never validates their own line.
              trailing: event.actorMemberId == me
                  ? Text(l10n.wizardMatchPending)
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        key: ValueKey('wizard-payment-reject-${event.id}'),
                        icon: const Icon(Icons.close),
                        tooltip: l10n.wizardPaymentReject,
                        onPressed: () =>
                            _decide(context, ref, event, accept: false),
                      ),
                      FilledSignButton(
                        key: ValueKey('wizard-payment-accept-${event.id}'),
                        icon: Icons.check,
                        tooltip: l10n.wizardPaymentAccept,
                        onPressed: () =>
                            _decide(context, ref, event, accept: true),
                      ),
                    ]),
            ),
          ),
      ],
    );
  }
}

/// #827 — step 6: every open invoice against the member's credit; a
/// row with credit on the account opens the match dialog.
class WizardMatchStep extends ConsumerWidget {
  const WizardMatchStep(this.wiz, {super.key});

  final WizardContext wiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final open = wiz.open;
    if (!wiz.loading && open.isEmpty) {
      return WizardNothing(
        l10n.wizardMatchNone,
        stepKey: 'match',
      );
    }
    return ListView(
      children: [
        WizardHint(l10n.wizardMatchHint),
        for (final invoice in open)
          Consumer(builder: (context, ref, _) {
            final match = wiz.matches[invoice.id];
            final pending = match?.pending ?? false;
            final credit =
                ref.watch(memberAccountProvider(invoice.memberId)).value?.creditCents ??
                    0;
            final ready = !pending && credit > 0;
            return Card(
              key: ValueKey('wizard-match-row-${invoice.id}'),
              child: ListTile(
                leading: Icon(
                  ready ? Icons.link : Icons.hourglass_empty,
                  color: ready ? theme.colorScheme.primary : null,
                ),
                title: Text(invoice.memberName),
                subtitle: Text([
                  invoiceLine(wiz, invoice),
                  if (pending)
                    l10n.wizardMatchPending
                  else if (credit > 0)
                    l10n.wizardMatchCredit(wiz.currency.formatMinor(credit))
                  else
                    l10n.wizardMatchNoCredit,
                ].join(' · ')),
                trailing: ready
                    ? FilledButton.tonal(
                        key: ValueKey('wizard-match-${invoice.id}'),
                        onPressed: () async {
                          await matchInvoiceToPayment(context, ref, invoice);
                          ref
                              .read(invoicingWizardControllerProvider.notifier)
                              .bump((t) => t.copyWith(matched: t.matched + 1));
                        },
                        child: Text(l10n.leaseMatchSave),
                      )
                    : null,
              ),
            );
          }),
      ],
    );
  }
}

/// #827 — step 7: what stays open, closed by governance — regroup a
/// member's several invoices into one, write off a remainder, refund a
/// credit note.
class WizardCloseStep extends ConsumerWidget {
  const WizardCloseStep(this.wiz, {super.key});

  final WizardContext wiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // which payments wait; with the feed unread every write-off is offered, and the server refuses with the same words
    final events = ref.watch(eventsProvider).value ?? const <WorkspaceEvent>[];
    final payBacks = ref.watch(payBackReadProvider);
    final l10n = context.l10n;
    final plan = wiz.close;
    final controller = ref.read(invoicingWizardControllerProvider.notifier);
    if (!wiz.loading && plan.groups.isEmpty && plan.refunds.isEmpty) {
      return WizardNothing(
        l10n.wizardCloseNone,
        stepKey: 'close',
      );
    }
    return ListView(
      children: [
        WizardHint(l10n.wizardCloseHint),
        for (final group in plan.groups) ...[
          if (wiz.settlementEnabled && group.canSettle)
            Card(
              key: ValueKey('wizard-settle-row-${group.memberId}'),
              child: ListTile(
                leading: const Icon(Icons.merge_outlined),
                title: Text(group.memberName),
                subtitle: Text(group.open.map((i) => i.number).join(', ')),
                trailing: FilledButton.tonal(
                  key: ValueKey('wizard-settle-${group.memberId}'),
                  onPressed: () async {
                    await showSettlementSheet(context, ref);
                    controller.bump((t) => t.copyWith(settled: t.settled + 1));
                  },
                  child: Text(l10n.wizardSettle(group.open.length)),
                ),
              ),
            ),
          for (final invoice in group.partial)
            Card(
              key: ValueKey('wizard-writeoff-row-${invoice.id}'),
              child: ListTile(
                leading: const Icon(Icons.rule_outlined),
                title: Text(invoice.memberName),
                subtitle: Text(
                  invoicePartWaits(invoice.id, events)
                      ? l10n.refusalWriteoffPaymentWaits
                      : invoiceLine(wiz, invoice),
                ),
                trailing: FilledButton.tonal(
                  key: ValueKey('wizard-writeoff-${invoice.id}'),
                  onPressed: invoicePartWaits(invoice.id, events)
                      ? null
                      : () async {
                          await requestInvoiceWriteoffDialog(context, ref, invoice);
                          controller
                              .bump((t) => t.copyWith(writeoffs: t.writeoffs + 1));
                        },
                  child: Text(l10n.wizardWriteoff),
                ),
              ),
            ),
        ],
        for (final invoice in plan.refunds)
          Card(
            key: ValueKey('wizard-refund-row-${invoice.id}'),
            child: ListTile(
              leading: const Icon(Icons.undo_outlined),
              title: Text(invoice.memberName),
              subtitle: Text(
                [
                  invoiceLine(wiz, invoice),
                  ...switch (payBacks.waitOf(invoice.id)) {
                    PayBackWait.waiting => [l10n.payBackWaits],
                    PayBackWait.unread => [l10n.payBackUnread],
                    _ => const <String>[],
                  },
                ].join('\n'),
              ),
              trailing: payBacks.waitOf(invoice.id) != PayBackWait.none ? null : FilledButton.tonal(
                key: ValueKey('wizard-refund-${invoice.id}'),
                onPressed: () async {
                  if (await payBackCreditNote(context, ref, invoice)) {
                    controller.bump((t) => t.copyWith(refunds: t.refunds + 1));
                  }
                },
                child: Text(l10n.payBackAction),
              ),
            ),
          ),
      ],
    );
  }
}

/// #827 — step 8: the run's numbers, and what is still open with whose
/// move it is.
class WizardSummaryStep extends ConsumerWidget {
  const WizardSummaryStep(this.wiz, {super.key});

  final WizardContext wiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final t = wiz.state.tally;
    final tally = <(String, int)>[
      (l10n.wizardTallyIssued, t.issued),
      (l10n.wizardTallyShared, t.shared),
      (l10n.wizardTallyReminded, t.reminded),
      (l10n.wizardTallyDecided,
          t.paymentsDecided),
      (l10n.wizardTallyRegistered,
          t.paymentsRegistered),
      (l10n.wizardTallyMatched, t.matched),
      (l10n.wizardTallySettled, t.settled),
      (l10n.wizardTallyWriteoffs, t.writeoffs),
      (l10n.wizardTallyRefunds, t.refunds),
    ];
    final todos = <(Invoice, String, String)>[];
    for (final invoice in wiz.open) {
      final match = wiz.matches[invoice.id];
      final journey = readInvoiceJourney(ref, invoice,
          match: match, reminder: wiz.reminders[invoice.id]);
      if (journey == null || journey.move == InvoiceMove.none) continue;
      final who = switch (journey.move.who) {
        InvoiceMover.member => invoice.memberName,
        InvoiceMover.issuer => l10n.seatDayMine,
        InvoiceMover.validators => l10n.wizardWhoValidators,
        InvoiceMover.nobody => '',
      };
      todos.add((
        invoice,
        who,
        invoiceMoveText(context, journey,
            invoice: invoice, match: match, issuer: true),
      ));
    }
    return ListView(
      children: [
        Card(
          key: const ValueKey('wizard-tally'),
          child: Padding(
            padding: AppSpacing.lgAll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.wizardSummaryHint,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final (label, count) in tally)
                  if (count > 0)
                    Row(children: [
                      SizedBox(
                        width: 40,
                        child: Text(count.toString(),
                            style: theme.textTheme.titleMedium,
                            textAlign: TextAlign.right),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: Text(label)),
                    ]),
                if (t.total == 0)
                  Text(
                    l10n.wizardTallyNothing,
                    style: theme.textTheme.bodyMedium,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          l10n.wizardTodoHeading,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (todos.isEmpty)
          Text(
            l10n.wizardTodoNone,
            key: const ValueKey('wizard-todo-none'),
          ),
        for (final (invoice, who, text) in todos)
          ListTile(
            key: ValueKey('wizard-todo-${invoice.id}'),
            dense: true,
            leading: const Icon(Icons.flag_outlined),
            title: Text([invoice.number, invoice.memberName].join(' · ')),
            subtitle: Text(
              who.isEmpty ? text : context.l10n.titleDashDetail(who, text),
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          key: const ValueKey('wizard-finish'),
          icon: const Icon(Icons.done_all),
          label: Text(l10n.wizardFinish),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}
