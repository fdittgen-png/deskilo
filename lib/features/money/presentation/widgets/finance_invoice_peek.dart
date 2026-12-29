// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One invoice of my finances, looked at in Me's peek: of which business it is and for whom, what is still to pay and by when,
// and the reference to quote. Nothing is paid here: the card of the invoice behind it does that.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/finance_invoice.dart';
import '../../providers/finance_overview_provider.dart';
import 'finance_document_views.dart' show financeDueText, financePaymentStateText;
import 'finance_reference_row.dart';

/// The facts of [invoice].
class FinanceInvoicePeek extends ConsumerWidget {
  const FinanceInvoicePeek({super.key, required this.invoice});

  final FinanceInvoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, format = personalFormatOf(context), now = ref.watch(financeNowProvider);
    final due = invoice.dueOn, asks = invoice.isOpen && !invoice.isCreditNote && due != null;
    final amount = format.moneyNamed(invoice.currency).formatMinor(invoice.shownCents);
    return MeSheet(
      key: const ValueKey('finance-invoice-peek'),
      title: invoice.number,
      closeKey: const ValueKey('finance-invoice-peek-close'),
      fills: true,
      child: ListView(
        padding: const EdgeInsets.only(top: MeSpace.s3),
        children: [
          MeFact(Icons.storefront_outlined, invoice.workspaceName),
          if (invoice.billedAs case final name? when name.isNotEmpty) MeFact(Icons.person_outline, name),
          MeFact(Icons.payments_outlined, amount, key: const ValueKey('finance-invoice-peek-amount')),
          MeFact(
            asks ? Icons.schedule : Icons.check_circle_outline,
            asks
                ? financeDueText(l10n, invoice, format.dates(DateShape.date).format(due), now)
                : financePaymentStateText(l10n, invoice) ?? l10n.financesTypeCreditNote,
            key: const ValueKey('finance-invoice-peek-state'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
            child: FinanceReferenceRow(invoice),
          ),
        ],
      ),
    );
  }
}
