// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-f -- "Payments to match": a list of PAYMENTS (each one a received
// payment no invoice has taken), and under each the invoices of the same
// customer it could settle, the one of the same amount first. One tap matches
// when the amount is the open amount; any other amount opens the match dialog
// that has always asked how to settle the difference. "None of these" leaves
// the payment as it is. Matching uses the existing `matchInvoice` call; the
// server stays the authority (a validation quorum may keep it waiting).
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice, MatchResolution;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/credit_move_commands.dart';
import '../../application/payment_candidates.dart';
import '../../application/unassigned_money.dart';
import '../../providers/bank_statement_providers.dart'
    show WorkspaceFeature, currentWorkspaceProvider, enabledFeaturesSyncProvider, mayManageBillingProvider;
import '../../providers/money_providers.dart';
import '../invoice_followup_actions.dart' show matchInvoiceToPayment;
import 'assign_payment_sheet.dart';
import 'invoicing_reads.dart';
import 'late_deposits_card.dart';
import 'withdrawal_notices_card.dart';

class PaymentsToMatchScreen extends ConsumerStatefulWidget {
  const PaymentsToMatchScreen({
    super.key,
    required this.currency,
    this.customerId,
  });

  /// The business's currency: the ledger's, so the payment's, and the only
  /// one of the invoices a payment is offered to settle.
  final String currency;

  /// Only this customer's payments; null: every customer's.
  final String? customerId;

  @override
  ConsumerState<PaymentsToMatchScreen> createState() =>
      _PaymentsToMatchScreenState();
}

class _PaymentsToMatchScreenState extends ConsumerState<PaymentsToMatchScreen> {
  /// A match is running: every candidate waits, so a double tap or a second
  /// card never matches twice.
  final ValueNotifier<bool> _working = ValueNotifier(false);

  /// #3614 — the payment open in the right pane at the desk.
  String? _selected;

  @override
  void dispose() {
    _working.dispose();
    super.dispose();
  }

  Future<void> _match(PaymentToMatch row, MatchCandidate c) async {
    if (_working.value) return;
    _working.value = true;
    try {
      await _matchOnce(row, c);
    } finally {
      if (mounted) _working.value = false;
    }
  }

  Future<void> _matchOnce(PaymentToMatch row, MatchCandidate c) async {
    final l10n = context.l10n;
    if (c.fit == MatchFit.needsDecision) {
      // The dialog that asks how to settle a difference, opened on the
      // payment of the card that was tapped. #3285: the invoices are read
      // under the same guard as the match, ONCE (no provider retries): a
      // failed read is said at once with Try again, which keeps this payment
      // and this invoice.
      final Invoice? invoice;
      try {
        invoice = (await ref
                .read(invoiceQueriesProvider)
                .fetchInvoices(ref.read(invoicingBusinessProvider).id))
            .where((i) => i.id == c.invoice.invoiceId)
            .firstOrNull;
      } on Object catch (e, st) {
        TraceLogger.instance.error(
          'money',
          'invoices read failed before a match',
          error: e,
          stackTrace: st,
        );
        if (!mounted) return;
        AppSnack.error(
          context,
          l10n.assignPaymentReadFailedInvoices,
          action: SnackBarAction(
            key: const ValueKey('payment-match-read-retry'),
            label: l10n.commonRetry,
            onPressed: () => unawaited(_match(row, c)),
          ),
        );
        return;
      }
      if (!mounted) return;
      if (invoice == null) {
        ref
          ..invalidate(invoiceMatchesProvider)
          ..invalidate(invoicesProvider);
        AppSnack.error(context, l10n.paymentMatchInvoiceGone);
        return;
      }
      await matchInvoiceToPayment(
        context,
        ref,
        invoice,
        paymentId: row.payment.id,
      );
      return;
    }
    try {
      await ref
          .read(invoiceCommandsProvider)
          .matchInvoice(
            invoiceId: c.invoice.invoiceId,
            paymentLedgerId: row.payment.id,
            resolution: MatchResolution.exact,
          );
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'payment match refused',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      AppSnack.error(
        context,
        CreditMoveCommands.refusedAsMoved(e)
            ? l10n.invoiceMatchCreditMoved
            : l10n.paymentMatchRefused,
      );
      return;
    }
    // The invoices and the money are read again: the next payment is offered
    // only what is still open.
    ref
      ..invalidate(invoiceMatchesProvider)
      ..invalidate(invoicesProvider);
    if (!mounted) return;
    AppSnack.success(context, l10n.invoiceMatched);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The current invoices and the one answer of who holds what: after a
    // match both are read again, never a list frozen before it.
    final money = ref.watch(unassignedMoneyProvider);
    final known = unassignedMoneyKnown(money);
    final receivables = ref.watch(invoicingReceivablesProvider);
    return Scaffold(
      appBar: pageBar(context, title: l10n.paymentMatchTitle),
      body: _withLateDeposits(money.hasError && !money.isLoading
          ? Padding(
              padding: AppSpacing.mdAll,
              child: ReadFailureBanner(
                key: const ValueKey('payment-match-failed'),
                error: money.error!,
                // #3913 — unknown because ledger entries could not be read.
                refusal: unassignedMoneyUnreadable(money)
                    ? l10n.invoicingUnassignedUnreadable
                    : null,
                retryKey: const ValueKey('payment-match-retry'),
                onRetry: () => ref.invalidate(unassignedMoneyProvider),
              ),
            )
          : known == null || receivables == null
          ? const LoadingView()
          : _list(
              context,
              known.toMatch(receivables, customerId: widget.customerId),
            )),
    );
  }

