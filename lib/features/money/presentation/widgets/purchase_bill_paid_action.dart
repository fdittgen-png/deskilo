// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../providers/purchase_approval_provider.dart' show purchaseApprovalAccessProvider;
import 'purchase_bill_entry.dart';

/// "The bill is right and paid" at the end of the form of a bill recorded from a bank movement. Shown to who may approve,
/// while the bill entered is over exactly what is left of the movement, in the movement's currency.
class PurchaseBillPaidAction extends ConsumerWidget {
  const PurchaseBillPaidAction({required this.workspaceId, required this.entry, required this.onPressed, super.key});

  final String workspaceId;
  final PurchaseBillEntry entry;

  /// Saves the bill and goes on; null while a save runs.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paid = entry.proposal;
    if (paid == null || !ref.watch(purchaseApprovalAccessProvider(workspaceId))) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: entry.lines,
      builder: (context, _) => ListenableBuilder(
        listenable: Listenable.merge([for (final l in entry.lines.all) l.changes]),
        builder: (context, _) {
          final format = appFormatOf(context);
          final cents = entry.entered(format).fold(0, (sum, l) => sum + l.grossCents);
          final currency = entry.currencyIn(format.currencyCode);
          final sameCurrency = currency == (paid.currency.isEmpty ? format.currencyCode : paid.currency);
          if (!sameCurrency || cents != paid.grossCents) return const SizedBox.shrink();
          return FilledButton(
            key: const ValueKey('purchase-right-and-paid'),
            onPressed: onPressed,
            child: Text(context.l10n.bankBillRightAndPaid(format.moneyIn(currency).formatMinor(cents))),
          );
        },
      ),
    );
  }
}
