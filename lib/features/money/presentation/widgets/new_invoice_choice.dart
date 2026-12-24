// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What "New invoice" opens: an invoice for goods or services, or the bill of a member's month. Only what the business can
// use is asked about; with one possibility it opens at once.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/new_invoice_kinds.dart';
import '../../providers/new_invoice_kinds_provider.dart';
import 'invoice_form_sheet.dart';

/// Opens a new invoice; which kinds there are is decided by [NewInvoiceKinds].
class NewInvoiceOpener {
  const NewInvoiceOpener(this._ref);

  final WidgetRef _ref;

  /// Starts a new invoice from [context]: asks which kind where the business can use both.
  Future<void> open(BuildContext context) => _open(context, null);

  /// Starts a new invoice of [customerId], who is chosen already; Back returns to [context]'s page. A customer the
  /// business only invoices has no month to bill: with [customerOnly] the invoice for goods or services opens at once.
  Future<void> openFor(BuildContext context, String customerId, {required bool customerOnly}) async {
    if (!customerOnly) return _open(context, customerId);
    await context.push(Routes.forCustomer(Routes.invoicingStandaloneNew, customerId));
  }

  /// Opens the kind asked for, for [customerId] when one is chosen.
  Future<void> _open(BuildContext context, String? customerId) async {
    final kinds = await _ref.read(newInvoiceKindsProvider).read();
    if (!context.mounted) return;
    final chosen = kinds.length == 1
        ? kinds.single
        : await showAppDialog<NewInvoiceKind>(context: context, builder: (_) => const NewInvoiceChoice());
    if (!context.mounted) return;
    switch (chosen) {
      case NewInvoiceKind.goodsOrServices:
        if (customerId == null) return context.go(Routes.invoicingStandaloneNew);
        await context.push(Routes.forCustomer(Routes.invoicingStandaloneNew, customerId));
      case NewInvoiceKind.memberMonth:
        await showInvoiceIssueSheet(context, _ref, memberId: customerId);
      case null:
        break;
    }
  }
}

/// The two kinds of a new invoice, the itemised one first; it closes with the one chosen.
class NewInvoiceChoice extends StatelessWidget {
  const NewInvoiceChoice() : super(key: const ValueKey('new-invoice-choice'));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SimpleDialog(
      title: Text(l10n.invoiceCreate),
      children: [
        ListTile(
          key: const ValueKey('new-invoice-goods'),
          leading: const Icon(Icons.edit_note),
          title: Text(l10n.invoiceNewGoodsOrServices),
          onTap: () => Navigator.of(context).pop(NewInvoiceKind.goodsOrServices),
        ),
        ListTile(
          key: const ValueKey('new-invoice-month'),
          leading: const Icon(Icons.calendar_month_outlined),
          title: Text(l10n.invoiceNewMemberMonth),
          onTap: () => Navigator.of(context).pop(NewInvoiceKind.memberMonth),
        ),
      ],
    );
  }
}