  /// Above the payments, for whoever reads the finances: the open withdrawal notices, whatever is switched on, and
  /// (#3637) the deposits money arrived for after their hold lapsed, while appointments are on. At most half the height,
  /// so the payments stay in view.
  Widget _withLateDeposits(Widget body) {
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId == null) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 2),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WithdrawalNoticesCard(workspaceId: workspaceId),
                if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionAppointments))
                  LateDepositsCard(workspaceId: workspaceId, canSettle: ref.watch(mayManageBillingProvider)),
              ],
            ),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }


  Widget _list(BuildContext context, List<PaymentToMatch> rows) {
    final l10n = context.l10n;
    if (rows.isEmpty) {
      return Padding(
        padding: AppSpacing.mdAll,
        // A node of its own, said as soon as the last payment is matched:
        // without it the words merge into the page and are only drawn.
        child: Semantics(
          container: true,
          liveRegion: true,
          child: QuietLine(
            l10n.paymentMatchEmpty,
            key: const ValueKey('payment-match-empty'),
          ),
        ),
      );
    }
    Widget card(PaymentToMatch row) => ValueListenableBuilder(
      valueListenable: _working,
      builder: (context, working, _) => _PaymentCard(
        row: row,
        currency: widget.currency,
        onMatch: working ? null : (c) => _match(row, c),
        onAssign: working
            ? null
            : () => showAssignPayment(
                context,
                paymentId: row.payment.id,
                customerId: row.customerId,
                customerName: row.customerName,
                currency: widget.currency,
              ),
      ),
    );
    if (WindowClass.of(context).index >= WindowClass.expanded.index) {
      return _panes(context, rows, card);
    }
    return ListView(
      padding: AppSpacing.mdAll,
      children: [
        QuietLine(l10n.paymentMatchIntro, icon: Icons.info_outline),
        for (final row in rows) ...[
          const SizedBox(height: AppSpacing.md),
          card(row),
        ],
      ],
    );
  }

  /// #3614 — at the desk, two panes: the payments received on the left, and
  /// the open invoices of the chosen one's customer and currency on the
  /// right, where it is matched.
  Widget _panes(
    BuildContext context,
    List<PaymentToMatch> rows,
    Widget Function(PaymentToMatch row) card,
  ) {
    final format = ref.watch(appFormatProvider);
    final money = format.moneyIn(widget.currency);
    final open =
        rows.where((r) => r.payment.id == _selected).firstOrNull ?? rows.first;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 2,
          child: ListView(
            key: const ValueKey('payment-match-payments'),
            padding: AppSpacing.mdAll,
            children: [
              QuietLine(context.l10n.paymentMatchIntro, icon: Icons.info_outline),
              for (final row in rows)
                ListTile(
                  key: ValueKey('payment-match-pick-${row.payment.id}'),
                  selected: row.payment.id == open.payment.id,
                  title: Text(row.customerName, overflow: TextOverflow.ellipsis),
                  subtitle: Text(format.date(row.payment.entry.on)),
                  trailing: Text(money.formatMinor(row.payment.leftCents)),
                  onTap: () => setState(() => _selected = row.payment.id),
                ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 3,
          child: ListView(
            key: const ValueKey('payment-match-invoices'),
            padding: AppSpacing.mdAll,
            children: [card(open)],
          ),
        ),
      ],
    );
  }
}

