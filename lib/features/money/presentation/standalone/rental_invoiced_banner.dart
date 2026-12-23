// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands in the way of an invoice that bills a rental another invoice bills already.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../domain/rental_invoiced_refusal_from_json.dart';
import '../../providers/rental_charge_providers.dart' show mayOpenCustomerInvoiceProvider;
import '../rental/rental_invoiced_words.dart';

/// Says which rental of the draft is on which invoice, and opens that invoice for someone who may read it.
class RentalInvoicedBanner extends ConsumerWidget {
  const RentalInvoicedBanner(this.refusal, {super.key});

  final RentalInvoicedRefusal refusal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mayOpen = ref.watch(mayOpenCustomerInvoiceProvider);
    return InlineBanner(
      key: const ValueKey('standalone-rental-invoiced'),
      icon: Icons.error_outline,
      text: rentalInvoicedText(context, refusal),
      actionLabel: mayOpen ? context.l10n.standaloneInvoiceOpen : null,
      // over the draft, so that the way back leads to it
      onAction: mayOpen ? () => openRecordOver(context, Routes.invoice(refusal.invoiceId)) : null,
    );
  }
}
