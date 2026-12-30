// SPDX-License-Identifier: AGPL-3.0-or-later
// The deposit invoices of an order on its page: each with its amount, its VAT and whether it is paid, the payments whose
// invoice is still missing with why and the way to make it, and the credit note once the order is cancelled.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/money_providers.dart';
import '../invoicing/invoicing_reads.dart' show invoicingReceivablesProvider;
import '../quotes/quote_deposit_card.dart' show depositPaymentWords;
import '../quotes/quote_deposit_hold.dart' show QuoteDepositHold, depositCreditOffered;
import '../quotes/quote_text.dart' show quoteDate;
import '../standalone/standalone_missing_text.dart';
import '../widgets/collective_invoice_line.dart';
import 'order_payment_deposit.dart';
import 'order_text.dart';

/// What a write that touches an order's deposits changes for the pages that show them.
const orderDepositTables = ['customer_orders', 'customer_quote_deposits', 'customer_quotes', 'invoices'];

/// Whether a payment on the invoice that takes the money of [deposit] waits for its confirmation, read as the page of that
/// invoice reads it; false while that is not read.
bool depositPaymentWaits(WidgetRef ref, OrderDeposit deposit) =>
    deposit.unpaid &&
    (ref.watch(invoicingReceivablesProvider)?.any((r) => r.invoiceId == (deposit.collective?.invoiceId ?? deposit.invoiceId) && r.paymentWaits) ?? false);

/// The deposits of [order]; nothing while it has none, or its server does not name them.
class OrderDepositsCard extends ConsumerStatefulWidget {
  const OrderDepositsCard({super.key, required this.order, required this.workspaceId, required this.customer, required this.canIssue});

  final CustomerOrder order;
  final String workspaceId;

  /// The customer's name, empty while the customers are not read.
  final String customer;
  final bool canIssue;

  @override
  ConsumerState<OrderDepositsCard> createState() => _OrderDepositsCardState();
}

class _OrderDepositsCardState extends ConsumerState<OrderDepositsCard> {
  /// The payment whose invoice is being made; null while none is.
  String? _making;

  /// Why the last one was not made.
  String? _refused;

