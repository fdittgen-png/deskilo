// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/open_requests_provider.dart';
import '../../../../core/backend/sent_requests.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../application/issue_invoice.dart';
import '../../application/send_reminder.dart';
import '../../domain/invoice_line_text.dart';
import '../../domain/invoicing_wizard.dart';
import '../../providers/invoicing_wizard_providers.dart';
import '../../providers/money_providers.dart';
import '../invoice_actions.dart';
import '../period_label.dart';
import '../report_strings_l10n.dart';
import '../was_member_text.dart';
import 'command_unknown_dialog.dart';
import 'linked_delivery.dart';
import 'wizard_context.dart';

/// #827 — step 1: which run, which period, and what the workspace holds
/// before anything is done.
class WizardReviewStep extends ConsumerWidget {
  const WizardReviewStep(this.wiz, {super.key});

  final WizardContext wiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final toIssue = wiz.issueItems.where((i) => !i.done).length;
    final issued = wiz.issueItems.where((i) => i.done).length;
    final counts = <(Key, String, int)>[
      (const ValueKey('wizard-review-to-issue'),
          l10n.wizardReviewToIssue, toIssue),
      (const ValueKey('wizard-review-issued'),
          l10n.wizardReviewIssued, issued),
      (const ValueKey('wizard-review-open'),
          l10n.wizardReviewOpen, wiz.open.length),
      (const ValueKey('wizard-review-overdue'),
          l10n.wizardReviewOverdue, wiz.reminds.length),
      (const ValueKey('wizard-review-pending'),
          l10n.wizardReviewPending,
          wiz.pending.length),
    ];
    return ListView(
      children: [
        SegmentedButton<WizardRun>(
          key: const ValueKey('wizard-run'),
          segments: [
            ButtonSegment(
              value: WizardRun.startOfMonth,
              icon: const Icon(Icons.first_page),
              label: Text(wizardRunLabel(l10n, WizardRun.startOfMonth)),
            ),
            ButtonSegment(
              value: WizardRun.endOfMonth,
              icon: const Icon(Icons.last_page),
              label: Text(wizardRunLabel(l10n, WizardRun.endOfMonth)),
            ),
          ],
          selected: {wiz.state.run},
          onSelectionChanged: (s) => ref
              .read(invoicingWizardControllerProvider.notifier)
              .setRun(s.first),
        ),
        const SizedBox(height: AppSpacing.md),
        WizardHint(switch (wiz.state.run) {
          WizardRun.startOfMonth => l10n.wizardRunStartHint,
          WizardRun.endOfMonth => l10n.wizardRunEndHint,
        }),
        Text(
          l10n.wizardPeriodLabel(monthLabel(context, wiz.period)),
          key: const ValueKey('wizard-period'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        ?wiz.standIn,
        for (final (key, label, count) in counts)
          ListTile(
            key: key,
            dense: true,
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: count > 0
                  ? theme.colorScheme.primaryContainer
                  : theme.colorScheme.surfaceContainerHighest,
              child: Text(count.toString(), style: theme.textTheme.labelLarge),
            ),
            title: Text(label),
          ),
      ],
    );
  }
}

/// #827 — step 2: the invoices of the run, member by member, issued in
/// one batch through the ordinary RPC; a member already covered is shown
/// done, never issued twice.
class WizardIssueStep extends ConsumerStatefulWidget {
  const WizardIssueStep(this.wiz, {super.key});

  final WizardContext wiz;

  @override
  ConsumerState<WizardIssueStep> createState() => _WizardIssueStepState();
}

class _WizardIssueStepState extends ConsumerState<WizardIssueStep> {
  final Set<String> _skipped = {};
  bool _busy = false;

  /// #2585 C2 — one request id per member, kept until that member's invoice
  /// is known: "issue again" after a lost answer replays the receipt of the
  /// constituent that committed instead of failing on "already invoiced".
  final Map<String, String> _requestIds = {};

  /// Which of those requests had an answer that did not come.
  final _sent = SentRequests();

  /// Which linked customers get their invoice straight away.
  final _straight = LinkedDeliveryChoice();

