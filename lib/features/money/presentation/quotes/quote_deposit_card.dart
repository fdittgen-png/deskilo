// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit that stands on a quote, as the page of the quote and of its order say it: how much, whether it was paid,
// and the invoice that asks it.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/quote_deposit.dart';
import '../widgets/collective_invoice_line.dart';
import 'quote_text.dart';

/// The deposit of a quote as one card below the document's own facts.
class QuoteDepositCard extends StatelessWidget {
  const QuoteDepositCard({super.key, required this.deposit, required this.keys});

  final QuoteDeposit deposit;

  /// The page the card stands on, before each of its keys (`quote`, `order`).
  final String keys;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final amount = _depositMoney(context, deposit, deposit.amountCents);
    final paid = depositPaymentWords(context, deposit);
    return KitCard(
      key: ValueKey('$keys-deposit'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          KitLabel(l10n.quoteDepositTitle),
          Text(
            switch (deposit.percent) {
              final share? => l10n.quoteDepositShareOf(amount, appFormatOf(context).ratePercent(share)),
              null => amount,
            },
            style: theme.textTheme.titleMedium,
          ),
          if (paid != null) Text(paid, key: ValueKey('$keys-deposit-state')),
          if (deposit.creditedCents > 0)
            Text(
              l10n.quoteDepositCredited(_depositMoney(context, deposit, deposit.creditedCents)),
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          if (deposit.collective case final collective?)
            CollectiveInvoiceLine(
              collective: collective,
              said: (number) => number == null ? l10n.depositInCollectiveUnnamed : l10n.depositInCollective(number),
              keys: '$keys-deposit',
              onOpen: (page) => context.go(page),
            ),
          TextButton(
            key: ValueKey('$keys-deposit-open'),
            onPressed: () => context.go(Routes.invoice(deposit.invoiceId)),
            child: Text(
              deposit.number.isEmpty ? l10n.quoteConvertOpenInvoice : l10n.invoicePageTitle(deposit.number),
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether the deposit was paid, in words; null for a state this app does not know, of which nothing is claimed. A part
/// payment of the collective invoice it is in is said without an amount.
String? depositPaymentWords(BuildContext context, QuoteDeposit deposit) {
  final l10n = context.l10n;
  return switch ((deposit.state, deposit.dueOn, deposit.paidOn)) {
    (QuoteDepositState.unpaid, final due?, _) => l10n.quoteDepositUnpaidDue(quoteDate(context, due)),
    (QuoteDepositState.unpaid, null, _) => l10n.quoteDepositUnpaid,
    (QuoteDepositState.partly, _, _) when !deposit.amountsKnown => l10n.orderPaymentPartly,
    (QuoteDepositState.partly, _, _) => l10n.quoteDepositPartly(_depositMoney(context, deposit, deposit.dueCents)),
    (QuoteDepositState.awaitingApproval, _, _) => l10n.quoteDepositAwaiting,
    (QuoteDepositState.paid, _, final day?) => l10n.quoteDepositPaidOn(quoteDate(context, day)),
    (QuoteDepositState.paid, _, null) => l10n.quoteDepositPaid,
    (QuoteDepositState.givenUp, _, _) when !deposit.amountsKnown => l10n.orderPaymentPartlyGivenUp,
    (QuoteDepositState.givenUp, _, _) => l10n.quoteDepositGivenUp(_depositMoney(context, deposit, deposit.givenUpCents)),
    (QuoteDepositState.unknown, _, _) => null,
  };
}

/// [cents] of [deposit] as money of its own currency.
String _depositMoney(BuildContext context, QuoteDeposit deposit, int cents) {
  final AppFormat format = appFormatOf(context);
  return format.money(cents, currency: deposit.currency.isEmpty ? format.currencyCode : deposit.currency);
}
