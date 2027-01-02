// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the page of an invoice that is still open: the payment that was recorded for it, why it did not reach it, and the way
// to that payment.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../events/presentation/left_out_words.dart';
import '../../domain/payment_left_open.dart';
import '../../providers/payments_left_open_provider.dart';
import '../screens/money_view_data.dart';

/// The payments that were to pay [invoice] and did not, for whoever may match payments; nothing when there are none.
class PaymentLeftOpenNotice extends ConsumerWidget {
  const PaymentLeftOpenNotice({required this.invoice, super.key});

  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!MoneyViewData.mayIssueInvoices(ref)) return const SizedBox.shrink();
    final read = ref.watch(paymentsLeftOpenProvider(invoice.workspaceId));
    final rows = read.value;
    // not read is not "none": it is said, with the way to ask again
    if (rows == null) {
      return read.hasError
          ? ReadFailureBanner(
              error: read.error!,
              onRetry: () => ref.invalidate(paymentsLeftOpenProvider(invoice.workspaceId)),
            )
          : const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        for (final left in rows)
          if (left.invoiceId == invoice.id) _payment(context, left),
      ],
    );
  }

  /// Why [left] did not reach the invoice, which payment it is and, while some of it is free, the way to match it.
  Widget _payment(BuildContext context, PaymentLeftOpen left) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final amount = format.moneyIn(left.currency).formatMinor(left.amountCents);
    return Column(
      key: ValueKey('payment-left-open-${left.paymentId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(leftOutText(l10n, left.reason, left.number)),
        Text(
          switch (left.paidOn) {
            final day? => l10n.paymentLeftOpenPayment(amount, format.dates(DateShape.date).format(day)),
            null => amount,
          },
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (left.leftCents > 0)
          TextButton(
            key: ValueKey('payment-left-open-match-${left.paymentId}'),
            onPressed: () => context.push(Routes.paymentsToMatch(left.payerId)),
            child: Text(l10n.paymentLeftOpenMatch),
          ),
      ],
    );
  }
}
