// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days of the money being allocated: the day a payment was received; for
// an account credit the day it was made and the day of the payment it came
// from, so the credit note of a later match is not taken for a new receipt.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import 'invoicing_reads.dart';

/// The day or days of [entry], the payment or credit the sheet allocates.
class AssignPaymentDays extends ConsumerWidget {
  const AssignPaymentDays(this.entry, {super.key});

  final LedgerEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final style = Theme.of(context).textTheme.bodySmall;
    // A stated day is a calendar day, shown as it is; only a booking instant is read in the reader's zone.
    String shown(DateTime? day, DateTime booked) => day == null ? format.date(booked) : format.calendarDay(day);
    final own = shown(entry.occurredOn, entry.createdAt);
    if (entry.category != LedgerCategory.adjustment) {
      return Text(l10n.assignPaymentReceivedOn(own), style: style);
    }
    final receipt = ref.watch(creditReceiptDayProvider(entry.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.assignPaymentCreditOn(own), style: style),
        if (receipt.error case final error?)
          ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('assign-payment-retry-receipt'),
            onRetry: () => ref.invalidate(creditReceiptDayProvider(entry.id)),
          )
        // No day while it is read, nor for a credit no payment made.
        else if (receipt.value case final day?)
          Text(
            l10n.assignPaymentCreditReceipt(shown(day.occurredOn, day.createdAt)),
            key: const ValueKey('assign-payment-receipt-day'),
            style: style,
          ),
      ],
    );
  }
}
