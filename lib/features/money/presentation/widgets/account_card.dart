// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/member_account.dart';

/// #512 — the member's REAL position, above the per-month bill: months
/// are not islands. Credit on account (spendable on any outstanding
/// invoice), open remainders from past months, refunds the workspace
/// owes, and the resulting net. Invisible while there is nothing
/// notable — a settled account needs no extra card.
class AccountCard extends StatelessWidget {
  const AccountCard({
    super.key,
    required this.account,
    required this.currencyCode,
    this.theirs = false,
    this.collapsible = false,
  });

  final MemberAccount account;
  final String currencyCode;
  final bool collapsible;

  /// #4846 -- read by someone other than its member: it says "their account".
  final bool theirs;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final currency = appFormatOf(context).moneyIn(currencyCode);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final net = account.netPositionCents;
    final netColor = net >= 0 ? scheme.primary : scheme.error;

    Widget row(String label, String value,
        {String? detail, Color? color, bool bold = false}) {
      final style = (bold ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)
          ?.copyWith(
        color: color,
        fontWeight: bold ? FontWeight.bold : null,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: style),
                  if (detail != null)
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            Text(value, style: style),
          ],
        ),
      );
    }

    final labels = l10n;
    final detail = Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              theirs ? l10n.accountCardTitleTheirs : l10n.accountCardTitle,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: AppSpacing.xs),
            if (account.creditCents != 0)
              row(
                l10n.accountCredit,
                '+${currency.formatMinor(account.creditCents)}',
                color: scheme.primary,
              ),
            if (account.refundsDueCents != 0)
              row(
                l10n.accountRefundDue,
                '+${currency.formatMinor(account.refundsDueCents)}',
                color: scheme.primary,
              ),
            for (final open in account.openInvoices)
              row(
                open.number,
                '-${currency.formatMinor(open.remainingCents)}',
                detail: open.paidCents > 0
                    ? (l10n.accountOpenPartial(
                            open.period, currency.formatMinor(open.paidCents)))
                    : open.period,
                color: scheme.error,
              ),
            const Divider(height: 12),
            row(
              l10n.accountNet,
              currency.formatMinor(net),
              color: netColor,
              bold: true,
            ),
            if (account.creditCents > 0 && account.openInvoices.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  theirs ? l10n.accountImputationHintTheirs : l10n.accountImputationHint,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
          ],
        ),
      );
    return Card(
      key: const ValueKey('account-card'),
      child: collapsible ? ExpansionTile(
        key: const ValueKey('money-account-details'),
        title: Text(theirs ? labels.accountCardTitleTheirs : labels.accountCardTitle),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(labels.uxMoneyAllPeriods),
          Text(currency.formatMinor(net), style: theme.textTheme.titleMedium?.copyWith(color: netColor)),
        ]),
        children: [detail],
      ) : detail,
    );
  }
}
