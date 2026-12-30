// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money received before an order is invoiced: what the customer's account holds of it, what still awaits its
// confirmation, the button that records more, and,
// once the order has its invoice, the proposal to assign each advance to it. The server decides what may be recorded and
// says what is left; nothing is applied by itself.
import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/backend/sent_requests.dart';
import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart' show causeUnknown;
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_order.dart';
import '../../domain/payment_claims.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/money_providers.dart';
import '../claim_refusal_text.dart';
import '../invoicing/assign_payment_sheet.dart';
import '../invoicing/invoice_payment_sheet.dart';
import '../invoicing/invoicing_reads.dart' show invoicingReceivablesProvider, paymentFormWaysProvider;
import '../quotes/quote_deposit_sheet.dart';
import '../widgets/register_payment_sheet.dart';
import 'order_deposits_card.dart' show depositPaymentWaits, orderDepositTables;
import 'order_payment_deposit.dart';
import 'order_text.dart';

/// The advances of [order] on its page, for who [canIssue]; nothing when there is none and none can be recorded.
class OrderAdvanceCard extends ConsumerWidget {
  const OrderAdvanceCard({
    super.key,
    required this.order,
    required this.workspaceId,
    required this.customer,
    required this.canIssue,
  });

  final CustomerOrder order;
  final String workspaceId;

  /// The customer's name, empty while the customers are not read.
  final String customer;
  final bool canIssue;

  /// The order and the list are read again: their payment changed.
  void _readAgain(WidgetRef ref) => unawaited(savedTo(ref, orderDepositTables));

  /// Opens the deposit with an invoice of its own.
  void _askDeposit(BuildContext context) {
    if (!context.mounted) return;
    unawaited(showAskDepositOfOrder(context, workspaceId: workspaceId, order: order));
  }

  /// Records the payment on the deposit invoice that waits for its money: a second document for it never comes about.
  Future<void> _recordOnDeposit(BuildContext context, WidgetRef ref, OrderDeposit deposit) async {
    if (deposit.collective?.invoiceId case final id?) return context.go(Routes.invoice(id));
    final invoice = ref.read(shownInvoicesProvider).settled?.where((i) => i.id == deposit.invoiceId).firstOrNull;
    // not read whether a payment waits already: the invoice's own page says so, and records the payment as well
    if (invoice == null || ref.read(invoicingReceivablesProvider) == null) return context.go(Routes.invoice(deposit.invoiceId));
    final saved = SavedTables(ref, orderDepositTables);
    await InvoicePaymentForm.open(context, ref, invoice);
    await saved.readAgain();
  }

