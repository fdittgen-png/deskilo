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

/// What is said after the return of goods of an invoice was corrected: where that invoice is cancelled, no document asks for the
/// goods any more, so the notice says that the customer has them again and leads to the list "Delivered, not invoiced".
class GoodsOutAgainNotice {
  const GoodsOutAgainNotice(this._context, this._ref);

  final BuildContext _context;
  final WidgetRef _ref;

  /// Says it of the goods of [invoiceId]. Whoever may not read the invoice is told nothing: the list is not theirs either.
  Future<void> say(String invoiceId) async {
    final page = AppSnack.pageOf(_context);
    final invoice = await guardRead<Invoice?>(
      domain: 'money',
      message: 'the invoice of corrected goods could not be read',
      read: () => _ref.read(invoiceByIdProvider(invoiceId).future),
      fallback: (_) => null,
    );
    if (invoice == null || !invoice.isVoided || !page.mounted) return;
    AppSnack.info(
      page,
      page.l10n.goodsOutAgain(invoice.number),
      action: SnackBarAction(
        key: const ValueKey('goods-out-again-show'),
        label: page.l10n.goodsOutAgainShow,
        onPressed: () => openRecord(page, customersPath, invoice.memberId),
      ),
    );
  }
}