class _PaymentCard extends ConsumerWidget {
  const _PaymentCard({
    required this.row,
    required this.currency,
    required this.onMatch,
    required this.onAssign,
  });

  final PaymentToMatch row;

  /// The business's currency, the payment's and its candidates'.
  final String currency;

  /// Null while a match runs: every candidate waits.
  final void Function(MatchCandidate candidate)? onMatch;

  /// Opens "Assign to invoices" for this payment (#3671); null while a match
  /// runs.
  final VoidCallback? onAssign;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = ref.watch(appFormatProvider);
    final money = format.moneyIn(currency);
    final payment = row.payment;
    return KitCard(
      key: ValueKey('payment-match-${payment.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(row.customerName, style: theme.textTheme.titleSmall),
          Text(
            l10n.paymentMatchHeader(
              money.formatMinor(payment.leftCents),
              format.date(payment.entry.on),
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (payment.isPartlyUsed)
            Text(
              l10n.assignPaymentUsedHead(
                money.formatMinor(payment.receivedCents),
                money.formatMinor(payment.assignedCents),
                money.formatMinor(payment.leftCents),
              ),
              key: ValueKey('payment-match-used-${payment.id}'),
              style: theme.textTheme.bodySmall,
            ),
          const SizedBox(height: AppSpacing.sm),
          for (final c in row.candidates)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: _CandidateButton(
                exact: c.fit == MatchFit.exact,
                key: ValueKey(
                  'payment-match-${payment.id}-${c.invoice.invoiceId}',
                ),
                onPressed: switch (onMatch) {
                  final match? => () => match(c),
                  null => null,
                },
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.paymentMatchCandidate(
                          c.invoice.number,
                          money.formatMinor(c.invoice.openMinor),
                        ),
                      ),
                    ),
                    if (c.fit == MatchFit.exact)
                      StatusChip(
                        label: l10n.paymentMatchSame,
                        tone: StatusTone.ok,
                      ),
                  ],
                ),
              ),
            ),
          if (row.candidates.any((c) => c.fit == MatchFit.needsDecision))
            Text(
              l10n.paymentMatchDecide,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: ValueKey('payment-match-assign-${payment.id}'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onAssign,
              child: Text(l10n.assignPaymentAction),
            ),
          ),
        ],
      ),
    );
  }
}

/// The invoice a payment could settle: the one of the same amount stands out
/// (tonal), the others are outlined.
class _CandidateButton extends StatelessWidget {
  const _CandidateButton({
    super.key,
    required this.exact,
    required this.onPressed,
    required this.child,
  });

  final bool exact;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const size = Size.fromHeight(48);
    return exact
        ? FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: size),
            // recorder-key-exempt: keyed by its caller (the widget's own key).
            onPressed: onPressed,
            child: child,
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: size),
            // recorder-key-exempt: keyed by its caller (the widget's own key).
            onPressed: onPressed,
            child: child,
          );
  }
}
