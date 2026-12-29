// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart' show openRecord;
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../providers/invoice_by_id_provider.dart';
import 'invoicing/invoicing_customer_actions.dart' show customersPath;

/// After the return of goods of [invoiceId] was corrected: where that invoice is cancelled, no document asks for the goods any
/// more, so this says that the customer has them again and leads to the list "Delivered, not invoiced". Whoever may not read
/// the invoice is told nothing: the list is not theirs either.
Future<void> sayGoodsOutAgain(BuildContext context, WidgetRef ref, String invoiceId) async {
  final page = AppSnack.pageOf(context);
  final invoice = await guardRead<Invoice?>(
    domain: 'money',
    message: 'the invoice of corrected goods could not be read',
    read: () => ref.read(invoiceByIdProvider(invoiceId).future),
    fallback: (_) => null,
  );
  if (invoice == null || !invoice.isVoided || !page.mounted) return;
  AppSnack.info(
    page,
    page.l10n.goodsOutAgain(invoice.number),
    action: SnackBarAction(
      label: page.l10n.goodsOutAgainShow,
      onPressed: () => openRecord(page, customersPath, invoice.memberId),
    ),
  );
}
