// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Says on an order's page that its invoice is in a collective invoice, and leads there: the money is asked and recorded on it.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/customer_order.dart';
import '../widgets/collective_invoice_line.dart';

/// The collective invoice of [payment]; nothing while the order's invoice stands alone. A reader who may not open the
/// collective invoice reads that there is one, without a way to it.
class OrderCollectiveCard extends StatelessWidget {
  const OrderCollectiveCard({super.key, required this.payment});

  final OrderPayment payment;

  @override
  Widget build(BuildContext context) {
    final collective = payment.collective;
    if (collective == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('order-collective-card'),
        child: CollectiveInvoiceLine(
          collective: collective,
          said: (number) => number == null ? l10n.orderInCollectiveUnnamed : l10n.orderInCollective(number),
          keys: 'order',
          onOpen: (page) => context.go(page),
        ),
      ),
    );
  }
}
