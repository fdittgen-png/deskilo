// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A rental that is on an invoice cannot be moved: the person reads which invoice it is, and can go there.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../money/domain/rental_invoiced_refusal_from_json.dart';
import '../../../money/presentation/rental/rental_invoiced_words.dart';
import '../../../money/providers/rental_charge_providers.dart' show mayOpenCustomerInvoiceProvider;

/// Says why the rental was not moved. "Open the invoice" closes what lies over the page and leads to the invoice.
Future<void> showRentalInvoicedDialog(BuildContext context, RentalInvoicedRefusal refusal) async {
  // a dialog, not a notice: a notice lies behind the booking's sheet, where its button cannot be reached
  final open = await showAppDialog<bool>(context: context, builder: (_) => RentalInvoicedDialog(refusal));
  if (open != true || !context.mounted) return;
  final router = GoRouter.of(context);
  Navigator.of(context).popUntil((route) => route is! ModalBottomSheetRoute && route is! RawDialogRoute);
  unawaited(router.push(Routes.invoice(refusal.invoiceId)));
}

/// Which invoice the rental is on; answers whether to open it, which is offered only to someone who may.
@visibleForTesting
class RentalInvoicedDialog extends ConsumerWidget {
  const RentalInvoicedDialog(this.refusal, {super.key});

  final RentalInvoicedRefusal refusal;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AlertDialog(
    content: Text(rentalInvoicedText(context, refusal), key: const ValueKey('rental-invoiced-text')),
    actions: [
      TextButton(
        key: const ValueKey('rental-invoiced-close'),
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(context.l10n.commonClose),
      ),
      // watched, so that the button also appears when the person's rights are read only now
      if (ref.watch(mayOpenCustomerInvoiceProvider))
        FilledButton(
          key: const ValueKey('rental-invoiced-open'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(context.l10n.standaloneInvoiceOpen),
        ),
    ],
  );
}
