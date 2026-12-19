// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5201 -- the bank lines of a purchase in its detail, read only: the debit the bill was recorded from and the lines
// that paid it. The server answers nothing to who does not read the bank statements, and the section then shows
// nothing; with the bank import off it is not read.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/bank_statement_providers.dart';

/// Where the purchase [purchaseId] meets the bank; nothing when it does not, or while it is read.
class PurchaseBankLinesSection extends ConsumerWidget {
  const PurchaseBankLinesSection({required this.workspaceId, required this.purchaseId, super.key});

  final String workspaceId;
  final String purchaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.bankImport)) return const SizedBox.shrink();
    final lines = ref.watch(purchaseBankLinesProvider((workspaceId: workspaceId, purchaseId: purchaseId))).value;
    if (lines == null || lines.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final day = appFormatOf(context).dates(DateShape.date);
    String amountOf(PurchaseBankLine l, int cents) => appFormatOf(context).moneyIn(l.currency).formatMinor(cents);
    return Column(
      key: const ValueKey('purchase-bank-lines'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (lines.from case final f?)
          Text(
            l10n.purchaseBankFrom(day.format(f.bookingDate), amountOf(f, f.amountCents.abs())),
            key: const ValueKey('purchase-bank-from'),
          ),
        for (final l in lines.paidBy)
          Text(
            l10n.purchaseBankPaidBy(day.format(l.bookingDate), amountOf(l, l.paidCents ?? 0)),
            key: ValueKey('purchase-bank-paid-${l.id}'),
          ),
      ],
    );
  }
}
