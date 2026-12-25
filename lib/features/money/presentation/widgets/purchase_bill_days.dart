// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days at the head of a supplier's bill, each under its own name: when the bank paid it, the date on the bill, and, for a
// bill without a date, when it came in. The due day stands with the payment (purchase_dialogs.dart).
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import 'purchase_bill_entry.dart';

/// Asks for the date of the bill [entry] and says what is known of its other days. The day of the debit never fills the date by
/// itself: a person takes it over with one press. [showProblems] is set once a save was refused.
class PurchaseBillDays extends StatelessWidget {
  const PurchaseBillDays({required this.entry, required this.showProblems, super.key});

  final PurchaseBillEntry entry;
  final bool showProblems;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final paidOn = entry.proposal?.day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (paidOn != null) ...[
          Text(
            l10n.purchaseBillPaidByBank(appFormatOf(context).dates(DateShape.date).format(paidOn)),
            key: const ValueKey('purchase-bill-bank-day'),
          ),
          const FormGap(),
        ],
        AppDateField(
          key: const ValueKey('purchase-invoice-date'),
          fieldKey: 'invoiceDate',
          label: l10n.purchasesInvoiceDate,
          isRequired: entry.isSentOn,
          value: entry.invoiceDate.date,
          pickerHelpText: l10n.purchasesPickDate,
          showProblem: showProblems,
          textInputAction: TextInputAction.next,
          onChanged: entry.pickDate,
        ),
        if (paidOn != null && entry.isUndated)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('purchase-bill-same-date'),
              onPressed: () => entry.pickDate((date: paidOn, problem: null)),
              icon: const Icon(Icons.event_available_outlined),
              label: Text(l10n.purchaseBillSameDate),
            ),
          ),
        // a bill that is sent on with its save is refused without a date instead
        if (entry.isUndated && !entry.isSentOn) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.purchaseBillUndatedHint, key: const ValueKey('purchase-bill-undated')),
        ],
        if (entry.asksReceived) ...[
          const FormGap(),
          AppDateField(
            key: const ValueKey('purchase-received-date'),
            fieldKey: 'receivedOn',
            label: l10n.purchaseBillOptional(l10n.purchaseBillReceivedOn),
            value: entry.receivedOn.date,
            pickerHelpText: l10n.purchasesPickDate,
            showProblem: showProblems,
            textInputAction: TextInputAction.next,
            onChanged: entry.typeReceived,
          ),
        ],
      ],
    );
  }
}