  /// Makes the invoice [gap] still misses. The server makes it once, so an answer that was lost is asked for again.
  Future<void> _make(OrderDepositMissing gap) async {
    setState(() {
      _making = gap.paymentId;
      _refused = null;
    });
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final outcome = await ref
        .read(customerOrderCommandProvider)
        .makeDeposit(widget.workspaceId, widget.order.id, paymentId: gap.paymentId);
    if (!mounted) return;
    setState(() {
      _making = null;
      _refused = switch (outcome) {
        CommandDone(value: PaymentDeposit(state: PaymentDepositState.missing, :final missing)) =>
          l10n.orderDepositCannotBeMade(standaloneMissingList(l10n, missing)),
        CommandDone() => null,
        CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) => orderRefusalText(l10n, refusal, format: format),
        CommandUnreached() => l10n.orderUnreached,
        _ => causeUnknown(l10n, l10n.orderDepositNotMade),
      };
    });
    unawaited(savedTo(ref, orderDepositTables));
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final deposits = order.payment.deposits;
    if (deposits == null || (deposits.standing.isEmpty && deposits.missing.isEmpty)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final cancelled = order.status == OrderStatus.cancelled;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('order-deposits'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            KitLabel(l10n.orderDepositsTitle),
            if (cancelled && deposits.standing.isNotEmpty)
              Text(l10n.orderDepositsStand, key: const ValueKey('order-deposits-stand')),
            for (final deposit in deposits.standing) _standing(context, format, deposit, credits: cancelled && widget.canIssue),
            // a payment without its invoice is no part of the invoice above it
            for (final gap in deposits.missing)
              Padding(padding: const EdgeInsets.only(top: AppSpacing.md), child: _gap(context, format, gap)),
            if (_refused case final words?)
              Text(
                words,
                key: const ValueKey('order-deposit-refused'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }

  /// How the payment of [deposit] stands, in words; null for a state this app does not know.
  String? _paymentOf(BuildContext context, AppFormat format, OrderDeposit deposit) {
    final l10n = context.l10n;
    final told = widget.order.deposit;
    // the deposit of a quote says more of its payment than the list does
    if (told != null && told.invoiceId == deposit.invoiceId) return depositPaymentWords(context, told);
    if (depositPaymentWaits(ref, deposit)) return l10n.quoteDepositAwaiting;
    // a part payment of the collective invoice is not divided: no amount says what is left of this deposit
    if (deposit.collective case final collective? when !collective.divided) {
      return deposit.unpaid ? l10n.orderPaymentPartly : l10n.orderPaymentPartlyGivenUp;
    }
    if (deposit.unpaid) return l10n.orderDepositOpen(format.money(deposit.dueMinor));
    return deposit.givenUpMinor > 0 ? l10n.quoteDepositGivenUp(format.money(deposit.givenUpMinor)) : l10n.quoteDepositPaid;
  }

  /// One deposit invoice: its number, which opens it, the figures, and the credit note where [credits].
  Widget _standing(BuildContext context, AppFormat format, OrderDeposit deposit, {required bool credits}) {
    final l10n = context.l10n;
    final paid = _paymentOf(context, format, deposit);
    final invoices = credits ? ref.watch(shownInvoicesProvider).settled : null;
    final invoice = invoices?.where((i) => i.id == deposit.invoiceId).firstOrNull;
    return Column(
      key: ValueKey('order-deposit-${deposit.invoiceId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          key: ValueKey('order-deposit-open-${deposit.invoiceId}'),
          onPressed: () => context.go(Routes.invoice(deposit.invoiceId)),
          child: Text(deposit.number.isEmpty ? l10n.quoteConvertOpenInvoice : l10n.invoicePageTitle(deposit.number)),
        ),
        Text(
          deposit.vatMinor == 0
              ? format.money(deposit.amountMinor)
              : l10n.orderDepositLine(format.money(deposit.amountMinor), format.money(deposit.vatMinor)),
        ),
        Text([if (deposit.askedOn case final day?) quoteDate(context, day), ?paid].join(' · ')),
        if (deposit.collective case final collective?)
          CollectiveInvoiceLine(
            collective: collective,
            said: (number) => number == null ? l10n.depositInCollectiveUnnamed : l10n.depositInCollective(number),
            keys: 'order-deposit-${deposit.invoiceId}',
            onOpen: (page) => context.go(page),
          ),
        if (invoice != null && invoices != null && depositCreditOffered(ref))
          OutlinedButton(
            key: ValueKey('order-deposit-credit-${deposit.invoiceId}'),
            onPressed: () async {
              final saved = SavedTables(ref, orderDepositTables);
              await QuoteDepositHold.credit(context, ref, invoice, invoices);
              await saved.readAgain();
            },
            child: Text(l10n.depositHoldCancel),
          ),
      ],
    );
  }

  /// One payment without its invoice: why, the way to complete it, and the button that makes the invoice.
  Widget _gap(BuildContext context, AppFormat format, OrderDepositMissing gap) {
    final l10n = context.l10n;
    return Column(
      key: ValueKey('order-deposit-missing-${gap.paymentId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Text(l10n.orderDepositMissingFor(format.money(gap.amountMinor), standaloneMissingList(l10n, gap.missing))),
        if (widget.canIssue) ...[
          OrderDepositWays(
            missing: gap.missing,
            customer: (workspaceId: widget.workspaceId, id: widget.order.subjectId, name: widget.customer),
          ),
          if (widget.order.payment.deposits?.applies ?? false)
            OutlinedButton(
              key: ValueKey('order-deposit-make-${gap.paymentId}'),
              onPressed: _making == null ? () => unawaited(_make(gap)) : null,
              child: Text(l10n.orderDepositMake),
            ),
        ],
      ],
    );
  }
}
