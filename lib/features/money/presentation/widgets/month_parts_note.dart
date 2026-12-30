// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words beside a month's balance: what it is made of, or why there is no amount.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_balance.dart';
import '../../domain/month_parts.dart';

/// The sentence that names a part of [kind], its [amount] already written in the currency of the month.
String monthPartWords(AppLocalizations l10n, MonthPartKind kind, String amount) => switch (kind) {
  MonthPartKind.documents => l10n.billPartDocuments(amount),
  MonthPartKind.refund => l10n.billPartRefund(amount),
  MonthPartKind.notInvoiced => l10n.billPartNotInvoiced(amount),
  MonthPartKind.notAssigned => l10n.billPartNotAssigned(amount),
  MonthPartKind.waiting => l10n.billPartWaiting(amount),
  MonthPartKind.unread => l10n.billPartUnread,
};

/// The parts of the month of [settlement], one under the other; nothing where the balance has a single part. What could
/// not be read is said with a button that reads it again.
class MonthPartsNote extends StatelessWidget {
  const MonthPartsNote({super.key, required this.settlement, required this.money, this.onRetry});

  final PeriodSettlement? settlement;
  final String Function(int cents) money;

  /// Reads the month again; null where the page offers no way to.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final parts = monthPartsOf(settlement);
    if (parts.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('month-parts'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xxs,
      children: [
        for (final (:kind, :cents) in parts)
          if (kind == MonthPartKind.unread)
            InlineBanner(
              key: const ValueKey('month-part-unread'),
              icon: Icons.cloud_off_outlined,
              text: monthPartWords(l10n, kind, ''),
              actionLabel: onRetry == null ? null : l10n.commonRetry,
              onAction: onRetry,
              actionKey: const ValueKey('month-part-retry'),
            )
          else
            Text(
              monthPartWords(l10n, kind, money(cents)),
              key: ValueKey('month-part-${kind.name}'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
      ],
    );
  }
}
