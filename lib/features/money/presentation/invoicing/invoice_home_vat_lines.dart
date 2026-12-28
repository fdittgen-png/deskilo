// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of an invoice says of the way its goods took: the delivery term they were sold by and, for the people of
// the business, who confirmed that goods which crossed a border take the home VAT.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/goods_abroad.dart';
import '../../providers/goods_abroad_providers.dart';
import '../screens/money_view_data.dart' show MoneyViewData;
import '../widgets/goods_abroad_notice.dart' show goodsHomeVatSaidText;

/// The delivery term the [invoice] keeps from its quote or order; nothing when that named none.
class InvoiceDeliveryTermLine extends StatelessWidget {
  const InvoiceDeliveryTermLine({super.key, required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) => invoice.deliveryTerm.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(context.l10n.handoverTermLine(invoice.deliveryTerm), key: const ValueKey('invoice-delivery-term')),
        );
}

/// One line for each confirmation the goods of [invoice] rest on. Only who issues invoices or sees the finances reads them:
/// the reason and the name are no part of the invoice, and its customer never sees them.
class InvoiceHomeVatLines extends ConsumerWidget {
  const InvoiceHomeVatLines({super.key, required this.invoice});

  final Invoice invoice;

  /// Whether a line sells goods; without one there is nothing to ask the server for.
  bool get _hasGoods => invoice.lines.any((l) => switch (l.exactFacts) {
    CommercialLineV1(supply: CommercialSupply.goods) => true,
    _ => false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_hasGoods || !MoneyViewData.mayReadCustomerMoney(ref)) return const SizedBox.shrink();
    final provider = invoiceHomeVatProvider((workspaceId: invoice.workspaceId, invoiceId: invoice.id));
    final read = ref.watch(provider);
    if (read.hasError && !read.isLoading) {
      return ReadFailureBanner(error: read.error!, onRetry: () => ref.invalidate(provider));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final said in read.value ?? const <GoodsHomeVatSaid>[]) // empty-ok: nothing is said of the goods until it is read
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(goodsHomeVatSaidText(context, said), key: ValueKey('invoice-home-vat-${said.from}-${said.to}')),
          ),
      ],
    );
  }
}
