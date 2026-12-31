// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods of an issued invoice that leave on deliveries of their own: when they are shown, decided once for the page of
// the invoice beside the list and for its sheet.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../domain/goods_delivery.dart';
import 'goods_delivery_section.dart';
import 'screens/money_view_data.dart';
import 'sent_invoice.dart';

/// What is left to deliver of [invoice] and Deliver, for whoever issues invoices. Shows nothing with goods deliveries off,
/// on a cancelled invoice, on a credit note (it takes nothing back to deliver) and on an invoice without goods.
class InvoiceGoodsDelivery extends ConsumerWidget {
  const InvoiceGoodsDelivery({super.key, required this.invoice, required this.mayIssue, this.asCard = false});

  final Invoice invoice;

  /// Whether the person issues invoices here: the right the server asks for a delivery.
  final bool mayIssue;

  /// Whether it stands in a card of its own, as the other parts of the invoice's page do.
  final bool asCard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gates = MoneyViewData.gates(ref);
    final lines = goodsLinesOf(invoice.lines);
    if (!mayIssue || invoice.isVoided || invoice.isCreditNote || !gates.goodsDeliveryOn || lines.isEmpty) {
      return const SizedBox.shrink();
    }
    final section = GoodsDeliverySection(
      workspaceId: invoice.workspaceId,
      source: GoodsDeliverySource.invoice,
      sourceId: invoice.id,
      lines: lines,
      canDeliver: true,
      sourceNumber: invoice.number,
      customer: () => SentInvoice(context, ref).customerOf(invoice),
      canTrack: gates.salesOrdersOn,
    );
    if (!asCard) return section;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('invoice-page-delivery'),
        // the lines are tiles: their ink is drawn on the card, not under it
        child: Material(type: MaterialType.transparency, child: section),
      ),
    );
  }
}