  /// Records what came in. Where a deposit with an invoice of its own [mayAsk] be asked, the form's hint leads to it.
  Future<void> _record(BuildContext context, WidgetRef ref, {required bool mayAsk}) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final commands = ref.read(customerOrderCommandProvider);
    final payment = order.payment;
    // what awaits its confirmation and what became a deposit invoice count for the order's total too
    final left = (order.current?.totals?.totalCents ?? 0) - payment.prepaidMinor;
    final makesDeposit = payment.deposits?.applies ?? false;
    // a server that knows no deposits of orders is asked nothing
    final answer = payment.deposits == null
        ? null
        : OrderPaymentDepositAnswer(
            customer: (workspaceId: workspaceId, id: order.subjectId, name: customer),
            ask: (amountMinor, paidOn) =>
                commands.paymentDeposit(workspaceId, order.id, amountMinor: amountMinor, paidOn: paidOn),
          );
    // the form's own record: the shared one forgets a request whose refusal the form words itself
    final sent = SentRequests();
    // a payment was sent and nobody knows whether it was recorded: the order is read again when the form closes
    var unsure = false;
    final done = await showRegisterPaymentSheet(
      context,
      ref,
      target: RegisterPaymentFor(
        customerId: order.subjectId,
        customerName: customer,
        method: order.shown?.header.paymentMethod,
        amountMinor: left > 0 ? left : null,
        advice: switch (payment.deposits?.noneReason) {
          _ when makesDeposit => l10n.orderDepositPaymentHint,
          NoDepositReason.country => l10n.orderAdvanceVatHint,
          _ => l10n.orderAdvanceHint,
        },
        answer: answer,
        instead: mayAsk ? (label: l10n.quoteDepositAsk, open: () => _askDeposit(context)) : null,
        record: (entry, requestId) async {
          final outcome = sent.read(
            requestId,
            await commands.recordPayment(
              workspaceId,
              order.id,
              input: OrderPaymentInput(
                amountMinor: entry.amountMinor,
                method: entry.method,
                paidOn: entry.paidOn,
                note: entry.note,
                depositVatMinor: answer?.shownVatMinor,
              ),
              requestId: requestId,
            ),
          );
          if (outcome case CommandRefused(refusal: Refusal(cause: OrderRefusal(kind: OrderRefusalKind.depositVatChanged)))) {
            answer?.askAgain(vatChanged: true);
          }
          unsure = unsure || _mayBeRecorded(outcome);
          return outcome;
        },
        refusalText: (outcome) => switch (outcome) {
          CommandDone() => null,
          CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) =>
            orderRefusalText(l10n, refusal, format: format),
          CommandRefused(refusal: Refusal(code: DkCode.dkc15)) => l10n.orderPaymentAlreadySent,
          CommandRefused(refusal: Refusal(code: DkCode.dkb08)) => l10n.refusalBooksClosedPeriodDated,
          CommandRefused(:final refusal) => switch (ClaimRefusal.of(refusal.code)) {
            final reason? => claimRefusalText(l10n, reason),
            null => causeUnknown(l10n, l10n.orderPaymentNotRecorded),
          },
          CommandUnreached(nothingDone: false) => l10n.orderPaymentUnreached,
          _ => causeUnknown(l10n, l10n.orderPaymentNotRecorded),
        },
        leave: (label: l10n.orderPaymentBack, offered: _mayBeRecorded),
      ),
    );
    if ((done || unsure) && context.mounted) _readAgain(ref);
  }

  /// Whether a payment of this form may be recorded although [outcome] does not say so: its answer was lost, now or before
  /// something was changed in the form.
  static bool _mayBeRecorded(CommandOutcome<Object?> outcome) => switch (outcome) {
    CommandRefused(:final refusal) => refusal.code == DkCode.dkc15,
    CommandUnreached(:final nothingDone) => !nothingDone,
    CommandDone() || CommandHeld() => false,
  };

  Future<void> _assign(BuildContext context, WidgetRef ref, OrderAdvance advance) async {
    await showAssignPayment(
      context,
      paymentId: advance.paymentId,
      customerId: order.subjectId,
      customerName: customer,
      currency: appFormatOf(context).currencyCode,
    );
    if (context.mounted) _readAgain(ref);
  }

  /// What came in, what waits for its confirmation, and the [unpaid] deposit the next payment belongs to; it [waits] when
  /// that payment is recorded already.
  List<Widget> _said(AppLocalizations l10n, AppFormat format, {required OrderDeposit? unpaid, required bool waits}) {
    final payment = order.payment;
    final pending = payment.advancePendingMinor > 0;
    return [
      if (payment.advanceMinor > 0)
        Text(l10n.orderAdvanceReceived(format.money(payment.advanceMinor)), key: const ValueKey('order-advance')),
      if (pending)
        Text(l10n.orderAdvancePending(format.money(payment.advancePendingMinor)), key: const ValueKey('order-advance-pending')),
      if (pending && (payment.deposits?.applies ?? false))
        Text(l10n.orderDepositWhenConfirmed, key: const ValueKey('order-deposit-when-confirmed')),
      if (unpaid != null && waits)
        Text(l10n.orderDepositPaymentWaits(unpaid.number), key: const ValueKey('order-deposit-waits')),
      if (unpaid != null && !waits)
        Text(
          l10n.orderDepositUnpaidNamed(unpaid.number, format.money(unpaid.dueMinor)),
          key: const ValueKey('order-deposit-unpaid'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final payment = order.payment;
    // a payment is in the business's currency and is never converted
    final inOurCurrency = (order.shown?.currency ?? format.currencyCode) == format.currencyCode;
    final records =
        canIssue && inOurCurrency && order.status == OrderStatus.confirmed && order.invoice == null && order.movesGoods;
    // an invoice in a collective one takes no payment of its own
    final assigns = canIssue && order.invoice != null && payment.collective == null && payment.openMinor > 0;
    final proposed = assigns ? payment.advances : const <OrderAdvance>[];
    final mayAsk = records && orderOffersDeposit(ref, order);
    final unpaid = records ? payment.deposits?.unpaid : null;
    final waits = unpaid != null && depositPaymentWaits(ref, unpaid);
    // read here, so that the form of the invoice's payment can propose what is due when it opens
    if (unpaid != null) {
      ref
        ..watch(shownInvoicesProvider)
        ..watch(invoiceMatchesProvider)
        ..watch(paymentFormWaysProvider);
    }
    if (!records && payment.advanceMinor <= 0 && payment.advancePendingMinor <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('order-advance-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            ..._said(l10n, format, unpaid: unpaid, waits: waits),
            for (final advance in proposed)
              FilledButton(
                key: ValueKey('order-assign-advance-${advance.paymentId}'),
                onPressed: () => unawaited(_assign(context, ref, advance)),
                child: Text(l10n.orderAssignAdvance(format.money(min(advance.leftMinor, payment.openMinor)))),
              ),
            // while a payment of the deposit waits, the same money is not asked for again
            if (records && !waits)
              OutlinedButton(
                key: const ValueKey('order-record-payment'),
                onPressed: () => unawaited(
                  unpaid == null ? _record(context, ref, mayAsk: mayAsk) : _recordOnDeposit(context, ref, unpaid),
                ),
                child: Text(l10n.moneyRecordPayment),
              ),
          ],
        ),
      ),
    );
  }
}