  Future<void> _issueAll(List<WizardIssueItem> todo) async {
    final l10n = context.l10n;
    // #2585 C2 — the run's target is captured before the first await: a
    // workspace or account switched meanwhile neither redirects the next
    // member's issue nor the look for a lost answer, which keep to the
    // clients and the context confirmed here.
    final wiz = widget.wiz;
    final workspaceId = wiz.workspaceId;
    final period = wiz.period;
    final kind = wiz.kind;
    setState(() => _busy = true);
    final delivery = LinkedDeliveryRun(ref, context, _straight, workspaceId);
    final issued = <String, String>{};
    final issuance = InvoiceIssuance(
      ref.read(invoiceCommandsProvider),
      ref.read(invoiceQueriesProvider),
      ref.read(invoiceActionCommandsProvider),
    );
    var done = 0;
    for (final item in todo) {
      if (_skipped.contains(item.memberId)) continue;
      final requestId = _requestIds.putIfAbsent(item.memberId, newRequestId);
      final attempt = InvoiceIssueAttempt(
        workspaceId: workspaceId,
        memberId: item.memberId,
        period: period,
        kind: kind,
        requestId: requestId,
        direct: true,
      );
      var outcome = _sent.read(requestId, await issuance.issue(attempt));
      if (outcome is CommandUnreached<String> && !outcome.nothingDone && mounted) {
        var current = outcome;
        final resolved = await showCommandUnknownDialog<CommandOutcome<String>>(
          context,
          body: l10n.invoiceIssueUnknownBody,
          check: () async {
            final looked = await issuance.look(attempt, current);
            if (looked is CommandUnreached<String>) {
              current = looked;
              return null;
            }
            return looked;
          },
        );
        if (resolved != null) outcome = resolved;
      }
      if (outcome case CommandDone(:final value)) issued[item.memberId] = value;
      if (!mounted) {
        // the person left: what was issued so far still goes to its businesses
        unawaited(delivery.deliver(issued));
        return;
      }
      switch (outcome) {
        case CommandDone():
          done++;
          _requestIds.remove(item.memberId);
        case CommandRefused():
          // A definite refusal committed nothing: a later try is a new act.
          _requestIds.remove(item.memberId);
          AppSnack.error(context, l10n.wizardIssueFailed(item.memberName));
        case CommandHeld():
          _requestIds.remove(item.memberId);
          AppSnack.info(context, l10n.validationSentForApproval);
        case CommandUnreached(:final nothingDone):
          // Retained: the next "issue all" sends the SAME id, which replays
          // the constituent if it did commit.
          AppSnack.error(
            context,
            [l10n.wizardIssueFailed(item.memberName), if (nothingDone) l10n.failureServerTooSlow].join(' '),
          );
      }
    }
    ref
      ..invalidate(invoicesProvider)
      ..invalidate(invoicingOverviewProvider)
      ..invalidate(wizardPreviewsProvider(period));
    ref
        .read(invoicingWizardControllerProvider.notifier)
        .bump((t) => t.copyWith(issued: t.issued + done));
    if (mounted) setState(() => _busy = false);
    await delivery.deliver(issued);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final wiz = widget.wiz;
    final items = wiz.issueItems;
    final todo = items.where((i) => !i.done).toList();
    final selected = todo.where((i) => !_skipped.contains(i.memberId)).length;
    final enabled = wiz.issuingEnabled;
    if (!wiz.loading && items.isEmpty) {
      return WizardNothing(
        l10n.wizardIssueNothing,
        stepKey: 'issue',
      );
    }
    return ListView(
      children: [
        if (!enabled)
          InlineBanner(
            icon: Icons.info_outline,
            severity: InlineBannerSeverity.info,
            text: l10n.invoiceFeatureDisabled,
          ),
        WizardHint(l10n.wizardIssueHint),
        ?wiz.standIn,
        for (final item in items)
          Card(
            key: ValueKey('wizard-issue-row-${item.memberId}'),
            child: item.done
                ? ListTile(
                    leading: const Icon(Icons.check_circle_outline),
                    title: Text(nameWithWasMember(context, item.memberName, item.wasMember)),
                    subtitle: Text(
                      l10n.wizardIssuedChip(item.issued!.number),
                      key: ValueKey('wizard-issued-${item.memberId}'),
                    ),
                    trailing: Text(
                        wiz.currency.formatMinor(item.issued!.totalCents)),
                  )
                : Column(children: [CheckboxListTile(
                    key: ValueKey('wizard-issue-${item.memberId}'),
                    value: !_skipped.contains(item.memberId),
                    onChanged: _busy
                        ? null
                        : (on) => setState(() => on ?? false
                            ? _skipped.remove(item.memberId)
                            : _skipped.add(item.memberId)),
                    title: Text(nameWithWasMember(context, item.memberName, item.wasMember)),
                    // #5002 -- each line as an invoice words it, equal ones once with their count
                    subtitle: Text(_linesText(context, item.lines, wiz.period)),
                    secondary: Text(wiz.currency.formatMinor(item.totalCents),
                        style: theme.textTheme.titleSmall),
                  ),
                  if (!_skipped.contains(item.memberId))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                      child: LinkedDeliveryLine(
                        workspaceId: wiz.workspaceId, memberId: item.memberId, choice: _straight, enabled: !_busy),
                    ),
                  ]),
          ),
        const SizedBox(height: AppSpacing.md),
        if (todo.isNotEmpty)
          FilledButton.icon(
            key: const ValueKey('wizard-issue-all'),
            icon: const Icon(Icons.receipt_long_outlined),
            label: Text(l10n.wizardIssueAll(selected)),
            onPressed: !enabled || _busy || selected == 0 ? null : () => _issueAll(todo),
          ),
      ],
    );
  }
}

/// #827 — step 3: the run's invoices, each shared or downloaded as PDF.
class WizardSendStep extends ConsumerWidget {
  const WizardSendStep(this.wiz, {super.key});

