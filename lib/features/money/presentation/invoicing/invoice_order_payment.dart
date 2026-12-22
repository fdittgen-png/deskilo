// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page of an order's invoice: "Record a payment", which opens the register sheet with the customer, the method the
// order agreed and what is still open. The payment is one of the customer's, matched to the invoice as any other.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/money_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/register_payment_sheet.dart';

/// The payment button of [invoice] when it is an order's and something is open on it; nothing for any other invoice.
class InvoiceOrderPayment extends ConsumerWidget {
  const InvoiceOrderPayment({super.key, required this.invoice});

  final Invoice invoice;

  /// Whether an order can stand behind [invoice]: one issued line by line. The orders are not read for a month's invoice
  /// nor for a credit note, which are never an order's.
  bool get _canBeAnOrders => invoice.source == 'standalone' && !invoice.isCreditNote;

  Future<void> _record(BuildContext context, WidgetRef ref, CustomerOrder order) async {
    final done = await showRegisterPaymentSheet(
      context,
      ref,
      target: RegisterPaymentFor(
        customerId: invoice.memberId,
        customerName: invoice.memberName,
        method: order.shown?.header.paymentMethod,
        amountMinor: order.payment.openMinor,
      ),
    );
    if (done && context.mounted) ref.invalidate(businessOrdersProvider(ref.read(invoicingBusinessProvider).id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final business = ref.watch(invoicingBusinessProvider);
    if (business.id.isEmpty ||
        !_canBeAnOrders ||
        !MoneyViewData.gates(ref).salesOrdersOn ||
        !MoneyViewData.purchasePermissionNames(ref).contains('issueInvoices') ||
        invoice.currency != business.currency) {
      return const SizedBox.shrink();
    }
    final read = ref.watch(businessOrdersProvider(business.id));
    // a read that failed is said with its retry: whether the invoice is an order's is then not known
    if (read.hasError && !read.hasValue) {
      return ReadsAnswer.of([read]).standIn(onRetry: () => ref.invalidate(businessOrdersProvider(business.id))) ??
          const SizedBox.shrink();
    }
    final order = read.value?.orders.where((o) => o.invoice?.id == invoice.id).firstOrNull;
    if (order == null || order.payment.openMinor <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          key: const ValueKey('invoice-record-payment'),
          onPressed: () => unawaited(_record(context, ref, order)),
          child: Text(context.l10n.moneyRecordPayment),
        ),
      ),
    );
  }
}
