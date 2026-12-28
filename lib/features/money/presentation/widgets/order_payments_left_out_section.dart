// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments on orders that have no document, beside the check of a period and on the page of a VAT return: each with why,
// the way to its order, and the deposit invoice where it can be made now.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart' show causeUnknown;
import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/money_workspace_seam.dart' show WorkspacePermission, myPermissionsProvider;
import '../../providers/order_payments_left_out_providers.dart';
import '../orders/order_deposits_card.dart' show orderDepositTables;
import '../orders/order_text.dart';
import '../standalone/standalone_missing_text.dart';

/// The function the pages of the orders belong to, by its name on the server.
const String _salesOrders = 'salesOrders';

/// What [rows] come to in one sentence, for the question before a return is filed; null without a row. They are all in the
/// currency of the business.
String? orderPaymentsLeftOutSentence(BuildContext context, List<OrderPaymentLeftOut> rows) => rows.isEmpty
    ? null
    : context.l10n.orderPaymentsLeftOutCount(
        rows.length,
        appFormatOf(context).moneyIn(rows.first.currency).formatMinor(rows.fold(0, (sum, r) => sum + r.amountMinor)),
      );

/// The payments of [period] without a document. Nothing while there are none; a failed read says so.
class OrderPaymentsLeftOutSection extends ConsumerStatefulWidget {
  const OrderPaymentsLeftOutSection({required this.period, this.onMade, super.key});

  final OrderPaymentsPeriod period;

  /// Called when a deposit invoice was made here: what the page around this list worked out is out of date.
  final VoidCallback? onMade;

  @override
  ConsumerState<OrderPaymentsLeftOutSection> createState() => _OrderPaymentsLeftOutSectionState();
}

class _OrderPaymentsLeftOutSectionState extends ConsumerState<OrderPaymentsLeftOutSection> {
  /// The payment whose invoice is being made; null while none is.
  String? _making;

  /// The payment whose invoice was refused last, and why.
  ({String paymentId, String words})? _refused;

  /// Makes the deposit invoice of [row] with the command of the order's page. The server makes it once, so an answer that was
  /// lost is asked for again. What it misses stands in the list, which is read again.
  Future<void> _make(OrderPaymentLeftOut row) async {
    setState(() {
      _making = row.paymentId;
      _refused = null;
    });
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final saved = SavedTables(ref, orderDepositTables);
    final outcome = await ref
        .read(customerOrderCommandProvider)
        .makeDeposit(widget.period.workspaceId, row.orderId, paymentId: row.paymentId);
    await saved.readAgain();
    if (!mounted) return;
    final words = switch (outcome) {
      CommandDone() => null,
      CommandRefused(refusal: Refusal(cause: final OrderRefusal refusal)) => orderRefusalText(l10n, refusal, format: format),
      CommandUnreached() => l10n.orderUnreached,
      _ => causeUnknown(l10n, l10n.orderDepositNotMade),
    };
    setState(() {
      _making = null;
      _refused = words == null ? null : (paymentId: row.paymentId, words: words);
    });
    if (outcome case CommandDone(value: PaymentDeposit(state: PaymentDepositState.made))) widget.onMade?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(orderPaymentsLeftOutProvider(widget.period));
    // #4414 kept: the shared banner under a sentence that says what is not known
    if (read.hasError) {
      return Column(
        key: const ValueKey('order-payments-left-out-unread'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.orderPaymentsLeftOutUnread),
          ReadFailureBanner(
            error: read.error!,
            retryKey: const ValueKey('order-payments-left-out-retry'),
            onRetry: () => ref.invalidate(orderPaymentsLeftOutProvider(widget.period)),
          ),
        ],
      );
    }
    final rows = read.value;
    if (rows == null || rows.isEmpty) return const SizedBox.shrink();
    final orders = featureOn(ref.watch(enabledFeatureKeysProvider), _salesOrders, byDefault: false);
    final issues = ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        key: const ValueKey('order-payments-left-out'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.orderPaymentsLeftOutTitle, style: Theme.of(context).textTheme.titleSmall),
          Text(l10n.orderPaymentsLeftOutIntro),
          for (final row in rows) ...[
            const SizedBox(height: AppSpacing.sm),
            ..._row(row, opens: orders, makes: orders && issues && row.canBeMade),
          ],
        ],
      ),
    );
  }

  /// One payment: what it is, why it has no document, and the ways the person has: [opens] the order, [makes] the invoice.
  List<Widget> _row(OrderPaymentLeftOut row, {required bool opens, required bool makes}) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final amount = format.moneyIn(row.currency).formatMinor(row.amountMinor);
    return [
      Text(
        [
          if (row.orderReference.isNotEmpty) row.orderReference,
          if (row.customer.isNotEmpty) row.customer,
          format.calendarDay(row.day),
          amount,
        ].join(' · '),
        key: ValueKey('order-payment-left-out-${row.paymentId}'),
      ),
      Text(
        row.reason == NoDepositReason.missing
            ? l10n.orderDepositMissingFor(amount, standaloneMissingList(l10n, row.missing))
            : l10n.orderPaymentsLeftOutReason(row.reason.wire),
      ),
      if (row.earlier) Text(l10n.orderPaymentsLeftOutEarlier),
      if (_refused case (:final paymentId, :final words)? when paymentId == row.paymentId)
        Text(
          words,
          key: const ValueKey('order-payment-left-out-refused'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (makes || opens)
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            if (makes)
              OutlinedButton(
                key: ValueKey('order-payment-left-out-make-${row.paymentId}'),
                onPressed: _making == null ? () => _make(row) : null,
                child: Text(l10n.orderDepositMake),
              ),
            if (opens)
              TextButton(
                key: ValueKey('order-payment-left-out-open-${row.paymentId}'),
                onPressed: () => openRecordOver(context, Routes.moneyOrder(row.orderId)),
                child: Text(l10n.quoteOpenOrder),
              ),
          ],
        ),
    ];
  }
}