  final WizardContext wiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final issued = wiz.issued;
    if (!wiz.loading && issued.isEmpty) {
      return WizardNothing(
        l10n.wizardSendNone,
        stepKey: 'send',
      );
    }
    final controller = ref.read(invoicingWizardControllerProvider.notifier);
    return ListView(
      children: [
        WizardHint(l10n.wizardSendHint),
        for (final invoice in issued)
          Card(
            key: ValueKey('wizard-send-${invoice.id}'),
            child: ListTile(
              title: Text(invoice.memberName),
              subtitle: Text(
                  '${invoice.number} · ${wiz.currency.formatMinor(invoice.totalCents)}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  key: ValueKey('wizard-share-${invoice.id}'),
                  icon: const Icon(Icons.share_outlined),
                  tooltip: l10n.wizardSendShare,
                  onPressed: () async {
                    await shareInvoicePdf(context, ref, invoice);
                    controller.bump((t) => t.copyWith(shared: t.shared + 1));
                  },
                ),
                IconButton(
                  key: ValueKey('wizard-download-${invoice.id}'),
                  icon: const Icon(Icons.download_outlined),
                  tooltip: l10n.wizardSendDownload,
                  onPressed: () async {
                    await downloadInvoicePdf(context, ref, invoice);
                    controller.bump((t) => t.copyWith(shared: t.shared + 1));
                  },
                ),
              ]),
            ),
          ),
      ],
    );
  }
}

/// #827 — step 4: everything the dunning rules say is due, reminded in
/// one batch (the reminder is recorded and pushed; the letter PDF stays
/// one tap away per row).
class WizardRemindStep extends ConsumerStatefulWidget {
  const WizardRemindStep(this.wiz, {super.key});

  final WizardContext wiz;

  @override
  ConsumerState<WizardRemindStep> createState() => _WizardRemindStepState();
}

class _WizardRemindStepState extends ConsumerState<WizardRemindStep> {
  bool _busy = false;

  Future<void> _remindAll(List<WizardRemindItem> due) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    var done = 0;
    for (final item in due) {
      final ok = await runGuarded(
        context,
        domain: 'money',
        message: 'wizard remind failed',
        errorText: l10n.workspaceGenericError,
        action: () => recordReminder(
          repository: ref.read(invoiceCommandsProvider),
          requests: ref.read(openRequestsProvider),
          invoiceId: item.invoice.id,
          already: ref.read(invoiceRemindersProvider).settled?[item.invoice.id]?.count ?? 0,
        ),
      );
      if (ok) done++;
      if (!mounted) return;
    }
    ref.invalidate(invoiceRemindersProvider);
    ref
        .read(invoicingWizardControllerProvider.notifier)
        .bump((t) => t.copyWith(reminded: t.reminded + done));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final wiz = widget.wiz;
    final due = wiz.reminds;
    if (!wiz.loading && due.isEmpty) {
      return WizardNothing(
        l10n.wizardRemindNone,
        stepKey: 'remind',
      );
    }
    return ListView(
      children: [
        WizardHint(l10n.wizardRemindHint),
        for (final item in due)
          Card(
            key: ValueKey('wizard-remind-row-${item.invoice.id}'),
            child: ListTile(
              title: Text(item.invoice.memberName),
              subtitle: Text(
                  '${item.invoice.number} · ${wiz.currency.formatMinor(item.invoice.totalCents)} · '
                  '${l10n.wizardRemindLevel(item.level)}'),
              trailing: IconButton(
                key: ValueKey('wizard-remind-${item.invoice.id}'),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                tooltip: l10n.wizardRemindOne,
                onPressed: _busy
                    ? null
                    : () async {
                        await remindInvoice(context, ref, item.invoice);
                        ref
                            .read(invoicingWizardControllerProvider.notifier)
                            .bump((t) => t.copyWith(reminded: t.reminded + 1));
                      },
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          key: const ValueKey('wizard-remind-all'),
          icon: const Icon(Icons.notifications_active_outlined),
          label: Text(l10n.wizardRemindAll(due.length)),
          onPressed: _busy || due.isEmpty ? null : () => _remindAll(due),
        ),
      ],
    );
  }
}

/// The invoice's own line for lists: number, member, amount.
String invoiceLine(WizardContext wiz, Invoice invoice) =>
    '${invoice.number} · ${wiz.currency.formatMinor(invoice.totalCents)}';

/// The lines of a member's invoice as the invoice words them; equal ones once, with how many (×2).
String _linesText(BuildContext context, List<InvoiceLine> lines, String period) {
  final words = reportStringsFor(context);
  final counts = <String, int>{};
  for (final l in lines) {
    final text = invoiceLineText(words, l, period: period);
    counts[text] = (counts[text] ?? 0) + 1;
  }
  return [
    for (final MapEntry(key: text, value: n) in counts.entries)
      if (n == 1) text else '$text ×$n',
  ].join(' · ');
}
